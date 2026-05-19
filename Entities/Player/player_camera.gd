extends Camera2D

@export var player: CharacterBody2D = GameManager.player
@export_range(1, 15) var camera_smoothness: float = 6.0

func _process(_delta: float) -> void:
	if not player:
		return
	
	global_position = global_position.lerp(player.global_position, camera_smoothness * _delta)