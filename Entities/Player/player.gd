extends CharacterBody2D

const ATTACK_SWING: PackedScene = preload("res://Entities/Player/attack_swing.tscn")
# Кадр анимации удара, на котором урон доходит до цели (как в первой ByteBound)
const HIT_FRAME: int = 1

@export var base_speed: float = 75.0
@export var affected_speed_multiplier: float = 1.0

@onready var inventory: Node = get_node("Inventory")
@onready var equipment: Node = get_node("Equipment")

var speed: float:
	get:
		return base_speed * affected_speed_multiplier
var swing: AnimatedSprite2D = null

func _ready() -> void:
	GameManager.player = self
	swing = ATTACK_SWING.instantiate()
	add_child(swing)
	swing.frame_changed.connect(_on_swing_frame_changed)
	swing.animation_finished.connect(_on_swing_finished)

func _process(_delta: float) -> void:
	if swing.visible:
		swing.look_at(get_global_mouse_position())

func _physics_process(_delta: float) -> void:
	var direction: Vector2 = Vector2.ZERO if GameManager.is_typing() else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if direction != Vector2.ZERO:
		velocity = direction * speed
		move_and_slide()
	else:
		velocity = Vector2.ZERO

func _input(event: InputEvent) -> void:
	# Курсор над интерфейсом или за окном — в мир не кликаем
	if not GameManager.is_mouse_over_world() or GameManager.is_typing():
		return
	if event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("dismantle"):
		EventBus.cell_dismantle.emit(get_global_mouse_position())
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and can_attack():
		attack()

func interact():
	var mouse_pos: Vector2 = get_global_mouse_position()
	EventBus.cell_interaction.emit(mouse_pos)

# ЛКМ в режиме стройки ставит постройку, а на карте мир не трогаем
func can_attack() -> bool:
	return GameManager.buildings.build_item == "" and not GameManager.camera.is_map_view

func attack() -> void:
	if swing.is_playing():
		return
	swing.visible = true
	swing.look_at(get_global_mouse_position())
	swing.set_frame_and_progress(0, 0.0)
	swing.play("attack")

func _on_swing_frame_changed() -> void:
	if swing.is_playing() and swing.frame == HIT_FRAME:
		GameManager.world.hit_object(get_global_mouse_position())

# ЛКМ всё ещё зажата — следующий удар
func _on_swing_finished() -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and GameManager.is_mouse_over_world() and can_attack():
		swing.set_frame_and_progress(0, 0.0)
		swing.play("attack")
	else:
		swing.visible = false
