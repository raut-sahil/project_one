class_name MistEnemy
extends Node3D

signal touching(delta: float)
signal dissipated

var target: Node3D
var speed := 4.0
var max_alpha := 0.8
var chasing := true
var ground_mask := 1
var hover := 0.8
var touch_distance := 1.6
var fade_speed := 0.8

var _alpha := 0.0
var _mat: StandardMaterial3D

func _ready() -> void:
	_build()

func distance_to_target() -> float:
	var d := target.global_position - global_position
	d.y = 0.0
	return d.length()

func _physics_process(delta: float) -> void:
	if target == null:
		return
	_alpha = move_toward(_alpha, max_alpha if chasing else 0.0, fade_speed * delta)
	_mat.albedo_color.a = _alpha

	if chasing:
		var to := target.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > 0.01:
			global_position += to / d * minf(speed * delta, d)
		if d < touch_distance:
			touching.emit(delta)
	_snap_to_ground()

	if not chasing and _alpha <= 0.01:
		dissipated.emit()
		queue_free()

func _snap_to_ground() -> void:
	var p := global_position
	var q := PhysicsRayQueryParameters3D.create(
		p + Vector3.UP * 60.0, p + Vector3.DOWN * 120.0, ground_mask)
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var y: float = hit.position.y + hover if hit else target.global_position.y
	global_position.y = lerpf(global_position.y, y, 0.2)

func _build() -> void:
	var soft := Gradient.new()
	soft.colors = PackedColorArray([Color(0, 0, 0, 1), Color(0, 0, 0, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64

	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat.albedo_texture = tex
	_mat.albedo_color = Color(1, 1, 1, 0)

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _mat

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 1), Color(0, 0, 0, 0)])

	var p := CPUParticles3D.new()
	p.amount = 36
	p.lifetime = 2.5
	p.preprocess = 2.5
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.3
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.5
	p.scale_amount_min = 2.0
	p.scale_amount_max = 3.5
	p.color = Color.BLACK
	p.color_ramp = ramp
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
