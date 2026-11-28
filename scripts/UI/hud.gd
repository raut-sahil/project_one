class_name GameHUD
extends Control

@export var objective: LampObjective
@export var joystick: Control     
@export var low_color := Color(1.0, 0.27, 0.22)

@export var sanity: PlayerSanity
var _sanity_bar: ProgressBar

var _keyboard := not DisplayServer.is_touchscreen_available()
var _tutorial: PanelContainer
var _prompt: Label

var _status: Label
var _header: Label
var _list: VBoxContainer
var _repair_btn: Button
var _banner: Label
var _rows := {}
var _online := 0
var _total := 0
var _required := 0
var _secs := -1

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false   # shown when the objective starts
	objective.started.connect(func(): _status.visible = true)
	if joystick:
		joystick.visible = false
		joystick.reparent.call_deferred(self, false)
	objective.power_changed.connect(_on_power_changed)
	objective.time_changed.connect(_on_time_changed)
	objective.repair_target_changed.connect(_on_target_changed)
	objective.completed.connect(func(): _show_banner("Power secured!"))
	objective.failed.connect(func():
		_show_banner("Your mind gave out" if objective.fail_reason == "sanity" else "Not enough generators online"))
	if sanity:
		sanity.changed.connect(func(v, m): _sanity_bar.value = v / m * 100.0)
	_hook_generators.call_deferred()

func show_controls() -> void:
	visible = true
	if joystick:
		joystick.visible = not _keyboard
	_tutorial.visible = _keyboard

func _hook_generators() -> void:
	for n in get_tree().get_nodes_in_group("generators"):
		var g := n as PowerGenerator
		g.low_changed.connect(_on_low_changed)
		g.health_changed.connect(_on_health_changed)
		if g.is_low:
			_add_row(g)

func _outlined(l: Label, size: int) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)

func _build() -> void:
	_status = Label.new()
	_outlined(_status, 26)
	_status.text = "Generators online  0 / 0"
	_status.visible = false
	add_child(_status)
	_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	_status.grow_horizontal = Control.GROW_DIRECTION_BOTH

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	box.grow_vertical = Control.GROW_DIRECTION_BOTH

	_header = Label.new()
	_outlined(_header, 22)
	_header.text = "REPAIR NEEDED"
	_header.modulate = low_color
	_header.visible = false
	box.add_child(_header)

	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)

	_repair_btn = Button.new()
	_repair_btn.text = "REPAIR"
	_repair_btn.custom_minimum_size = Vector2(240, 96)
	_repair_btn.focus_mode = Control.FOCUS_NONE
	_repair_btn.disabled = true   # enabled when a generator is in range
	add_child(_repair_btn)
	_repair_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 32)
	_repair_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_repair_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_repair_btn.button_down.connect(func(): objective.repairing = true)
	_repair_btn.button_up.connect(func(): objective.repairing = false)

	_banner = Label.new()
	_outlined(_banner, 40)
	_banner.visible = false
	add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	
	_repair_btn.visible = not _keyboard
	_prompt = Label.new()
	_outlined(_prompt, 28)
	_prompt.text = "Hold  [%s]  to repair" % _key_name("repair", "E")
	_prompt.visible = false
	add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 120)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_tutorial()
	
	var sbox := VBoxContainer.new()
	sbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sbox)
	sbox.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	sbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var sl := Label.new()
	sl.text = "SANITY"
	_outlined(sl, 18)
	sbox.add_child(sl)
	_sanity_bar = ProgressBar.new()
	_sanity_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sanity_bar.custom_minimum_size = Vector2(200, 16)
	_sanity_bar.show_percentage = false
	_sanity_bar.max_value = 100.0
	_sanity_bar.value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.6, 0.35, 0.9)
	fill.set_corner_radius_all(4)
	_sanity_bar.add_theme_stylebox_override("fill", fill)
	sbox.add_child(_sanity_bar)

func _key_name(action: String, fallback: String) -> String:
	if InputMap.has_action(action):
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				var code: int = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
				return OS.get_keycode_string(code)
	return fallback

func _build_tutorial() -> void:
	_tutorial = PanelContainer.new()
	_tutorial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	_tutorial.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	_tutorial.add_child(v)

	var title := Label.new()
	title.text = "CONTROLS"
	title.add_theme_font_size_override("font_size", 18)
	v.add_child(title)

	var lines := [
		[_key_name("forward", "W"), "Forward"],
		[_key_name("back", "S"), "Backward"],
		[_key_name("left", "A"), "Left"],
		[_key_name("right", "D"), "Right"],
		[_key_name("sprint", "Shift"), "Sprint"],
		[_key_name("repair", "E") + " (hold)", "Repair generator"],
		["Mouse", "Look around"],
		["Esc", "Release mouse"],
	]
	for l in lines:
		var lbl := Label.new()
		lbl.text = "%s  =  %s" % [l[0], l[1]]
		lbl.add_theme_font_size_override("font_size", 16)
		v.add_child(lbl)

	add_child(_tutorial)
	_tutorial.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)

func _on_power_changed(online: int, total: int, required: int) -> void:
	_online = online
	_total = total
	_required = required
	_refresh_status()

func _on_time_changed(seconds_left: int) -> void:
	_secs = seconds_left
	_refresh_status()

func _refresh_status() -> void:
	var s := "Generators online  %d / %d  (need %d)" % [_online, _total, _required]
	if _secs >= 0:
		s += "   ·   %d:%02d" % [floori(_secs / 60.0), _secs % 60]
	_status.text = s
	_status.modulate = Color.WHITE if _online == _total else (Color(1.0, 0.8, 0.5) if _online > _required else Color(1.0, 0.35, 0.3))

func _on_target_changed(g: PowerGenerator) -> void:
	_repair_btn.disabled = g == null
	_prompt.visible = _keyboard and g != null
	if g == null:
		objective.repairing = false

func _show_banner(text: String) -> void:
	_banner.text = text
	_banner.visible = true
	_repair_btn.disabled = true

func _on_low_changed(g: PowerGenerator, low: bool) -> void:
	if low and not _rows.has(g):
		_add_row(g)
	elif not low and _rows.has(g):
		_remove_row(g)

func _on_health_changed(g: PowerGenerator, _percent: int) -> void:
	if _rows.has(g):
		_update_row(g)

func _add_row(g: PowerGenerator) -> void:
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.25, 0.04, 0.04, 0.8)
	sb.border_color = low_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	row.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	var label := Label.new()
	v.add_child(label)
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(190, 14)
	bar.show_percentage = false
	bar.max_value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = low_color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	v.add_child(bar)

	_list.add_child(row)
	var tw := row.create_tween().set_loops()
	tw.tween_property(row, "modulate:a", 0.65, 0.5)
	tw.tween_property(row, "modulate:a", 1.0, 0.5)

	_rows[g] = {"row": row, "label": label, "bar": bar}
	_update_row(g)
	_header.visible = true

func _update_row(g: PowerGenerator) -> void:
	var r: Dictionary = _rows[g]
	(r["label"] as Label).text = "%s   %s" % [g.display_name, g.status_text()]
	(r["bar"] as ProgressBar).value = g.health_ratio() * 100.0

func _remove_row(g: PowerGenerator) -> void:
	(_rows[g]["row"] as Control).queue_free()
	_rows.erase(g)
	_header.visible = not _rows.is_empty()
