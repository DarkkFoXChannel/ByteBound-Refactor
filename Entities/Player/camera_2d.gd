extends Camera2D

@export var player: CharacterBody2D = GameManager.player

var desired_offset: Vector2
var min_offset: int = -200
var max_offset: int = 200

func _physics_process(_delta: float) -> void:
	desired_offset = (get_local_mouse_position() - position) * 0.05
	desired_offset.x = clamp(desired_offset.x, min_offset, max_offset)
	desired_offset.y = clamp(desired_offset.y, min_offset / 2.0, max_offset / 2.0)
	
	position = desired_offset

	
