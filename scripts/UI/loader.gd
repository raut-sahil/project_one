extends Control

@export_file("*.tscn") var target_scene_path: String
@export var target_extra_props: Array[String] = []

@export var phase_timeout := 20.0
@export var warmup_frames := 4

@onready var label: Label = $Label
@onready var bar: ProgressBar = $ProgressBar

const W_LOAD := 0.40
const W_INSTANCE := 0.05
const W_TERRAIN := 0.15
const W_SCATTER := 0.35
const W_WARMUP := 0.05

var _busy := false
var _progress := 0.0
var _scatter_done := {}

func _ready() -> void:
	add_to_group("loader") 
	bar.min_value = 0
	bar.max_value = 100
	visible = false
	print("Loader started, target: ", target_scene_path)
	change_scene(target_scene_path, target_extra_props)

func _set_progress(value: float, text: String) -> void:
	_progress = maxf(_progress, value)   # never go backwards
	bar.value = lerpf(bar.value, _progress * 100.0, 0.5)
	label.text = text

func change_scene(path: String, extra_props: Array[String] = []) -> void:
	if _busy:
		return
	_busy = true
	_progress = 0.0
	bar.value = 0
	visible = true
	await get_tree().process_frame   # let the loader draw once

	var paths: Array[String] = [path]
	paths.append_array(extra_props)
	for p in paths:
		ResourceLoader.load_threaded_request(p)

	var loaded := {}
	while loaded.size() < paths.size():
		var total := 0.0
		for p in paths:
			if loaded.has(p):
				total += 1.0
				continue
			var prog := []
			match ResourceLoader.load_threaded_get_status(p, prog):
				ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					total += prog[0]
				ResourceLoader.THREAD_LOAD_LOADED:
					loaded[p] = ResourceLoader.load_threaded_get(p)
					total += 1.0
				_:
					push_error("Failed to load: " + p)
					visible = false
					_busy = false
					return
		_set_progress(W_LOAD * total / paths.size(), "Loading resources...")
		await get_tree().process_frame

	_set_progress(W_LOAD, "Building scene...")
	await get_tree().process_frame
	
	var scene: Node = (loaded[path] as PackedScene).instantiate()

	var terrains: Array[Node] = []
	var scatters: Array[Node] = []
	_collect(scene, terrains, scatters)
	print("Loader found terrains: ", terrains.size(), " scatters: ", scatters.size())
	print("renderer: %s | web: %s | threads: %s | scatters: %d" % [
		RenderingServer.get_current_rendering_method(), OS.has_feature("web"),
		OS.has_feature("threads"), scatters.size()])
	await get_tree().create_timer(4.0).timeout

	_scatter_done.clear()
	for s in scatters:
		s.build_completed.connect(_on_scatter_done.bind(s))

	get_tree().root.add_child(scene)
	_set_progress(W_LOAD + W_INSTANCE, "Preparing world...")
	await get_tree().process_frame

	var base := W_LOAD + W_INSTANCE
	if terrains.size() > 0:
		var t := 0.0
		while t < phase_timeout and not _terrains_ready(terrains):
			_set_progress(base + W_TERRAIN * 0.5, "Shaping terrain...")
			t += get_process_delta_time()
			await get_tree().process_frame
		for i in 2:
			await get_tree().process_frame
	base += W_TERRAIN
	_set_progress(base, "Planting grass...")

	if scatters.size() > 0:
		var t := 0.0
		while t < phase_timeout and _scatter_done.size() < scatters.size():
			var frac := float(_scatter_done.size()) / scatters.size()
			_set_progress(base + W_SCATTER * 0.5 * frac,
				"Planting grass... (%d/%d)" % [_scatter_done.size(), scatters.size()])
			t += get_process_delta_time()
			await get_tree().process_frame

		if terrains.size() > 0:
			await get_tree().physics_frame
			await get_tree().physics_frame
			_scatter_done.clear()
			for s in scatters:
				s.rebuild()
			t = 0.0
			while t < phase_timeout and _scatter_done.size() < scatters.size():
				var frac2 := float(_scatter_done.size()) / scatters.size()
				_set_progress(base + W_SCATTER * (0.5 + 0.5 * frac2),
					"Placing props... (%d/%d)" % [_scatter_done.size(), scatters.size()])
				t += get_process_delta_time()
				await get_tree().process_frame
		if _scatter_done.size() < scatters.size():
			push_warning("Scatter timeout, continuing anyway.")
			for s in scatters:
				for c in s.find_children("*", "MultiMeshInstance3D", true, false):
					print(s.name, " instances: ", c.multimesh.instance_count,
						" visible: ", c.is_visible_in_tree(),
						" mat: ", c.material_override)
	base += W_SCATTER
	
	for i in warmup_frames:
		_set_progress(base + W_WARMUP * float(i + 1) / warmup_frames, "Almost there...")
		await get_tree().process_frame

	var old := get_tree().current_scene
	get_tree().current_scene = scene

	_set_progress(1.0, "Done!")
	await get_tree().create_timer(0.2).timeout
	if old:
		old.queue_free()

func _on_scatter_done(s: Node) -> void:
	_scatter_done[s] = true

func _set_visible(n: Node, v: bool) -> void:
	if n is Node3D or n is CanvasItem:
		n.visible = v

func _collect(node: Node, terrains: Array[Node], scatters: Array[Node]) -> void:
	if node.has_signal("build_completed"):
		scatters.append(node)
	elif _is_hterrain(node):
		terrains.append(node)
	for c in node.get_children():
		_collect(c, terrains, scatters)

func _is_hterrain(n: Node) -> bool:
	var s: Script = n.get_script()
	if s and s.has_method("get_global_name") and s.get_global_name() == &"HTerrain":
		return true
	return n.has_method("get_data") and n.has_method("get_chunk_size")

func _terrains_ready(terrains: Array[Node]) -> bool:
	for t in terrains:
		var data = t.get_data()
		if data == null or data.get_resolution() <= 0:
			return false
		if data.get_image(0) == null:
			return false
	return true
