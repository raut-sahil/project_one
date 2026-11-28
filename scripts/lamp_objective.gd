class_name LampObjective
extends Node

signal started
signal power_changed(online: int, total: int, required: int)
signal time_changed(seconds_left: int)
signal repair_target_changed(gen: PowerGenerator)
signal completed
signal failed

@export var survive_seconds := 180.0    
@export var min_generators_on := 3      
@export var repair_radius := 4.0       
@export var repair_per_second := 35.0    

var running := false
var repairing := false   
var fail_reason := ""                

var _generators: Array[PowerGenerator] = []
var _player: Node3D
var _target: PowerGenerator
var _time_left := 0.0
var _last_sec := -1

func _ready() -> void:
	_collect.call_deferred()   

func fail_now(reason: String = "") -> void:
	if not running:
		return
	fail_reason = reason
	_finish(false)

func _collect() -> void:
	for n in get_tree().get_nodes_in_group("generators"):
		var g := n as PowerGenerator
		_generators.append(g)
		g.power_changed.connect(_on_generator_power_changed)
	_recount()

func start() -> void:
	if running:
		return
	_player = get_tree().get_first_node_in_group("Player") as Node3D
	if _player == null:
		push_warning("LampObjective: no node in group 'Player', repairing will not work.")
	running = true
	_time_left = survive_seconds
	_last_sec = -1
	for g in _generators:
		g.active = true
	started.emit()
	_recount()

func _process(delta: float) -> void:
	if not running:
		return
	if _player:
		var t := _nearest_generator()
		if t != _target:
			_target = t
			repair_target_changed.emit(_target)
		var held := repairing or (InputMap.has_action("repair") and Input.is_action_pressed("repair"))
		if held and _target:
			_target.repair(repair_per_second * delta)
	if survive_seconds > 0.0:
		_time_left -= delta
		var s := ceili(maxf(_time_left, 0.0))
		if s != _last_sec:
			_last_sec = s
			time_changed.emit(s)
		if _time_left <= 0.0:
			_finish(true)

func _nearest_generator() -> PowerGenerator:
	var best: PowerGenerator = null
	var best_d := repair_radius
	for g in _generators:
		if g.health >= g.max_health:
			continue
		var d := g.global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = g
	return best

func _on_generator_power_changed(_g: PowerGenerator, _on: bool) -> void:
	_recount()

func _recount() -> void:
	var online := 0
	for g in _generators:
		if g.is_on:
			online += 1
	var required := mini(min_generators_on, _generators.size())
	power_changed.emit(online, _generators.size(), required)
	if running and online < required:
		_finish(false)

func _finish(won: bool) -> void:
	running = false
	repairing = false
	for g in _generators:
		g.active = false
	_target = null
	repair_target_changed.emit(null)
	if won:
		completed.emit()
	else:
		failed.emit()
