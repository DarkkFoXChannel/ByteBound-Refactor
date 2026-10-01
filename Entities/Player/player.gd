extends CharacterBody2D

@export var base_speed: float = 75.0
@export var affected_speed_multiplier: float = 1.0

@onready var inventory: Node = get_node("Inventory")
@onready var equipment: Node = get_node("Equipment")

var speed: float:
	get:
		return base_speed * affected_speed_multiplier

func _ready() -> void:
	GameManager.player = self

func _physics_process(_delta: float) -> void:
	var direction: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if direction != Vector2.ZERO:
		velocity = direction * speed
		move_and_slide()
	else:
		velocity = Vector2.ZERO

func _input(event: InputEvent) -> void:
	# Курсор над интерфейсом или за окном — в мир не кликаем
	if not GameManager.is_mouse_over_world():
		return
	if event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("dismantle"):
		EventBus.cell_dismantle.emit(get_global_mouse_position())

func interact():
	var mouse_pos: Vector2 = get_global_mouse_position()
	EventBus.cell_interaction.emit(mouse_pos)
