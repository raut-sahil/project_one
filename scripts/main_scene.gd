extends Node3D

@export var intro_camera: Camera3D    
@export var player_camera: Camera3D  
@export var player: Node  
@export var tap_hint: CanvasItem  
@export var virtual_joystick: VirtualJoystick
@export var hud: GameHUD  

@export_group("Objective")
@export var objective: LampObjective
@export var portal: PortalThirdPerson
@export var start_objective_on_portal := true  

@export var loader_grace := 0.3   
var _started := false

@export var tap_area: Control

func _ready() -> void:
	if intro_camera:
		intro_camera.make_current()
	if player:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	tap_area.tapped.connect(_start_game)
	if objective and portal and start_objective_on_portal:
		portal.camera_entered.connect(objective.start)
		
	var w := get_window()
	print("window: ", w.size, "  visible rect: ", get_viewport().get_visible_rect().size,
		"  mode: ", w.content_scale_mode, "  aspect: ", w.content_scale_aspect, "  base: ", w.content_scale_size)

func _start_game() -> void:
	if _started:
		return
	_started = true
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	tap_area.visible = false 
	if tap_hint:
		tap_hint.visible = false
	if player_camera:
		player_camera.make_current()

	await _wait_for_loader()  

	if player:
		player.process_mode = Node.PROCESS_MODE_INHERIT
	if hud:
		hud.show_controls()
	if objective and not start_objective_on_portal:
		objective.start()

func _wait_for_loader() -> void:
	await get_tree().create_timer(loader_grace).timeout 
	while _loader_visible():
		await get_tree().process_frame
	for i in 3:                          
		await get_tree().process_frame

func _loader_visible() -> bool:
	for n in get_tree().get_nodes_in_group("loader"):
		if n.get("visible") == true:
			return true
	return false
