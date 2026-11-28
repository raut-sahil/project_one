extends CanvasLayer

@onready var jump_button = $JumpButton

func _ready():
	jump_button.connect("pressed", Callable(get_parent().get_node("CharacterRoot/CharacterBody3D"), "_jump"))
