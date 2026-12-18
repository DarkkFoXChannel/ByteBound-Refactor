extends CharacterBody2D

# Персонаж пака Tiny Factory: стоит, ходит и бьёт в сторону курсора — топором по дереву, киркой
# по камню и руде. Листы 4x4 кадра по 32x32, ряды — вниз, вверх, вправо, влево
const SHEETS: Dictionary = {
	idle = preload("res://Tiny Factory/Assets/Character/Character_Idle_Spritesheet.png"),
	walk = preload("res://Tiny Factory/Assets/Character/Character_Walking_Spritesheet.png"),
	axe = preload("res://Tiny Factory/Assets/Character/Character_Axe_Spritesheet.png"),
	pickaxe = preload("res://Tiny Factory/Assets/Character/Character_Pickaxe_Spritesheet.png"),
}
const FACINGS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
const ANIMATION_FPS: float = 10.0
# Кадр взмаха, на котором инструмент опускается и удар доходит до цели
const HIT_FRAME: int = 2

@export var base_speed: float = 75.0
@export var affected_speed_multiplier: float = 1.0

@onready var inventory: Node = get_node("Inventory")
@onready var equipment: Node = get_node("Equipment")
@onready var body: AnimatedSprite2D = get_node("Body")

var hotbar := preload("res://Entities/Player/build_hotbar.gd").new()
var speed: float:
	get:
		return base_speed * affected_speed_multiplier
var facing: Vector2i = Vector2i.DOWN
var is_attacking: bool = false

func _ready() -> void:
	GameManager.player = self
	body.sprite_frames = _make_frames()
	body.frame_changed.connect(_on_body_frame_changed)
	body.animation_finished.connect(_on_swing_finished)
	_play("idle")

static func _make_frames() -> SpriteFrames:
	var frames: SpriteFrames = SpriteFrames.new()
	frames.remove_animation("default")
	for action in SHEETS:
		for row in FACINGS.size():
			var animation: String = "%s_%d" % [action, row]
			frames.add_animation(animation)
			frames.set_animation_speed(animation, ANIMATION_FPS)
			frames.set_animation_loop(animation, action == "idle" or action == "walk")
			for column in 4:
				var atlas: AtlasTexture = AtlasTexture.new()
				atlas.atlas = SHEETS[action]
				atlas.region = Rect2(column * 32, row * 32, 32, 32)
				atlas.filter_clip = true
				frames.add_frame(animation, atlas)
	return frames

func _play(action: String) -> void:
	var animation: String = "%s_%d" % [action, FACINGS.find(facing)]
	if body.animation != animation:
		body.play(animation)

func _physics_process(_delta: float) -> void:
	var direction: Vector2 = Vector2.ZERO if GameManager.is_typing() else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if direction != Vector2.ZERO:
		velocity = direction * speed
		move_and_slide()
	else:
		velocity = Vector2.ZERO
	# Во время взмаха смотрит на цель
	if not is_attacking:
		if direction != Vector2.ZERO:
			facing = _to_facing(direction)
		_play("walk" if direction != Vector2.ZERO else "idle")

static func _to_facing(direction: Vector2) -> Vector2i:
	if absf(direction.x) > absf(direction.y):
		return Vector2i.RIGHT if direction.x > 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if direction.y > 0.0 else Vector2i.UP

func _input(event: InputEvent) -> void:
	# Курсор над интерфейсом или за окном — в мир не кликаем
	if not GameManager.is_mouse_over_world() or GameManager.is_typing():
		return
	if event.is_action_pressed("interact"):
		interact()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and can_attack():
		attack()

func interact():
	var mouse_pos: Vector2 = get_global_mouse_position()
	EventBus.cell_interaction.emit(mouse_pos)

# ЛКМ в режиме стройки ставит постройку, а на карте мир не трогаем
func can_attack() -> bool:
	return not GameManager.buildings.demolishing and GameManager.buildings.build_item == "" and not GameManager.camera.is_map_view

func attack() -> void:
	if not is_attacking:
		_swing()

func _swing() -> void:
	is_attacking = true
	var target: Vector2 = get_global_mouse_position()
	facing = _to_facing(target - global_position)
	var world: Node = GameManager.world
	var target_cell: Vector2i = world.get_object_cell_at_mouse(target)
	var tool: String = "axe" if target_cell == Vector2i(-1, -1) or world.get_object_at(target_cell) == "Tree" else "pickaxe"
	body.play("%s_%d" % [tool, FACINGS.find(facing)])
	body.set_frame_and_progress(0, 0.0)

func _on_body_frame_changed() -> void:
	if is_attacking and body.frame == HIT_FRAME:
		GameManager.world.hit_object(get_global_mouse_position())

# ЛКМ всё ещё зажата — следующий удар
func _on_swing_finished() -> void:
	if not is_attacking:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and GameManager.is_mouse_over_world() and can_attack():
		_swing()
	else:
		is_attacking = false
