extends CharacterBody3D

@export var speed = 25.0
@export var jump_velocity = 4.5
@export var roll_radius = 2.0

# Get the gravity from the project settings to be synced with RigidBody nodes.
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")

var touch_direction = Vector2()
var touch_start = Vector2()
var is_touching = false
var max_touch_distance = 100.0
var camera: Camera3D

func _ready():
	camera = get_node("Camera3D")

func _input(event):
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_start = event.position
			is_touching = true
		else:
			is_touching = false
			touch_direction = Vector2()
	elif event is InputEventScreenDrag and is_touching:
		var delta = event.position - touch_start
		var length = delta.length()
		if length > max_touch_distance:
			delta = delta.normalized() * max_touch_distance
		touch_direction = delta / max_touch_distance

func _process(_delta: float) -> void:
	RenderingServer.global_shader_parameter_set("player_pos", global_position)
	
func _physics_process(delta):
	# Add the gravity.
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Handle Jump.
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jump_velocity

	# Get the input direction and convert to camera-relative movement
	var input_dir = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	
	if input_dir != Vector2():
		# Get camera forward and right directions (ignore vertical component)
		var cam_forward = camera.global_transform.basis.z
		var cam_right = camera.global_transform.basis.x
		cam_forward.y = 0
		cam_right.y = 0
		cam_forward = cam_forward.normalized()
		cam_right = cam_right.normalized()
		
		# Apply movement in camera-relative space
		var move_dir = (cam_forward * input_dir.y + cam_right * input_dir.x).normalized()
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	# Roll the mesh visually based on actual horizontal movement distance
	if get_child_count() > 0:
		var mesh = get_node("CharacterMesh")
		if mesh:
			var horizontal_speed = Vector2(velocity.x, velocity.z).length()
			if horizontal_speed > 0.01:
				var roll_angle = horizontal_speed * delta / roll_radius
				mesh.rotate_x(velocity.z * delta / roll_radius)
				mesh.rotate_z(-velocity.x * delta / roll_radius)

	move_and_slide()

func _jump():
	if is_on_floor():
		velocity.y = jump_velocity
