class_name WorldItem
extends Sprite2D

# Предмет на земле: выпал из сломанного объекта или выброшен игроком (Q или мышью).
# Когда игрок подходит близко, предмет притягивается и попадает в инвентарь, если есть место

const MAGNET_RADIUS: float = 28.0
const PICKUP_RADIUS: float = 4.0
const MAGNET_SPEED: float = 140.0
const ICON_SCALE: Vector2 = Vector2(0.5, 0.5)

var item: String = ""
var amount: int = 0
# Пока идёт отсчёт, предмет не притягивается: успевает долететь и не возвращается сразу к бросившему
var pickup_delay: float = 0.0
# Выброшенное игроком: притянется, только когда он отойдёт и снова подойдёт
var is_waiting_for_player_to_leave: bool = false
var is_magnetized: bool = false
# Выброшенная и снова поднятая стопка не продвигает задания на добычу.
var is_loot: bool = false

func setup(new_item: String, new_amount: int, delay: float) -> void:
	item = new_item
	amount = new_amount
	pickup_delay = delay
	texture = Database.get_item_icon(item)
	scale = ICON_SCALE
	use_parent_material = true
	# Двигается каждый кадр, а не в физике
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

# Вылет к точке с поворотом и «пружинкой», как в первой ByteBound
func throw_to(target: Vector2, duration: float) -> void:
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(self, "position", target, duration).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation", randf_range(-2.0, 2.0), 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", ICON_SCALE * 1.2, 0.15)
	tween.tween_property(self, "scale", ICON_SCALE, 0.15).set_delay(0.15)

func _process(delta: float) -> void:
	if pickup_delay > 0.0:
		pickup_delay -= delta
		return
	var player: CharacterBody2D = GameManager.player
	var distance: float = global_position.distance_to(player.global_position)
	if is_waiting_for_player_to_leave:
		is_waiting_for_player_to_leave = distance <= MAGNET_RADIUS
		return
	if not is_magnetized:
		if distance > MAGNET_RADIUS or player.inventory.get_free_space(item) <= 0:
			return
		is_magnetized = true
	global_position = global_position.move_toward(player.global_position, MAGNET_SPEED * delta)
	if distance <= PICKUP_RADIUS:
		_pick_up()

func _pick_up() -> void:
	var taken: int = mini(amount, GameManager.player.inventory.get_free_space(item))
	if taken > 0:
		EventBus.add_item_to_inventory.emit(item, taken)
		if is_loot:
			EventBus.loot_collected.emit(item, taken)
		GameManager.show_text("+%d %s" % [taken, item], global_position)
	amount -= taken
	is_magnetized = false
	if amount <= 0:
		queue_free()

func get_save_data() -> Dictionary:
	return {Item = item, Amount = amount, Position = position, Loot = is_loot}
