class_name LampPost
extends Node3D

signal lit_changed(lamp: LampPost, lit: bool)

@export var generator: PowerGenerator       
@export var flicker_when_low := true
@export var fade_time := 0.4
@export var lit_energy := 12.0           

var lit := true

var _lights: Array[Light3D] = []
var _energy := {}
var _flicker_t := 0.0
var _tween: Tween

func _ready() -> void:
	add_to_group("lamps")
	if generator == null:
		for c in get_children():
			if c is PowerGenerator:
				generator = c
				break
	for n in find_children("*", "Light3D", true, false):
		if generator and generator.is_ancestor_of(n):
			continue   
		var l := n as Light3D
		_lights.append(l)
		_energy[l] = lit_energy if lit_energy > 0.0 else l.light_energy
	if generator:
		generator.power_changed.connect(_on_power_changed)
		generator.low_changed.connect(_on_low_changed)
		_apply(generator.is_on, true)

func _process(delta: float) -> void:
	if not (lit and flicker_when_low and generator and generator.is_low):
		return
	_flicker_t -= delta
	if _flicker_t <= 0.0:
		_flicker_t = randf_range(0.04, 0.18)
		for l in _lights:
			l.light_energy = _energy[l] * randf_range(0.25, 1.0)

func _on_power_changed(_g: PowerGenerator, on: bool) -> void:
	_apply(on, false)

func _on_low_changed(_g: PowerGenerator, low: bool) -> void:
	if not low and lit:
		for l in _lights:
			l.light_energy = _energy[l]

func _apply(on: bool, instant: bool) -> void:
	var changed := on != lit
	lit = on
	if _tween:
		_tween.kill()
	if instant or fade_time <= 0.0:
		for l in _lights:
			l.light_energy = _energy[l] if on else 0.0
			l.visible = on
	else:
		_tween = create_tween().set_parallel(true)
		for l in _lights:
			if on:
				l.visible = true
			_tween.tween_property(l, "light_energy", _energy[l] if on else 0.0, fade_time)
		if not on:
			_tween.chain().tween_callback(_hide_lights)
	if changed:
		lit_changed.emit(self, on)

func _hide_lights() -> void:
	for l in _lights:
		l.visible = false
