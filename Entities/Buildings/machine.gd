class_name Machine
extends Building

const LED_OFF: Color = Color("3a3a48")
const LED_WORKING: Color = Color("5ee05e")
const LED_LOW_POWER: Color = Color("f2c224")
const LED_NO_POWER: Color = Color("ff4a4a")
# Как часто бур кладёт руду на ленту под жёлобом: чаще шага лент, чтобы не пропускать свободное место
const TRANSFER_INTERVAL: float = 0.05
# Сколько крафтов сырья для Loop руки держат во входе (так они несут только нужное)
const INPUT_CRAFTS: int = 2
# Готового набралось столько — Loop не начинает новых крафтов, пока его не заберут
const OUTPUT_LIMIT: int = 50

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

# Заказы Craft N по порядку: [{Recipe = "Copper Ingot", Count = 3}]. Промежуточного буфера нет: сырьё
# лежит во входе, пока крафт не закончится, — тогда оно уходит из входа, а результат появляется в выходе
var queue: Array[Dictionary] = []
var progress: float = 0.0
# Рецепт, к которому относится прогресс: сменился текущий рецепт — прогресс с нуля
var progress_recipe: String = ""
var output: Dictionary[String, int] = {}
# Выбранный рецепт: машина держит его и делает из сырья во входе ("" — не выбран, машина стоит)
var auto_recipe: String = ""
# Выбирать рецепт по принесённому сырью самой (как печь в Factorio) — пока игрок машину не настраивал:
# после Stop, Craft или Loop она ничего сама не включает
var auto_pick: bool = true
# Пауза: машина не работает, руки сырья не носят. Из окна её больше не ставят, флаг остался для генератора и котла
var paused: bool = false
var is_working: bool = false
var animation_time: float = 0.0
# Установленные улучшения: {"Motor": 2}. Что они дают — Database.upgrades
var upgrades: Dictionary[String, int] = {}
# Вход: сырьё, которое принесли руки или положил игрок. Тратится в конце каждого крафта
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

# Машина ничего не знает о сети данных: у неё вход, выход и рецепт. Сырьё приносят руки (например,
# из принтера), готовое уносят руки (например, в сканер)
func _physics_process(delta: float) -> void:
	_transfer_ports(delta)
	is_working = false
	if paused or not has_job():
		return
	var rate: float = get_power_ratio() * get_speed()
	if rate <= 0.0:
		return
	is_working = true
	_advance(get_current_recipe(), delta * rate)

# Прогресс текущего крафта; дошёл до конца — крафт готов. Сменился рецепт — прогресс с нуля
func _advance(recipe: String, amount: float) -> void:
	if recipe != progress_recipe:
		progress_recipe = recipe
		progress = 0.0
	progress += amount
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

# Что машина делает и сколько готового — значок над ней (get_badge, рисует UI/MachineBadges)
func _draw() -> void:
	if led_position != Vector2.ZERO:
		draw_rect(Rect2(led_position, Vector2(2, 2)), get_led_color())

# Крафт готов: сырьё уходит из входа, результат — в выход, заказ Craft N уменьшается
func _finish_job(recipe: String) -> void:
	GameManager.buildings.history.record_recipe(recipe, self)
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	for item in ingredients:
		_remove_input(item, ingredients[item])
	var result: String = Database.get_recipe_result(recipe)
	if result != "":
		output[result] = output.get(result, 0) + Database.get_recipe_amount(recipe)
		GameManager.discover(result)
		EventBus.recipe_completed.emit(recipe, Database.get_recipe_amount(recipe))
		if item_name in ["Assembler", "Advanced Assembler", "Alloy Smelter"]:
			EventBus.item_crafted.emit(result, Database.get_recipe_amount(recipe))
	if not queue.is_empty() and queue[0]["Recipe"] == recipe:
		queue[0]["Count"] -= 1
		if queue[0]["Count"] <= 0:
			queue.pop_front()

# Что машина делает или будет делать: первый заказ Craft N, иначе рецепт Loop (пока выход не полон)
func get_current_recipe() -> String:
	if not queue.is_empty():
		return queue[0]["Recipe"]
	if auto_recipe != "" and not is_output_full():
		return auto_recipe
	return ""

# Хватает ли во входе сырья на один крафт
func has_ingredients(recipe: String) -> bool:
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	for item in ingredients:
		if input.get(item, 0) < ingredients[item]:
			return false
	return true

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
# оно видно на спрайте (жёлоб бура). Ручную станцию (верстак) загружает только игрок
func has_input_port() -> bool:
	return station != "" and not is_manual()

# Ручная станция (Manual в Database): рецепты загружает игрок в очередь, руки её не кормят
func is_manual() -> bool:
	return Database.items.get(item_name, {}).get("Manual", false)

# Готового авторецепта набралось до потолка — новые задания не начинаются
func is_output_full() -> bool:
	if auto_recipe == "":
		return false
	var result: String = Database.get_recipe_result(auto_recipe)
	return result != "" and output.get(result, 0) + Database.get_recipe_amount(auto_recipe) > OUTPUT_LIMIT

# ---------- окно машины: выбор рецепта ----------

# Рецепт выбирает игрок в окне машины (UI/StationWindow), и он остаётся: машина делает его из сырья во входе,
# сколько хватает. Когда рецепт можно сменить, решает окно (сырьё и готовое другого рецепта мешают)
func select_recipe(recipe: String) -> void:
	auto_recipe = recipe
	auto_pick = false
	paused = false

# Снять выбор рецепта: машина стоит, начатый крафт с нуля, заказы старых сохранений снимаются. Вход
# и выход не трогаются: сырьё и так лежит во входе, пока крафт не закончится
func stop() -> void:
	auto_recipe = ""
	auto_pick = false
	paused = false
	progress = 0.0
	queue.clear()

# Сырьё во вход (игрок из кармана). Возвращает, сколько легло. Новая машина сама выбирает рецепт по
# сырью, пока игрок её не настраивал
func put_input(item: String, amount: int) -> int:
	if amount <= 0 or not accepts_input(item):
		return 0
	if auto_recipe == "":
		auto_recipe = _find_recipe_for(item)
	input[item] = input.get(item, 0) + amount
	return amount

# Забрать сырьё из входа: сколько вышло
func take_input(item: String, amount: int) -> int:
	var taken: int = mini(amount, input.get(item, 0))
	_remove_input(item, taken)
	return taken

# Вход принимает только сырьё выбранного рецепта, как в Captain of Industry. Рецепт не выбран — только
# новая машина (auto_pick), и только сырьё одного рецепта: его она и выберет
func accepts_input(item: String) -> bool:
	if auto_recipe != "" and Database.craftings.has(auto_recipe):
		return Database.craftings[auto_recipe]["Ingredients"].has(item)
	return auto_pick and _find_recipe_for(item) != ""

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
			if belt.receive_from(item, side, Vector2(side) * 8.0, self is Drill):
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
		if not Database.is_recipe_open(recipe):
			continue
		if found != "":
			return ""
		found = recipe
	return found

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
	# Рецепт по сырью машина выбирает сама, только пока игрок её не настраивал (auto_pick), и только
	# пустая: готовое прошлого рецепта сначала забирают
	if auto_pick and (auto_recipe == "" or (queue.is_empty() and input.is_empty() and output.is_empty())):
		return _find_recipe_for(item)
	return ""

func get_insert_space(item: String) -> int:
	var recipe: String = _get_recipe_for_input(item)
	if recipe == "" or paused:
		return 0
	return maxi(Database.craftings[recipe]["Ingredients"][item] * INPUT_CRAFTS - input.get(item, 0), 0)

func get_takeable_items() -> Array[String]:
	var result: Array[String] = []
	result.assign(output.keys())
	return result

func get_stock(item: String) -> int:
	return input.get(item, 0)

func _remove_input(item: String, amount: int) -> void:
	if amount <= 0:
		return
	input[item] -= amount
	if input[item] <= 0:
		input.erase(item)

func _remove_output(item: String, amount: int) -> void:
	if amount <= 0:
		return
	output[item] -= amount
	if output[item] <= 0:
		output.erase(item)

func enqueue(recipe: String, count: int) -> void:
	if not queue.is_empty() and queue[-1]["Recipe"] == recipe:
		queue[-1]["Count"] += count
	else:
		queue.append({Recipe = recipe, Count = count})

# Есть что делать прямо сейчас: текущий рецепт и сырьё на один крафт во входе
func has_job() -> bool:
	var recipe: String = get_current_recipe()
	return recipe != "" and has_ingredients(recipe)

func get_power_ratio() -> float:
	if power_use <= 0.0:
		return 1.0
	if network == null:
		return 0.0
	return network.satisfaction

func get_power_demand() -> float:
	return get_power_use() if has_job() and not paused else 0.0

func get_progress_ratio() -> float:
	var recipe: String = get_current_recipe()
	if recipe == "" or recipe != progress_recipe:
		return 0.0
	return progress / Database.craftings[recipe].get("Time", 1.0)

func get_led_color() -> Color:
	if not has_job() or paused:
		return LED_OFF
	var ratio: float = get_power_ratio()
	if ratio <= 0.0:
		return LED_NO_POWER if Time.get_ticks_msec() % 800 < 400 else LED_OFF
	return LED_WORKING if ratio >= 1.0 else LED_LOW_POWER

# Значок в мире: что делает машина (результат текущего задания или выбранного рецепта), прогресс и состояние
func get_badge() -> Dictionary:
	var recipe: String = queue[0]["Recipe"] if not queue.is_empty() else auto_recipe
	if recipe == "" and output.is_empty():
		return {}
	var item: String = output.keys()[0] if recipe == "" else Database.get_recipe_result(recipe)
	if item == "":
		item = Database.craftings[recipe]["Ingredients"].keys()[0]
	var count: int = 0
	for ready_item in output:
		count += output[ready_item]
	return {Item = item, Progress = get_progress_ratio(), State = _get_badge_state(recipe != ""), Count = count}

# На паузе машина стоит по воле игрока — не тревога
func get_alert() -> String:
	if paused:
		return ""
	if is_output_full():
		return "Output full"
	if has_job() and power_use > 0.0 and get_power_ratio() <= 0.0:
		return "No power"
	return ""

func _get_badge_state(has_recipe: bool) -> String:
	if paused:
		return "paused"
	if is_output_full():
		return "full"
	if has_job():
		var ratio: float = get_power_ratio()
		if ratio <= 0.0:
			return "no_power"
		return "working" if ratio >= 1.0 else "low_power"
	return "waiting" if has_recipe else "idle"

# Что заберёт Take: готовое (сырьё входа забирают из его ячеек — take_input)
func get_collectable() -> Dictionary:
	return output.duplicate()

# Забрать готовое в инвентарь, сколько влезет: всё или один предмет
func collect_output(only_item: String = "") -> void:
	var inventory: Node = GameManager.player.inventory
	for item in output.keys():
		if only_item != "" and item != only_item:
			continue
		var amount: int = mini(output[item], inventory.get_free_space(item))
		if amount <= 0:
			GameManager.show_text("Inventory full", global_position, GameManager.TEXT_BAD)
			continue
		EventBus.add_item_to_inventory.emit(item, amount)
		GameManager.show_text("+%d %s" % [amount, item], global_position)
		output[item] -= amount
		if output[item] <= 0:
			output.erase(item)

# F только открывает окно, готовое забирает кнопка Collect в нём. Машина без окна отдаёт готовое по F
func interact() -> void:
	if _has_menu():
		EventBus.station_opened.emit(self)
	else:
		collect_output()

func can_interact() -> bool:
	return _has_menu() or not output.is_empty() or not input.is_empty()

func shows_energy() -> bool:
	return power_use <= 0.0

# У бура рецептов нет, но меню нужно ради улучшений
func _has_menu() -> bool:
	return station != "" or not Database.get_upgrades_for(item_name).is_empty()

# Готовое, вход и улучшения возвращаются игроку
func get_contents() -> Dictionary:
	var contents: Dictionary = output.duplicate()
	for item in input:
		contents[item] = contents.get(item, 0) + input[item]
	for upgrade in upgrades:
		contents[upgrade] = contents.get(upgrade, 0) + upgrades[upgrade]
	return contents

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if paused:
		lines.append("Paused")
	elif queue.is_empty():
		lines.append("Idle")
	else:
		lines.append("%s  (%d left)" % [Database.get_recipe_name(queue[0]["Recipe"]), _get_jobs_left()])
	if power_use > 0.0:
		lines.append(_get_power_text())
	if get_speed() != speed:
		lines.append("Speed %d%%" % roundi(get_speed() / speed * 100.0))
	if auto_recipe != "":
		lines.append("Recipe: %s%s" % [Database.get_recipe_name(auto_recipe), _get_auto_source_note()])
	if not input.is_empty():
		lines.append("Input: %s" % _get_items_text(input))
	for item in output:
		lines.append("Ready: %d %s" % [output[item], item])
	return "\n".join(lines)

func get_info() -> String:
	return item_name + "\n" + get_status_text()

# Сырьё для авторецепта приносят руки — иначе подсказка
func _get_auto_source_note() -> String:
	if not input.is_empty() or _has_input_arm():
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
	return {Orders = queue, Progress = progress, Progress_Recipe = progress_recipe, Output = output, Auto = auto_recipe, Upgrades = upgrades, Input = input, Auto_Pick = auto_pick, Paused = paused}

func _owns_recipe(recipe: String) -> bool:
	return Database.craftings.has(recipe) and Database.craftings[recipe]["Station"] == station

func load_save_data(data: Dictionary) -> void:
	# Рецепты и улучшения, которых больше нет в игре (медный провод, Servo), пропускаются
	var known: Callable = func(job: Dictionary) -> bool: return Database.craftings.has(job["Recipe"])
	input.assign(Database.known_items(data.get("Input", {})))
	if data.has("Orders"):
		queue.assign(data["Orders"].filter(known))
	else:
		# Старое сохранение: задания были оплачены заранее — их сырьё возвращается во вход, заказы остаются
		queue.assign(data.get("Queue", []).filter(known))
		for job in queue:
			var ingredients: Dictionary = Database.craftings[job["Recipe"]]["Ingredients"]
			for item in Database.known_items(ingredients):
				input[item] = input.get(item, 0) + ingredients[item] * job["Count"]
	progress = data.get("Progress", 0.0)
	progress_recipe = data.get("Progress_Recipe", queue[0]["Recipe"] if not queue.is_empty() else "")
	output.assign(Database.known_items(data.get("Output", {})))
	auto_recipe = data.get("Auto", "")
	# Сталь переехала из электропечи в плавильню. Снимаем заказ после возврата
	# предоплаты старых Queue. Вход и выход остаются доступны для выгрузки.
	queue = queue.filter(func(job: Dictionary) -> bool: return _owns_recipe(job["Recipe"]))
	if progress_recipe != "" and not _owns_recipe(progress_recipe):
		progress_recipe = ""
		progress = 0.0
	if not _owns_recipe(auto_recipe):
		auto_recipe = ""
	auto_pick = data.get("Auto_Pick", true)
	# Паузы в окне машины больше нет (2026-11-20): машина на паузе из старого сохранения снова работает
	paused = false
	for upgrade in data.get("Upgrades", {}):
		if Database.upgrades.has(upgrade):
			upgrades[upgrade] = data["Upgrades"][upgrade]
