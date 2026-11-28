class_name MistDirector
extends Node

@export var objective: LampObjective
@export var safe_radius := 12.0  
@export_flags_3d_physics var ground_mask := 1 

@export_group("Difficulty (value at start, value at end of timer)")
@export var speed_range := Vector2(3.5, 7.0)
@export var speed_ramp := 2.0
@export var spawn_distance_range := Vector2(35.0, 18.0)  
@export var visibility_range := Vector2(0.85, 0.22)      
@export var dark_delay_range := Vector2(6.0, 1.5)        
@export var cooldown_range := Vector2(10.0, 3.0)         

@export var sanity: PlayerSanity
@export var sanity_drain := 12.0      
@export var drain_generators := false

@export_group("Warning")
@export var warn_distance := 14.0         
@export var touch_distance := 1.6
@export var touch_drain := 5.0             
@export var shake_amount := 0.06

@export var size_ratio := 0.5    
const MIST_BASE_SIZE := 2.6

var _player: Node3D
var _mist: MistEnemy
var _progress := 0.0
var _dark_time := 0.0
var _cooldown := 0.0
var _active := false
var _danger := 0.0
var _vignette_mat: ShaderMaterial

var _chase_time := 0.0

func _ready() -> void:
	_build_overlay()
	objective.started.connect(_on_started)
	objective.time_changed.connect(_on_time_changed)
	objective.completed.connect(_stop)
	objective.failed.connect(_stop)
	if sanity:
		sanity.depleted.connect(func(): objective.fail_now("sanity"))

func _player_height() -> float:
	for c in _player.find_children("*", "CollisionShape3D", true, false):
		var s := (c as CollisionShape3D).shape
		if s:
			return s.get_debug_mesh().get_aabb().size.y * absf(_player.global_basis.get_scale().y)
	return 2.0   # fallback

func _on_started() -> void:
	_player = get_tree().get_first_node_in_group("Player") as Node3D
	_active = _player != null
	_dark_time = 0.0
	_cooldown = 5.0

func _on_time_changed(secs_left: int) -> void:
	if objective.survive_seconds > 0.0:
		_progress = clampf(1.0 - secs_left / objective.survive_seconds, 0.0, 1.0)

func _stop() -> void:
	_active = false
	if is_instance_valid(_mist):
		_mist.chasing = false

func _process(delta: float) -> void:
	var target_danger := 0.0
	if _active:
		var in_light := _in_light()
		if sanity:
			sanity.recovering = in_light
		if is_instance_valid(_mist):
			_mist.chasing = not in_light
			_mist.speed = lerpf(speed_range.x, speed_range.y, pow(_progress, speed_ramp))
			_mist.max_alpha = lerpf(visibility_range.x, visibility_range.y, _progress)
			if _mist.chasing:
				var d := _mist.distance_to_target()
				target_danger = clampf(1.0 - (d - touch_distance) / (warn_distance - touch_distance), 0.0, 1.0)
		else:
			_cooldown -= delta
			_dark_time = 0.0 if in_light else _dark_time + delta
			if _cooldown <= 0.0 and _dark_time >= lerpf(dark_delay_range.x, dark_delay_range.y, _progress):
				_spawn()
	_danger = lerpf(_danger, target_danger, minf(6.0 * delta, 1.0))
	_apply_camera_effects()

func _in_light() -> bool:
	for n in get_tree().get_nodes_in_group("lamps"):
		var lamp := n as LampPost
		if lamp and lamp.lit and lamp.global_position.distance_to(_player.global_position) < safe_radius:
			return true
	return false

func _spawn() -> void:
	var dist := lerpf(spawn_distance_range.x, spawn_distance_range.y, _progress)
	var cam := get_viewport().get_camera_3d()
	var fwd := Vector3.FORWARD
	if cam:
		fwd = -cam.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
	var dir := Vector3.RIGHT
	for i in 8:
		var a := randf() * TAU
		dir = Vector3(cos(a), 0.0, sin(a))
		if dir.dot(fwd) < 0.3:
			break
	_mist = MistEnemy.new()
	_mist.target = _player
	_mist.ground_mask = ground_mask
	_mist.touch_distance = touch_distance
	add_child(_mist)
	var k := (_player_height() * size_ratio) / MIST_BASE_SIZE
	_mist.scale = Vector3.ONE * k
	_mist.hover *= k
	_mist.touch_distance = touch_distance * k
	_mist.global_position = _player.global_position + dir * dist
	_mist.touching.connect(_on_touching)
	_mist.dissipated.connect(_on_dissipated)

func _on_touching(delta: float) -> void:
	if sanity:
		sanity.drain(sanity_drain * delta)
	if drain_generators:
		for n in get_tree().get_nodes_in_group("generators"):
			(n as PowerGenerator).damage(touch_drain * delta)

func _on_dissipated() -> void:
	_mist = null
	_dark_time = 0.0
	_cooldown = lerpf(cooldown_range.x, cooldown_range.y, _progress)

func _apply_camera_effects() -> void:
	_vignette_mat.set_shader_parameter("intensity", _danger)
	_vignette_mat.set_shader_parameter("creep", _danger)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var s := _danger * _danger * shake_amount
		cam.h_offset = randf_range(-s, s)
		cam.v_offset = randf_range(-s, s)
	if sanity:
		var low := clampf(1.0 - sanity.ratio() / 0.5, 0.0, 1.0)  
		_vignette_mat.set_shader_parameter("insanity", low)

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50           
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float insanity : hint_range(0.0, 1.0) = 0.0;
uniform float creep : hint_range(0.0, 1.0) = 0.0;
uniform float base : hint_range(0.0, 1.0) = 0.15;
void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	float r = length(uv * vec2(1.0, 0.85)) * 1.6;
	float pulse = 0.75 + 0.25 * sin(TIME * (4.0 + 8.0 * intensity));
	float v = smoothstep(0.55 - 0.35 * intensity, 0.95, r);
	float danger_a = v * intensity * pulse * 0.9;
	float mad_pulse = 0.6 + 0.4 * sin(TIME * 2.0);
	float mad_a = smoothstep(0.35, 1.0, r) * insanity * mad_pulse * 0.7;
	vec3 mad_col = vec3(0.28, 0.0, 0.32);
	
	float a = clamp(danger_a + mad_a, 0.0, 1.0);
	vec3 col = mix(vec3(0.0), vec3(0.28, 0.0, 0.32), mad_a / max(danger_a + mad_a, 0.001));

	// mist rising from the bottom centre
	float from_bottom = 1.0 - SCREEN_UV.y;
	float wob = 0.03 * sin(SCREEN_UV.x * 14.0 + TIME * 0.8) + 0.02 * sin(SCREEN_UV.x * 31.0 - TIME * 1.3);
	float h = 0.10 + 0.35 * creep;
	float m = 1.0 - smoothstep(0.0, h + wob, from_bottom);
	m *= 1.0 - smoothstep(0.1, 0.6, abs(SCREEN_UV.x - 0.5));
	float mist_a = m * clamp(base + creep, 0.0, 1.0) * 0.85;

	float total = 1.0 - (1.0 - a) * (1.0 - mist_a);
	col = mix(vec3(0.02, 0.02, 0.03), col, a / max(a + mist_a, 0.001));
	COLOR = vec4(col, total);
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = sh
	rect.material = _vignette_mat
	layer.add_child(rect)
