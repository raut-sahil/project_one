extends Node3D

@onready var grass_material = preload("res://shaders/wind_grass.tres")
@onready var player = $CharacterRoot/CharacterBody3D

func _process(delta):
	if player and grass_material:
		grass_material.set_shader_parameter("interracting_object_pos", player.global_position)
