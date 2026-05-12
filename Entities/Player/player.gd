extends CharacterBody2D


@export var base_speed: float = 75.0
@export var affected_speed_multiplier: float = 1.0
var speed: float: 
	get:
		return base_speed * affected_speed_multiplier

func _physics_process(_delta: float) -> void:
	var direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if direction != Vector2.ZERO:
		velocity = direction * speed
		move_and_slide()
	else: 
		velocity = Vector2.ZERO

	


