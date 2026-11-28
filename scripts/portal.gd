extends Node3D
class_name PortalThirdPerson
# Third-person portal. Put this on a node that is NOT a child of the player.
#
# NOTE: the portal camera copies your camera's pose relative to the portal, so it moves when you move.
# That is what lets your real character be seen on the other side while your camera is still outside.
# Stage 1: the portal camera mirrors your camera, so the quad is a window into the destination.
# Stage 2: when the character's body crosses the quad it is moved to the destination (the camera
#          rig comes with it, but a "split" camera keeps showing the day-world view, so the screen
#          does not change). You see your character standing in the portal picture.
# Stage 3: as you move forward, your real camera approaches the quad from the day-world side.
#          When it reaches the quad, we switch to the real camera. The quad fills the view at that
#          moment, so the swap is invisible.

signal body_entered(m: Transform3D, yaw_delta: float)
signal camera_entered
signal camera_oriented(yaw_delta: float, pitch_delta: float)   # add these to your controller's own yaw/pitch variables
signal camera_aligned(yaw: float, pitch: float)  

@export var player: Node3D                       # CharacterBody3D
@export var main_camera: Camera3D                # your third-person Camera3D
@export var camera_rig: Node3D                   # optional: pivot/arm, only needed if it is NOT a child of the player
@export var exit_portal: Node3D                  # marker at the destination, its +Z faces the open space
@export var viewport: SubViewport                # SubViewport used by the quad
@export var portal_camera: Camera3D              # Camera3D inside that SubViewport
@export var portal_mesh: MeshInstance3D          # the quad (QuadMesh, faces +Z) using portal_surface_screen.gdshader
@export var destination_environment: Environment # your NIGHT Environment resource (if empty, it is looked up automatically)
@export var light_node: DirectionalLight3D
@export var day_water_body: MeshInstance3D
@export var quad_size_override := Vector2.ZERO   # width, height of the quad in meters; set this if the picture looks squashed
@export var ignored_colliders: Array[CollisionObject3D] = []   # walls/rocks the player must be able to walk through
@export var body_trigger_z := -0.3               # player center triggers at this distance along the quad's Z (negative = behind it)
@export var switch_distance := 0.35              # camera swap distance in front of the quad
@export var edge_margin := 0.15
@export_range(0.25, 1.0, 0.05) var resolution_scale := 1.0
@export_group("After entering")
@export var hide_quad_after_enter := true        # hide the quad once the camera has gone through
@export var keep_portal_camera_tracking := true  # portal camera keeps following the main camera afterwards
@export var pause_viewport_after_enter := false  # true = stop rendering the SubViewport (saves GPU on phones)
@export var orient_to_portal_view := true        # turn the main camera to the direction the portal showed
@export var yaw_node: Node3D                     # node your controller turns left/right (e.g. camera pivot); empty = camera_rig
@export var pitch_node: Node3D                   # node your controller tilts up/down (e.g. spring arm); optional
@export_group("")
@export var debug := false
@export_group("Dissolve")
@export var day_environment: Environment        # the Environment whose sky uses sky_dissolve.gdshader
@export var dissolve_time := 3.0
@export var day_light_energy := 1.0
@export var night_light_energy := 0.1
@export var day_water_sky_color := Color(0.78, 0.94, 1.0)
@export var night_water_sky_color := Color.BLACK
@export_group("")
var _sky_mat: ShaderMaterial

var _flip := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
var _split := false
var _done := false
var _split_cam: Camera3D
var _prev_lz := 0.0
var _night_env: Environment

var _align_basis := Basis.IDENTITY
var _align_frames := 0

func _ready() -> void:
	process_priority = 100   # run after the player and the camera rig have updated
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	portal_camera.current = true
	_night_env = _resolve_environment()
	portal_camera.environment = _night_env

	if player is PhysicsBody3D:
		for c in ignored_colliders:
			(player as PhysicsBody3D).add_collision_exception_with(c)

	_split_cam = Camera3D.new()
	add_child(_split_cam)
	_split_cam.top_level = true

	get_viewport().size_changed.connect(_sync_viewport)
	_sync_viewport()
	call_deferred("_sync_viewport")
	_prev_lz = _player_local().z

func _process(_delta: float) -> void:
	if viewport.size != _expected_size():
		_sync_viewport()
	if _align_frames > 0:
		_apply_alignment()
		_align_frames -= 1
	if _split:
		var v := _m_ba() * main_camera.global_transform
		_split_cam.global_transform = v
		_update_portal_camera(v)
		_check_camera_crossing(v)
	else:
		if not _done or keep_portal_camera_tracking:
			_update_portal_camera(main_camera.global_transform)
		if not _done:
			_check_body_crossing()


func _a() -> Transform3D:
	return portal_mesh.global_transform.orthonormalized()

func _b() -> Transform3D:
	return exit_portal.global_transform.orthonormalized()

func _m_ab() -> Transform3D:   # day world -> destination
	return _b() * _flip * _a().affine_inverse()

func _m_ba() -> Transform3D:   # destination -> day world
	return _a() * _flip * _b().affine_inverse()

func _player_local() -> Vector3:
	return _a().affine_inverse() * player.global_position

func _quad_size() -> Vector2:
	if quad_size_override != Vector2.ZERO:
		return quad_size_override
	var m := portal_mesh.mesh
	var sc := portal_mesh.global_transform.basis.get_scale()
	if m is QuadMesh:
		return Vector2(m.size.x * sc.x, m.size.y * sc.y)
	if m is PlaneMesh:   # a PlaneMesh lies flat: its height is along Z
		return Vector2(m.size.x * sc.x, m.size.y * sc.z)
	var a := m.get_aabb().size * sc
	return Vector2(a.x, a.y if a.y > 0.001 else a.z)

func _expected_size() -> Vector2i:
	var q := _quad_size()
	var aspect := q.x / maxf(q.y, 0.001)
	var long_side := maxf(float(get_window().size.x), float(get_window().size.y)) * resolution_scale
	var s := Vector2(long_side, long_side / aspect) if aspect >= 1.0 else Vector2(long_side * aspect, long_side)
	return Vector2i(s.round()).max(Vector2i.ONE)

func _sync_viewport() -> void:
	var main_vp := get_viewport()
	var vr := main_vp.get_visible_rect().size
	var win := Vector2(get_window().size)
	var density := minf(win.x / maxf(vr.x, 1.0), win.y / maxf(vr.y, 1.0))
	var px := vr * density * resolution_scale
	var size := _expected_size()
	if viewport.size != size:
		viewport.size = size
	viewport.msaa_3d = main_vp.msaa_3d
	viewport.screen_space_aa = main_vp.screen_space_aa
	viewport.use_taa = main_vp.use_taa

func _update_portal_camera(pose: Transform3D) -> void:
	var q := _quad_size()
	var e := _a().affine_inverse() * pose.origin  
	if e.z < 0.05:
		return  

	var fb := _b()
	portal_camera.global_transform = Transform3D(fb.basis, fb * e)

	portal_camera.projection = Camera3D.PROJECTION_FRUSTUM
	portal_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	portal_camera.near = maxf(e.z, 0.05)      
	portal_camera.far = main_camera.far
	portal_camera.size = q.y      
	portal_camera.frustum_offset = Vector2(-e.x, -e.y)

func _check_body_crossing() -> void:
	var lp := _player_local()
	var half := _quad_size() * 0.5
	var inside_x := absf(lp.x) < half.x - 0.1
	var inside_y := lp.y > -half.y - 0.3 and lp.y < half.y
	if debug:
		print("portal player local=", lp, " inside_x=", inside_x, " inside_y=", inside_y)
	if _prev_lz > body_trigger_z and lp.z <= body_trigger_z and inside_x and inside_y:
		_teleport_body()
		_prev_lz = _player_local().z
	else:
		_prev_lz = lp.z

func _teleport_body() -> void:
	var m := _m_ab()
	player.global_transform = m * player.global_transform
	if player is CharacterBody3D:
		player.velocity = m.basis * player.velocity
	if camera_rig and not player.is_ancestor_of(camera_rig):
		camera_rig.global_transform = m * camera_rig.global_transform
	if player.has_method("reset_physics_interpolation"):
		player.reset_physics_interpolation()

	_split_cam.fov = main_camera.fov
	_split_cam.near = main_camera.near
	_split_cam.far = main_camera.far
	_split_cam.keep_aspect = main_camera.keep_aspect
	_split_cam.cull_mask = main_camera.cull_mask
	_split_cam.environment = main_camera.environment
	_split_cam.attributes = main_camera.attributes
	_split_cam.global_transform = _m_ba() * main_camera.global_transform
	_split_cam.make_current()
	_split = true

	body_entered.emit(m, m.basis.get_euler(EULER_ORDER_YXZ).y)
	
func _check_camera_crossing(v: Transform3D) -> void:
	var lp := _a().affine_inverse() * v.origin
	var half := _quad_size() * 0.5
	var inside := absf(lp.x) < half.x - edge_margin and absf(lp.y) < half.y - edge_margin
	if debug:
		print("portal camera local=", lp, " inside=", inside)
	if (lp.z <= switch_distance and inside) or lp.z <= -0.5:
		_end_split()

func _end_split() -> void:
	var target := _m_ab() * _split_cam.global_transform 
	main_camera.make_current()
	var active := get_viewport().get_camera_3d()
	if active and active != main_camera:
		push_warning("PortalThirdPerson: the active camera is '%s', not '%s'. Assign the active one to main_camera." % [active.name, main_camera.name])
		active.environment = _night_env
	if _night_env == null:
		push_warning("PortalThirdPerson: no night Environment found. Assign 'destination_environment' in the inspector.")
	if debug:
		print("portal environment applied: ", _night_env)
	_split = false
	_done = true

	if orient_to_portal_view:
		_align_basis = target.basis
		_align_frames = 3  
		_apply_alignment()
		var e := target.basis.get_euler(EULER_ORDER_YXZ)
		camera_aligned.emit(e.y, e.x)
	if hide_quad_after_enter:
		portal_mesh.visible = false
	if pause_viewport_after_enter:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	camera_entered.emit()

func _apply_alignment() -> void:
	_orient_main_camera_to(Transform3D(_align_basis, main_camera.global_position))
	main_camera.global_basis = _align_basis   

func _orient_main_camera_to(target: Transform3D) -> void:
	var cur := main_camera.global_transform.basis.get_euler(EULER_ORDER_YXZ)
	var tgt := target.basis.get_euler(EULER_ORDER_YXZ)
	var dyaw := wrapf(tgt.y - cur.y, -PI, PI)
	var dpitch := tgt.x - cur.x
	if absf(dyaw) < 0.0005 and absf(dpitch) < 0.0005:
		return
	player.global_rotate(Vector3.UP, dyaw)  
	main_camera.rotation.x += dpitch 
	camera_oriented.emit(dyaw, dpitch)


# ---------- environment lookup ----------
func _resolve_environment() -> Environment:
	if destination_environment:
		return destination_environment
	if portal_camera.environment:
		return portal_camera.environment
	var we := _find_world_environment(viewport)
	if we:
		return we.environment
	return null


func _find_world_environment(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n
	for c in n.get_children():
		var r := _find_world_environment(c)
		if r:
			return r
	return null

func _start_dissolve() -> void:
	if day_environment == null or not (day_environment.sky and day_environment.sky.sky_material is ShaderMaterial):
		push_warning("PortalThirdPerson: assign 'day_environment' with a sky using sky_dissolve.gdshader.")
		main_camera.environment = _night_env
		_apply_night_look(1.0)
		return

	_sky_mat = day_environment.sky.sky_material
	_sky_mat.set_shader_parameter("progress", 0.0)
	main_camera.environment = day_environment

	var tw := create_tween()
	tw.tween_method(_apply_night_look, 0.0, 1.0, dissolve_time) \
		.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)

func _apply_night_look(t: float) -> void:
	if _sky_mat:
		_sky_mat.set_shader_parameter("progress", t)
	if light_node:
		light_node.light_energy = night_light_energy
	if day_water_body:
		day_water_body.set_instance_shader_parameter("sky_color", night_water_sky_color)
