extends Node3D

signal set_cam_rotation(_cam_rotation : float)
@export var player : CharacterBody3D
@onready var yaw_node = $CamYaw
@onready var pitch_node = $CamYaw/CamPitch
@onready var spring_arm = $CamYaw/CamPitch/SpringArm3D
@onready var camera = $CamYaw/CamPitch/SpringArm3D/Camera3D
@export_flags_3d_physics var ground_mask := 1   # set to the terrain's layer
@export var ground_clearance := 1.0
@export var web_sensitivity_scale := 2.0
var yaw : float = 0
var pitch : float = 0
var yaw_sensitivity : float = 0.07
var pitch_sensitivity : float = 0.07
var yaw_acceleration : float = 15
var pitch_acceleration : float = 15
var pitch_max : float = 75
var pitch_min : float = -55
var tween : Tween
var position_offset : Vector3 = Vector3(0, 1.3, 0)
var position_offset_target : Vector3 = Vector3(0, 1.3, 0)


func _ready():
	spring_arm.add_excluded_object(player.get_rid())
	top_level = true


func _input(event):
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and player.can_process():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # re-capture after Esc
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var k := web_sensitivity_scale if OS.has_feature("web") else 1.0
		yaw += -event.relative.x * yaw_sensitivity * k
		pitch += -event.relative.y * pitch_sensitivity * k

func _process(_delta: float) -> void:
	var p = camera.global_position
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(p.x, p.y + 200.0, p.z), Vector3(p.x, p.y - 200.0, p.z), ground_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and p.y < hit.position.y + ground_clearance:
		camera.global_position.y = hit.position.y + ground_clearance

func _physics_process(delta):
	position_offset = lerp(position_offset, position_offset_target, 4 * delta)
	global_position = lerp(global_position, player.global_position + position_offset, 18 * delta)
	
	pitch = clamp(pitch, pitch_min, pitch_max)
	
	yaw_node.rotation_degrees.y = lerp(yaw_node.rotation_degrees.y, yaw, yaw_acceleration * delta)
	pitch_node.rotation_degrees.x = lerp(pitch_node.rotation_degrees.x, pitch, pitch_acceleration * delta)
	
	set_cam_rotation.emit(yaw_node.rotation.y)
	

func _on_set_movement_state(_movement_state : MovementState):
	if tween:
		tween.kill()
	
	tween = create_tween()
	tween.tween_property(camera, "fov", _movement_state.camera_fov, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_set_stance(_stance : Stance):
	position_offset_target.y = _stance.camera_height
