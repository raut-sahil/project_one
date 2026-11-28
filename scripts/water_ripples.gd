extends MeshInstance3D
# Attach to the water MeshInstance3D that uses genshin_water_v3.gdshader.
# Spawns a ripple whenever the target walks or swims in the water, plus a bigger splash on entering.

const MAX_RIPPLES := 12   # must match `uniform vec4 ripples[12]` in the shader

@export var target: Node3D                 # your character
@export var wade_height := 1.2             # ripples appear while the feet are this close under the surface
@export var spawn_distance := 0.35         # meters moved before a new ripple
@export var min_interval := 0.08           # seconds between ripples
@export var idle_interval := 0.9           # slow ripple while standing still in the water (0 = off)
@export var full_speed := 5.0              # speed that gives a full-strength ripple
@export var splash_strength := 1.2

var _time := 0.0
var _data := PackedVector4Array()
var _next := 0
var _last_spawn_pos := Vector3.ZERO
var _since_spawn := 0.0
var _was_in_water := false
var _prev_pos := Vector3.ZERO
var _mat: ShaderMaterial


func _ready() -> void:
	_mat = (material_override if material_override else get_active_material(0)) as ShaderMaterial
	_data.resize(MAX_RIPPLES)
	for i in MAX_RIPPLES:
		_data[i] = Vector4(0.0, 0.0, -1000.0, 0.0)
	if target:
		_prev_pos = target.global_position
		_last_spawn_pos = _prev_pos
	_push()


func _process(delta: float) -> void:
	_time += delta
	_since_spawn += delta

	if target and _mat:
		var p := target.global_position
		var surface_y := global_position.y
		var in_water := p.y < surface_y + wade_height and p.y > surface_y - 6.0
		var speed := Vector2(p.x - _prev_pos.x, p.z - _prev_pos.z).length() / maxf(delta, 0.0001)

		if in_water:
			if not _was_in_water:
				_spawn(p, splash_strength)
			else:
				var moved := Vector2(p.x - _last_spawn_pos.x, p.z - _last_spawn_pos.z).length()
				if moved > spawn_distance and _since_spawn > min_interval:
					_spawn(p, clampf(speed / full_speed, 0.25, 1.0))
				elif idle_interval > 0.0 and _since_spawn > idle_interval:
					_spawn(p, 0.25)
		_was_in_water = in_water
		_prev_pos = p

	_push()


func _spawn(p: Vector3, strength: float) -> void:
	_data[_next] = Vector4(p.x, p.z, _time, strength)
	_next = (_next + 1) % MAX_RIPPLES
	_last_spawn_pos = p
	_since_spawn = 0.0


func _push() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("ripple_time", _time)
	_mat.set_shader_parameter("ripples", _data)
