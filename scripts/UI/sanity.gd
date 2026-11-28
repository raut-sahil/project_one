class_name PlayerSanity
extends Node

signal changed(value: float, max_value: float)
signal depleted

@export var max_sanity := 100.0
@export var regen_per_second := 6.0  
@export var regen_delay := 2.5     

var value := 100.0
var recovering := false             
var _since_hit := 99.0
var _depleted := false

func _ready() -> void:
	value = max_sanity
	changed.emit.call_deferred(value, max_sanity)

func drain(amount: float) -> void:
	if _depleted:
		return
	_since_hit = 0.0
	value = maxf(value - amount, 0.0)
	changed.emit(value, max_sanity)
	if value <= 0.0:
		_depleted = true
		depleted.emit()

func ratio() -> float:
	return value / max_sanity

func _process(delta: float) -> void:
	if _depleted:
		return
	_since_hit += delta
	if recovering and _since_hit >= regen_delay and value < max_sanity:
		value = minf(value + regen_per_second * delta, max_sanity)
		changed.emit(value, max_sanity)
