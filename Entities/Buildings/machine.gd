class_name Machine
extends Building

const LED_OFF: Color = Color("3a3a48")
const LED_WORKING: Color = Color("5ee05e")
const LED_LOW_POWER: Color = Color("f2c224")
const LED_NO_POWER: Color = Color("ff4a4a")
const BADGE_BACKGROUND: Color = Color(0.075, 0.075, 0.15, 0.85)
# Задание не от вычислительного ядра (обычное: вручную или Auto)
const NO_OWNER: Vector2i = Vector2i.MIN
# Стороны (Servo): обход по часовой стрелке, режимы и метки на краях клетки
const SIDE_DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SIDE_OFF: int = 0
const SIDE_INPUT: int = 1
const SIDE_OUTPUT: int = 2
const SIDE_INPUT_COLOR: Color = Color("4aa8ff")
const SIDE_OUTPUT_COLOR: Color = Color("ff9a3c")
const INPUT_ROUND_ROBIN: int = 0
const INPUT_SMALLEST_FIRST: int = 1
const TRANSFER_INTERVAL: float = 0.5
const TRANSFER_AMOUNT: int = 8
# Сколько крафтов сырья для авторецепта машина держит во входном буфере
const INPUT_CRAFTS: int = 4

# Имя станции в Database.craftings: какие рецепты умеет машина ("" — меню нет)
@export var station: String = ""
# Потребление в Вт. 0 — работает без энергии
@export var power_use: float = 0.0
@export var speed: float = 1.0
# Индикатор работы (2x2 пикселя) относительно центра. Vector2.ZERO — без индикатора
@export var led_position: Vector2 = Vector2.ZERO

@onready var sprite: Sprite2D = get_node("Sprite2D")

# Задания по порядку: [{Recipe = "Copper Ingot", Count = 3, Owner = NO_OWNER}]. Ингредиенты уже заплачены.
# Owner — клетка вычислительного ядра: результат такого задания уходит ему, а не в выход машины
var queue: Array[Dictionary] = []
var progress: float = 0.0
var output: Dictionary[String, int] = {}
# Рецепт, который машина сама берёт из сети данных ("" — выключено)
var auto_recipe: String = ""
var is_working: bool = false
var animation_time: float = 0.0
# Установленные улучшения: {"Motor": 2}. Что они дают — Database.upgrades
var upgrades: Dictionary[String, int] = {}
# Настройка сторон: направление -> SIDE_INPUT / SIDE_OUTPUT. Работает, пока стоит Servo
var sides: Dictionary[Vector2i, int] = {}
var input_mode: int = INPUT_ROUND_ROBIN
# Сырьё для авторецепта: его кладут соседи или забирает Servo
var input: Dictionary[String, int] = {}
var transfer_timer: float = 0.0
var next_output_side: int = 0
var next_input_side: int = 0

func _physics_process(delta: float) -> void:
	_exchange_with_network()
	_transfer_sides(delta)
	_enqueue_from_input()
	is_working = false
	if queue.is_empty():
		return
	var rate: float = get_power_ratio() * get_speed()
	if rate <= 0.0:
		return
	is_working = true
	var recipe: String = queue[0]["Recipe"]
	progress += delta * rate
	if progress >= Database.craftings[recipe].get("Time", 1.0):
		progress = 0.0
		_finish_job(recipe)

func _process(delta: float) -> void:
	# Кадр 0 — простой, кадры 1 и 2 — работа
	if is_working:
		animation_time += delta
		sprite.frame = 1 + int(animation_time * 6.0) % 2
	else:
		sprite.frame = 0
	queue_redraw()

func _draw() -> void:
	# Готовая продукция — значок в левом верхнем углу клетки, чтобы не налезать на соседей
	if not output.is_empty():
		draw_rect(Rect2(-16, -17, 14, 14), BADGE_BACKGROUND)
		draw_texture_rect(Database.get_item_icon(output.keys()[0]), Rect2(-17, -18, 16, 16), false)
	if led_position != Vector2.ZERO:
		draw_rect(Rect2(led_position, Vector2(2, 2)), get_led_color())
	if has_sides():
		for direction in sides:
			draw_rect(_get_side_mark(direction), SIDE_INPUT_COLOR if sides[direction] == SIDE_INPUT else SIDE_OUTPUT_COLOR)

# Метка стороны у края клетки
func _get_side_mark(direction: Vector2i) -> Rect2:
	match direction:
		Vector2i.UP:
			return Rect2(-3, -16, 6, 2)
		Vector2i.DOWN:
			return Rect2(-3, 14, 6, 2)
		Vector2i.LEFT:
			return Rect2(-16, -3, 2, 6)
		_:
			return Rect2(14, -3, 2, 6)

func _finish_job(recipe: String) -> void:
	var result: String = Database.get_recipe_result(recipe)
	var job_owner: Building = _get_job_owner(queue[0])
	if result != "":
		var amount: int = Database.get_recipe_amount(recipe)
		if job_owner:
			job_owner.receive_result(recipe, result, amount)
		else:
			output[result] = output.get(result, 0) + amount
		GameManager.discover(result)
	queue[0]["Count"] -= 1
	if queue[0]["Count"] <= 0:
		queue.pop_front()

# В сети данных готовое уходит в хранилища, а для авторецепта сырьё берётся из них
func _exchange_with_network() -> void:
	if not is_data_online():
		return
	# Выход в сторону важнее сети: тогда продукция идёт соседям
	if not has_side(SIDE_OUTPUT):
		for item in output.keys():
			_remove_output(item, data_network.put(item, output[item]))
	if auto_recipe != "" and _get_jobs_left() < 2:
		var ingredients: Dictionary = Database.craftings[auto_recipe]["Ingredients"]
		if data_network.has_items(ingredients):
			for item in ingredients:
				data_network.take(item, ingredients[item])
			enqueue(auto_recipe, 1)

# ---------- улучшения и стороны ----------

func get_upgrade_level(upgrade: String) -> int:
	return upgrades.get(upgrade, 0)

func can_install(upgrade: String) -> bool:
	return Database.upgrades[upgrade]["Machines"].has(item_name) and get_upgrade_level(upgrade) < Database.upgrades[upgrade]["Max"]

func install_upgrade(upgrade: String) -> void:
	upgrades[upgrade] = get_upgrade_level(upgrade) + 1

func remove_upgrade(upgrade: String) -> void:
	upgrades[upgrade] = get_upgrade_level(upgrade) - 1
	if upgrades[upgrade] <= 0:
		upgrades.erase(upgrade)

func _get_upgrade_bonus(key: String) -> float:
	var bonus: float = 0.0
	for upgrade in upgrades:
		bonus += Database.upgrades[upgrade].get(key, 0.0) * upgrades[upgrade]
	return bonus

func get_speed() -> float:
	return speed * (1.0 + _get_upgrade_bonus("Speed"))

func get_power_use() -> float:
	return power_use * (1.0 + _get_upgrade_bonus("Power"))

func has_sides() -> bool:
	return upgrades.has("Servo")

func has_side(mode: int) -> bool:
	return has_sides() and sides.values().has(mode)

# Выключено -> вход -> выход -> выключено
func cycle_side(direction: Vector2i) -> void:
	sides[direction] = (sides.get(direction, SIDE_OFF) + 1) % 3
	if sides[direction] == SIDE_OFF:
		sides.erase(direction)

func _get_side_buildings(mode: int) -> Array[Building]:
	var result: Array[Building] = []
	for direction in SIDE_DIRECTIONS:
		if sides.get(direction, SIDE_OFF) == mode:
			var neighbour: Building = GameManager.buildings.get_building(cell + direction)
			if neighbour:
				result.append(neighbour)
	return result

func _transfer_sides(delta: float) -> void:
	if not has_sides():
		return
	transfer_timer += delta
	if transfer_timer < TRANSFER_INTERVAL:
		return
	transfer_timer = 0.0
	_push_output()
	_pull_input()

# Готовое — в стороны «выход» по очереди: каждый раз следующей стороне
func _push_output() -> void:
	var targets: Array[Building] = _get_side_buildings(SIDE_OUTPUT)
	if targets.is_empty():
		return
	for item in output.keys():
		for attempt in targets.size():
			next_output_side = (next_output_side + 1) % targets.size()
			var moved: int = targets[next_output_side].insert_item(item, mini(output[item], TRANSFER_AMOUNT))
			if moved > 0:
				_remove_output(item, moved)
				break

# Сырьё для авторецепта — со сторон «вход»: по очереди или сначала оттуда, где его меньше
func _pull_input() -> void:
	var sources: Array[Building] = _get_side_buildings(SIDE_INPUT)
	if sources.is_empty() or auto_recipe == "":
		return
	var ingredients: Dictionary = Database.craftings[auto_recipe]["Ingredients"]
	for item in ingredients:
		var wanted: int = mini(ingredients[item] * INPUT_CRAFTS - input.get(item, 0), TRANSFER_AMOUNT)
		var source: Building = _pick_source(sources, item) if wanted > 0 else null
		if source:
			input[item] = input.get(item, 0) + source.extract_item(item, wanted)

func _pick_source(sources: Array[Building], item: String) -> Building:
	if input_mode == INPUT_SMALLEST_FIRST:
		var smallest: Building = null
		for source in sources:
			var amount: int = source.get_extractable(item)
			if amount > 0 and (smallest == null or amount < smallest.get_extractable(item)):
				smallest = source
		return smallest
	for attempt in sources.size():
		next_input_side = (next_input_side + 1) % sources.size()
		if sources[next_input_side].get_extractable(item) > 0:
			return sources[next_input_side]
	return null

# Сырьё из буфера превращается в задания авторецепта, как сырьё из сети
func _enqueue_from_input() -> void:
	if auto_recipe == "" or input.is_empty() or _get_jobs_left() >= 2:
		return
	var ingredients: Dictionary = Database.craftings[auto_recipe]["Ingredients"]
	for item in ingredients:
		if input.get(item, 0) < ingredients[item]:
			return
	for item in ingredients:
		input[item] -= ingredients[item]
		if input[item] <= 0:
			input.erase(item)
	enqueue(auto_recipe, 1)

# Соседи с Servo забирают готовое из выхода
func get_extractable(item: String) -> int:
	return output.get(item, 0)

func extract_item(item: String, amount: int) -> int:
	var taken: int = mini(amount, output.get(item, 0))
	_remove_output(item, taken)
	return taken

# и кладут во входной буфер то, что нужно авторецепту
func insert_item(item: String, amount: int) -> int:
	if auto_recipe == "":
		return 0
	var ingredients: Dictionary = Database.craftings[auto_recipe]["Ingredients"]
	if not ingredients.has(item):
		return 0
	var accepted: int = clampi(ingredients[item] * INPUT_CRAFTS - input.get(item, 0), 0, amount)
	if accepted > 0:
		input[item] = input.get(item, 0) + accepted
	return accepted

func _remove_output(item: String, amount: int) -> void:
	if amount <= 0:
		return
	output[item] -= amount
	if output[item] <= 0:
		output.erase(item)

func enqueue(recipe: String, count: int, job_owner: Vector2i = NO_OWNER) -> void:
	if not queue.is_empty() and queue[-1]["Recipe"] == recipe and queue[-1].get("Owner", NO_OWNER) == job_owner:
		queue[-1]["Count"] += count
	else:
		queue.append({Recipe = recipe, Count = count, Owner = job_owner})

# Ядро, которое ждёт результат этого задания. Ядро убрали или заказ отменили — null
func _get_job_owner(job: Dictionary) -> Building:
	var owner_cell: Vector2i = job.get("Owner", NO_OWNER)
	if owner_cell == NO_OWNER:
		return null
	var job_owner: Building = GameManager.buildings.get_building(owner_cell)
	if job_owner and job_owner.has_method("is_waiting_for") and job_owner.is_waiting_for(job["Recipe"]):
		return job_owner
	return null

# Машину разбирают: ядра забирают сырьё своих заданий и раздадут их заново
func release_owned_jobs() -> void:
	for job in queue:
		var job_owner: Building = _get_job_owner(job)
		if job_owner:
			job_owner.on_jobs_lost(job["Recipe"], job["Count"])

func has_job() -> bool:
	return not queue.is_empty()

func get_power_ratio() -> float:
	if power_use <= 0.0:
		return 1.0
	if network == null:
		return 0.0
	return network.satisfaction

func get_power_demand() -> float:
	return get_power_use() if has_job() else 0.0

func get_progress_ratio() -> float:
	if queue.is_empty():
		return 0.0
	return progress / Database.craftings[queue[0]["Recipe"]].get("Time", 1.0)

func get_led_color() -> Color:
	if not has_job():
		return LED_OFF
	var ratio: float = get_power_ratio()
	if ratio <= 0.0:
		return LED_NO_POWER if Time.get_ticks_msec() % 800 < 400 else LED_OFF
	return LED_WORKING if ratio >= 1.0 else LED_LOW_POWER

# Забрать готовое в инвентарь, сколько влезет. Сырьё, не нужное авторецепту, — тоже
func collect_output() -> void:
	var ingredients: Dictionary = Database.craftings[auto_recipe]["Ingredients"] if auto_recipe != "" else {}
	for item in input.keys():
		if not ingredients.has(item):
			output[item] = output.get(item, 0) + input[item]
			input.erase(item)
	var inventory: Node = GameManager.player.inventory
	for item in output.keys():
		var amount: int = mini(output[item], inventory.get_free_space(item))
		if amount <= 0:
			GameManager.show_text("Inventory full", global_position, GameManager.TEXT_BAD)
			continue
		EventBus.add_item_to_inventory.emit(item, amount)
		GameManager.show_text("+%d %s" % [amount, item], global_position)
		output[item] -= amount
		if output[item] <= 0:
			output.erase(item)

func interact() -> void:
	collect_output()
	if _has_menu():
		EventBus.station_opened.emit(self)

func can_interact() -> bool:
	return _has_menu() or not output.is_empty() or not input.is_empty()

func shows_energy() -> bool:
	return power_use <= 0.0

# У бура рецептов нет, но меню нужно ради улучшений
func _has_menu() -> bool:
	return station != "" or not Database.get_upgrades_for(item_name).is_empty()

# Сырьё заданий от ядра сюда не входит: при разборке оно вернётся ядру.
# Буфер и улучшения возвращаются игроку
func get_contents() -> Dictionary:
	var contents: Dictionary = output.duplicate()
	for item in input:
		contents[item] = contents.get(item, 0) + input[item]
	for upgrade in upgrades:
		contents[upgrade] = contents.get(upgrade, 0) + upgrades[upgrade]
	for job in queue:
		if _get_job_owner(job):
			continue
		var ingredients: Dictionary = Database.craftings[job["Recipe"]]["Ingredients"]
		for item in ingredients:
			contents[item] = contents.get(item, 0) + ingredients[item] * job["Count"]
	return contents

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if queue.is_empty():
		lines.append("Idle")
	else:
		var autocraft_mark: String = "  [order]" if _get_job_owner(queue[0]) else ""
		lines.append("%s  (%d left)%s" % [Database.get_recipe_name(queue[0]["Recipe"]), _get_jobs_left(), autocraft_mark])
	if power_use > 0.0:
		lines.append(_get_power_text())
	if get_speed() != speed:
		lines.append("Speed %d%%" % roundi(get_speed() / speed * 100.0))
	if auto_recipe != "":
		lines.append("Auto: %s%s" % [Database.get_recipe_name(auto_recipe), _get_auto_source_note()])
	if not input.is_empty():
		lines.append("Input: %s" % _get_items_text(input))
	for item in output:
		lines.append("Ready: %d %s" % [output[item], item])
	return "\n".join(lines)

func get_info() -> String:
	return item_name + "\n" + get_status_text()

# Сырьё для авторецепта приходит из сети, со сторон или от соседей — иначе подсказка
func _get_auto_source_note() -> String:
	if is_data_online() or has_side(SIDE_INPUT) or not input.is_empty() or _is_fed_by_neighbour():
		return ""
	return "  (no network or input side)"

# Сосед с Servo отдаёт сюда свой выход
func _is_fed_by_neighbour() -> bool:
	for direction in SIDE_DIRECTIONS:
		var neighbour: Machine = GameManager.buildings.get_building(cell + direction) as Machine
		if neighbour and neighbour.has_sides() and neighbour.sides.get(-direction, SIDE_OFF) == SIDE_OUTPUT:
			return true
	return false

func _get_items_text(items: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item in items:
		parts.append("%d %s" % [items[item], item])
	return ", ".join(parts)

func _get_jobs_left() -> int:
	var jobs_left: int = 0
	for job in queue:
		jobs_left += job["Count"]
	return jobs_left

func _get_power_text() -> String:
	if get_power_ratio() <= 0.0:
		return "No power"
	return "Power %d%%  (%d W)" % [roundi(get_power_ratio() * 100.0), roundi(get_power_use())]

func get_save_data() -> Dictionary:
	return {Queue = queue, Progress = progress, Output = output, Auto = auto_recipe, Upgrades = upgrades, Sides = sides, Input_Mode = input_mode, Input = input}

func load_save_data(data: Dictionary) -> void:
	queue.assign(data.get("Queue", []))
	progress = data.get("Progress", 0.0)
	output.assign(data.get("Output", {}))
	auto_recipe = data.get("Auto", "")
	upgrades.assign(data.get("Upgrades", {}))
	sides.assign(data.get("Sides", {}))
	input_mode = data.get("Input_Mode", INPUT_ROUND_ROBIN)
	input.assign(data.get("Input", {}))
