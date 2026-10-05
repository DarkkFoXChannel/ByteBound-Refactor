class_name Machine
extends Building

const LED_OFF: Color = Color("3a3a48")
const LED_WORKING: Color = Color("5ee05e")
const LED_LOW_POWER: Color = Color("f2c224")
const LED_NO_POWER: Color = Color("ff4a4a")
const BADGE_BACKGROUND: Color = Color(0.075, 0.075, 0.15, 0.85)
# Задание не от вычислительного ядра (обычное: вручную или Auto)
const NO_OWNER: Vector2i = Vector2i.MIN
# Как часто бур кладёт руду на ленту под жёлобом: чаще шага лент, чтобы не пропускать свободное место
const TRANSFER_INTERVAL: float = 0.05
# Сколько крафтов сырья для авторецепта машина держит во входном буфере
const INPUT_CRAFTS: int = 2

# Имя станции в Database.craftings: какие рецепты умеет машина ("" — меню нет)
@export var station: String = ""
# Потребление в Вт. 0 — работает без энергии
@export var power_use: float = 0.0
@export var speed: float = 1.0
# Индикатор работы (2x2 пикселя) относительно центра. Vector2.ZERO — без индикатора
@export var led_position: Vector2 = Vector2.ZERO
# Спрайты пака Tiny Factory: в простое — картинка из сцены, при работе — этот лист кадров.
# Без листа — кадры 1 и 2 основной картинки. Спрайт стоит низом на нижнем крае постройки
@export var work_sheet: Texture2D = null
@export var work_frames: int = 1
@export var work_fps: float = 8.0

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
# Сырьё для авторецепта, которое привезли ленты
var input: Dictionary[String, int] = {}
var transfer_timer: float = 0.0
var idle_texture: Texture2D = null

func _ready() -> void:
	if mirrored:
		_flip()

func set_mirrored(value: bool) -> void:
	if value != mirrored:
		mirrored = value
		_flip()

# Отражение: спрайт, его сдвиг и индикатор работы — зеркально
func _flip() -> void:
	sprite.flip_h = mirrored
	sprite.offset.x = -sprite.offset.x
	if led_position != Vector2.ZERO:
		led_position.x = -led_position.x - 2.0
	queue_redraw()

func _physics_process(delta: float) -> void:
	_exchange_with_network()
	_transfer_ports(delta)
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
	if work_sheet:
		_show_sheet_frame(delta)
	# Кадр 0 — простой, кадры 1 и 2 — работа
	elif is_working:
		animation_time += delta
		sprite.frame = 1 + int(animation_time * 6.0) % 2
	else:
		sprite.frame = 0
	queue_redraw()

func _show_sheet_frame(delta: float) -> void:
	if idle_texture == null:
		idle_texture = sprite.texture
	var texture: Texture2D = work_sheet if is_working else idle_texture
	if sprite.texture != texture:
		sprite.texture = texture
		# Кадр листа вырезается регионом с обрезкой по краю: иначе, пока камера сдвигается на доли
		# пикселя, сглаживающий шейдер подмешивает к краю спрайта полоску соседнего кадра
		sprite.region_enabled = is_working
		sprite.region_filter_clip_enabled = true
		sprite.offset.y = size.y * 8.0 - texture.get_height() / 2.0
	if is_working:
		animation_time += delta
		var width: float = float(work_sheet.get_width()) / work_frames
		sprite.region_rect = Rect2(width * (int(animation_time * work_fps) % work_frames), 0, width, work_sheet.get_height())

func _draw() -> void:
	# Готовая продукция — значок в левом верхнем углу постройки, чтобы не налезать на соседей
	if not output.is_empty():
		var corner: Vector2 = -Vector2(size) * 8.0
		draw_rect(Rect2(corner + Vector2(0, -1), Vector2(14, 14)), BADGE_BACKGROUND)
		draw_texture_rect(Database.get_item_icon(output.keys()[0]), Rect2(corner + Vector2(-1, -2), Vector2(16, 16)), false)
	if led_position != Vector2.ZERO:
		draw_rect(Rect2(led_position, Vector2(2, 2)), get_led_color())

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
	# Ленты важнее сети: если у машины есть лента на выходе (бур), продукция идёт на неё
	if get_output_belt() == null:
		for item in output.keys():
			_remove_output(item, data_network.put(item, output[item]))
	if auto_recipe != "" and _get_jobs_left() < 2:
		var ingredients: Dictionary = Database.craftings[auto_recipe]["Ingredients"]
		if data_network.has_items(ingredients):
			for item in ingredients:
				data_network.take(item, ingredients[item])
			enqueue(auto_recipe, 1)

# ---------- улучшения ----------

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

# ---------- вход и выход ----------

# Сырьё в машины с рецептами (печи, дробилка, ассемблер, генератор, котёл) кладут руки — с любой
# стороны. Лентами машины ничего не принимают и не отдают: соединение с лентой — только там, где
# оно видно на спрайте (жёлоб бура)
func has_input_port() -> bool:
	return station != ""

func accepts_items_from(_direction: Vector2i) -> bool:
	return has_input_port()

func takes_from_belts() -> bool:
	return false

# Рука, которая смотрит в машину
func _has_input_arm() -> bool:
	for neighbor in get_neighbors():
		var arm: RobotArm = GameManager.buildings.get_building(neighbor[0]) as RobotArm
		if arm and arm.direction == -neighbor[1]:
			return true
	return false

func _transfer_ports(delta: float) -> void:
	transfer_timer += delta
	if transfer_timer < TRANSFER_INTERVAL:
		return
	transfer_timer = 0.0
	_push_output()

# Готовое — на ленту под выходом (у бура — под жёлобом): выпадает на неё со стороны машины
func _push_output() -> void:
	var belt: Conveyor = get_output_belt()
	if belt == null or output.is_empty():
		return
	for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if GameManager.buildings.get_building(belt.cell + side) == self:
			var item: String = output.keys()[0]
			if belt.receive_from(item, side, Vector2(side) * 8.0):
				_remove_output(item, 1)
			return

# Единственный рецепт станции, в котором есть этот предмет: руда в печи — её слиток, уголь
# в генераторе — сжечь уголь. Уголь в печи подходит ко всем плавкам — его рецепт не выбирает
func _find_recipe_for(item: String) -> String:
	var found: String = ""
	for recipe in Database.craftings:
		var data: Dictionary = Database.craftings[recipe]
		if data["Station"] != station or not data["Ingredients"].has(item):
			continue
		if found != "":
			return ""
		found = recipe
	return found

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

func get_extractable(item: String) -> int:
	return output.get(item, 0)

func extract_item(item: String, amount: int) -> int:
	var taken: int = mini(amount, output.get(item, 0))
	_remove_output(item, taken)
	return taken

# Сырьё на вход — во входной буфер, только то, что нужно рецепту. Рецепта нет (или машина пуста,
# а пришло другое) — машина выбирает его сама, как печь в Factorio: сырое железо — плавит железо
func insert_item(item: String, amount: int) -> int:
	var recipe: String = _get_recipe_for_input(item)
	if recipe == "":
		return 0
	auto_recipe = recipe
	var accepted: int = mini(get_insert_space(item), amount)
	if accepted > 0:
		input[item] = input.get(item, 0) + accepted
	return accepted

func _get_recipe_for_input(item: String) -> String:
	if not has_input_port():
		return ""
	if auto_recipe != "" and Database.craftings[auto_recipe]["Ingredients"].has(item):
		return auto_recipe
	if auto_recipe == "" or (queue.is_empty() and input.is_empty()):
		return _find_recipe_for(item)
	return ""

func get_insert_space(item: String) -> int:
	var recipe: String = _get_recipe_for_input(item)
	if recipe == "":
		return 0
	return maxi(Database.craftings[recipe]["Ingredients"][item] * INPUT_CRAFTS - input.get(item, 0), 0)

func get_takeable_items() -> Array[String]:
	var result: Array[String] = []
	result.assign(output.keys())
	return result

func get_stock(item: String) -> int:
	return input.get(item, 0)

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

# Сырьё для авторецепта приносят руки или даёт сеть — иначе подсказка
func _get_auto_source_note() -> String:
	if is_data_online() or not input.is_empty() or _has_input_arm():
		return ""
	return "  (no arm brings items)"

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
	return {Queue = queue, Progress = progress, Output = output, Auto = auto_recipe, Upgrades = upgrades, Input = input}

func load_save_data(data: Dictionary) -> void:
	# Рецепты и улучшения, которых больше нет в игре (медный провод, Servo), пропускаются
	queue.assign(data.get("Queue", []).filter(func(job: Dictionary) -> bool: return Database.craftings.has(job["Recipe"])))
	progress = data.get("Progress", 0.0)
	output.assign(Database.known_items(data.get("Output", {})))
	auto_recipe = data.get("Auto", "")
	if not Database.craftings.has(auto_recipe):
		auto_recipe = ""
	for upgrade in data.get("Upgrades", {}):
		if Database.upgrades.has(upgrade):
			upgrades[upgrade] = data["Upgrades"][upgrade]
	input.assign(Database.known_items(data.get("Input", {})))
