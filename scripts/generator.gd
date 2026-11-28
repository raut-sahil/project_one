class_name PowerGenerator
extends Node3D

signal health_changed(gen: PowerGenerator, percent: int)
signal low_changed(gen: PowerGenerator, is_low: bool)
signal power_changed(gen: PowerGenerator, is_on: bool)

@export var display_name := ""                       
@export var max_health := 100.0
@export var decay_per_second := Vector2(0.7, 1.2)    
@export_range(0.0, 1.0) var low_threshold := 0.25    
@export_range(0.0, 1.0) var restart_ratio := 0.15   
@export_group("3D label")
@export var label_offset := Vector3(-1.5, 1.0, 0.0)   
@export var label_pixel_size := 0.01              
@export var label_fixed_size := false               
@export var label_visible_range := 60.0             

var health := 0.0
var active := false       
var is_on := true
var is_low := false

var _rate := 1.0
var _label: Label3D
var _last_percent := -1
var _pulse := 0.0

func _ready() -> void:
	add_to_group("generators")
	health = max_health
	_rate = randf_range(decay_per_second.x, decay_per_second.y)
	if display_name.is_empty():
		var p := get_parent()
		display_name = "%s generator" % (p.name if p else name)
	_make_label()
	_refresh(true)

func _process(delta: float) -> void:
	if is_low:
		_pulse += delta * 6.0
		_label.modulate.a = 0.7 + 0.3 * sin(_pulse)
	if not active or health <= 0.0:
		return
	health = maxf(health - _rate * delta, 0.0)
	_refresh(false)

func repair(amount: float) -> void:
	if health >= max_health:
		return
	health = minf(health + amount, max_health)
	_refresh(false)

func health_ratio() -> float:
	return health / max_health

func status_text() -> String:
	return "%d%%" % _last_percent if is_on else "OFFLINE"

func _make_label() -> void:
	_label = Label3D.new()
	_label.name = "HealthLabel"
	_label.top_level = true                 # ignore the generator's scale and rotation
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = label_pixel_size
	_label.fixed_size = label_fixed_size
	_label.font_size = 64
	_label.outline_size = 16
	_label.outline_modulate = Color(0, 0, 0, 0.9)
	_label.shaded = false
	if label_visible_range > 0.0:
		_label.visibility_range_end = label_visible_range
		_label.visibility_range_end_margin = 5.0
		_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(_label)
	_label.global_position = global_position + global_transform.basis.orthonormalized() * label_offset

func _refresh(force: bool) -> void:
	var ratio := health / max_health
	var percent := ceili(ratio * 100.0)
	var changed := percent != _last_percent

	var on := is_on
	if is_on and health <= 0.0:
		on = false
	elif not is_on and ratio >= restart_ratio:
		on = true
	if on != is_on:
		is_on = on
		changed = true
		power_changed.emit(self, is_on)

	var low := ratio < low_threshold
	if low != is_low:
		is_low = low
		if not low:
			_label.modulate.a = 1.0
		low_changed.emit(self, low)

	if force or changed:
		_last_percent = percent
		_label.text = status_text()
		var c := Color.from_hsv(ratio * 0.33, 0.85, 1.0)   # red -> green
		_label.modulate = Color(c.r, c.g, c.b, _label.modulate.a)
		health_changed.emit(self, percent)
