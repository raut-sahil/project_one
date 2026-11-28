extends Camera3D

@export var mouse_sensitivity = 0.003
@export var camera_distance = 20.0
@export var camera_height = 10.0
@export var min_pitch = -PI / 2.5
@export var max_pitch = PI / 2.5
@export var collision_radius = 4.0

var yaw = 0.0
var pitch = 0.0
var space_state: PhysicsDirectSpaceState3D

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	space_state = get_world_3d().direct_space_state

func _input(event):
	if event is InputEventMouseMotion:
		yaw -= event.relative.x * mouse_sensitivity
		pitch -= -event.relative.y * mouse_sensitivity
		pitch = clamp(pitch, min_pitch, max_pitch)	
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
func _process(delta):
	var parent_pos = get_parent().global_transform.origin
	
	# Calculate desired camera position based on yaw and pitch
	var cam_offset = Vector3(
		sin(yaw) * cos(pitch) * camera_distance,
		camera_height + sin(pitch) * camera_distance,
		cos(yaw) * cos(pitch) * camera_distance
	)
	
	var desired_pos = parent_pos + cam_offset
	var final_pos = desired_pos
	
	# Raycast downward from desired position to find ground level
	var down_query = PhysicsRayQueryParameters3D.create(desired_pos, desired_pos + Vector3(0, -500, 0))
	down_query.collision_mask = 1  # Only collide with layer 1 (terrain)
	
	var down_result = space_state.intersect_ray(down_query)
	
	if down_result:
		var ground_y = down_result.position.y
		# Keep camera above ground with buffer
		if desired_pos.y < ground_y + collision_radius:
			final_pos = Vector3(desired_pos.x, ground_y + collision_radius, desired_pos.z)
	
	global_position = final_pos
	look_at(parent_pos + Vector3(0, 2, 0), Vector3.UP)
