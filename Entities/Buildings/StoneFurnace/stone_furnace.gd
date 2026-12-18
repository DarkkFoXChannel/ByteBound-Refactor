class_name StoneFurnace
extends Machine

const FUEL_STACK: int = 100
# Секунды копятся дробями: последняя доля угля может дать 9.9999 вместо 10.0
const TIME_EPSILON: float = 0.001

# Запас в отдельной ячейке; активное топливо уже потрачено и хранит только оставшееся время горения.
var fuel_item: String = ""
var fuel_count: int = 0
var burning_item: String = ""
var fuel_remaining: float = 0.0
var fuel_duration: float = 0.0

func _physics_process(delta: float) -> void:
	_transfer_ports(delta)
	is_working = false
	if paused or power_use > 0.0 and get_power_ratio() <= 0.0:
		return
	var seconds_left: float = delta * get_speed()
	while seconds_left > 0.0:
		var recipe: String = get_current_recipe()
		if recipe == "" or not has_ingredients(recipe) or _is_output_full(recipe):
			break
		if fuel_remaining <= 0.0 and not _light_fuel():
			break
		if progress_recipe != recipe:
			progress_recipe = recipe
			progress = 0.0
		# Жжём не дольше, чем осталось плавке: лишние доли кадра съели бы уголь последней плавки
		var left: float = maxf(float(Database.craftings[recipe].get("Time", 10.0)) - progress, 0.0)
		var burn: float = minf(seconds_left, minf(fuel_remaining, left))
		progress += burn
		fuel_remaining = maxf(fuel_remaining - burn, 0.0)
		seconds_left -= burn
		is_working = true
		if progress + TIME_EPSILON >= float(Database.craftings[recipe].get("Time", 10.0)):
			_finish_smelt(recipe)
		if fuel_remaining <= 0.0001:
			fuel_remaining = 0.0
			burning_item = ""

func _finish_smelt(recipe: String) -> void:
	GameManager.buildings.history.record_recipe(recipe, self)
	for item in Database.craftings[recipe]["Ingredients"]:
		_remove_input(item, int(Database.craftings[recipe]["Ingredients"][item]))
	var result: String = Database.get_recipe_result(recipe)
	if result != "":
		output[result] = output.get(result, 0) + Database.get_recipe_amount(recipe)
		GameManager.discover(result)
	progress = 0.0
	progress_recipe = ""

func _light_fuel() -> bool:
	if fuel_item == "" or fuel_count <= 0:
		return false
	var duration: float = float(Database.items.get(fuel_item, {}).get("Fuel_Time", 0.0))
	if duration <= 0.0:
		return false
	var lit_item: String = fuel_item
	EventBus.factory_flow.emit(lit_item, 0.0, 1.0, self)
	fuel_count -= 1
	if fuel_count <= 0:
		fuel_count = 0
		fuel_item = ""
	burning_item = lit_item
	fuel_remaining = duration
	fuel_duration = duration
	return true

func get_current_recipe() -> String:
	if progress_recipe != "" and Database.craftings.has(progress_recipe) and Database.craftings[progress_recipe].get("Station", "") == station:
		return progress_recipe
	if auto_recipe != "" and Database.craftings.has(auto_recipe) and Database.craftings[auto_recipe].get("Station", "") == station:
		return auto_recipe
	if not auto_pick:
		return ""
	for item in input:
		var recipe: String = _find_recipe_for(item)
		if recipe != "":
			auto_recipe = recipe
			return recipe
	return ""

func get_progress_ratio() -> float:
	if progress_recipe == "" or not Database.craftings.has(progress_recipe):
		return 0.0
	var duration: float = float(Database.craftings[progress_recipe].get("Time", 10.0))
	return clampf(progress / duration, 0.0, 1.0)

func get_led_color() -> Color:
	if is_working:
		return LED_WORKING
	var recipe: String = get_current_recipe()
	if recipe != "" and _is_output_full(recipe):
		return LED_LOW_POWER
	if recipe != "" and has_ingredients(recipe) and fuel_remaining <= 0.0:
		return LED_LOW_POWER
	return LED_OFF

func _is_output_full(recipe: String) -> bool:
	var result: String = Database.get_recipe_result(recipe)
	return result != "" and output.get(result, 0) + Database.get_recipe_amount(recipe) > OUTPUT_LIMIT

func accepts_input(item: String) -> bool:
	if auto_recipe != "" and Database.craftings.has(auto_recipe) and Database.craftings[auto_recipe].get("Station", "") == station:
		return Database.craftings[auto_recipe]["Ingredients"].has(item)
	# Рецепт по руде печь выбирает сама, только пока игрок её не настраивал; снял выбор — стоит
	return auto_pick and _find_recipe_for(item) != ""

func put_input(item: String, amount: int) -> int:
	if amount <= 0 or not accepts_input(item):
		return 0
	var moved: int = mini(amount, get_insert_space(item))
	if moved > 0:
		if auto_recipe == "":
			auto_recipe = _find_recipe_for(item)
		input[item] = input.get(item, 0) + moved
	return moved

func take_input(item: String, amount: int) -> int:
	var taken: int = mini(amount, input.get(item, 0))
	_remove_input(item, taken)
	# Рецепт остаётся выбранным, как в Captain of Industry: его меняет только игрок
	if input.is_empty():
		progress = 0.0
		progress_recipe = ""
	return taken

func get_insert_space(item: String) -> int:
	if Database.items.get(item, {}).get("Fuel_Time", 0.0) > 0.0:
		return maxi(FUEL_STACK - fuel_count, 0) if fuel_item == "" or fuel_item == item else 0
	if not accepts_input(item):
		return 0
	var stacksize: int = int(Database.items.get(item, {}).get("Stacksize", 100))
	return maxi(stacksize - input.get(item, 0), 0)

func put_fuel(item: String, amount: int) -> int:
	if amount <= 0 or Database.items.get(item, {}).get("Fuel_Time", 0.0) <= 0.0:
		return 0
	var moved: int = mini(amount, get_insert_space(item))
	if moved > 0:
		fuel_item = item
		fuel_count += moved
		# Уголь сразу превращается в горящее топливо: в запасе остаются только следующие
		if fuel_remaining <= 0.0:
			_light_fuel()
	return moved

func take_fuel(item: String, amount: int) -> int:
	if item != fuel_item:
		return 0
	var taken: int = mini(amount, fuel_count)
	fuel_count -= taken
	if fuel_count <= 0:
		fuel_item = ""
		fuel_count = 0
	return taken

func insert_item(item: String, amount: int) -> int:
	if Database.items.get(item, {}).get("Fuel_Time", 0.0) > 0.0:
		return put_fuel(item, amount)
	return put_input(item, amount)

func get_stock(item: String) -> int:
	return input.get(item, 0)

func get_status_text() -> String:
	var recipe: String = get_current_recipe()
	if recipe != "":
		if _is_output_full(recipe):
			return "Output full"
		var missing: PackedStringArray = []
		for item in Database.craftings[recipe]["Ingredients"]:
			var deficit: int = int(Database.craftings[recipe]["Ingredients"][item]) - int(input.get(item, 0))
			if deficit > 0:
				missing.append("%s ×%d" % [item, deficit])
		if not missing.is_empty():
			return "Needs " + ", ".join(missing)
		if fuel_remaining <= 0.0 and fuel_count <= 0:
			return "Add fuel"
		return "Smelting" if is_working else "Ready to smelt"
	if not output.is_empty():
		return "Ready to collect"
	if not input.is_empty():
		return "Add material"
	return "Add smeltable material"

func get_info() -> String:
	return item_name + "\n" + get_status_text()

func get_badge() -> Dictionary:
	# An empty or merely loaded furnace has no current product to advertise. The world badge appears
	# only while a real batch is underway or when there is output to collect.
	var recipe: String = progress_recipe if progress > 0.0 and Database.craftings.has(progress_recipe) else ""
	if recipe != "":
		var result: String = Database.get_recipe_result(recipe)
		var state: String = "full" if _is_output_full(recipe) else "working" if is_working else "waiting"
		return {Item = result, Progress = get_progress_ratio(), State = state, Count = output.get(result, 0)}
	if output.is_empty():
		return {}
	var ready_item: String = str(output.keys()[0])
	return {Item = ready_item, Progress = 1.0, State = "idle", Count = output.get(ready_item, 0)}

func get_alert() -> String:
	var recipe: String = get_current_recipe()
	if recipe != "" and _is_output_full(recipe):
		return "Output full"
	return "No fuel" if recipe != "" and has_ingredients(recipe) and fuel_remaining <= 0.0 and fuel_count <= 0 else ""

func get_contents() -> Dictionary:
	var contents: Dictionary = super.get_contents()
	if fuel_item != "" and fuel_count > 0:
		contents[fuel_item] = contents.get(fuel_item, 0) + fuel_count
	return contents

# Снять выбор рецепта (повторный щелчок по способу в окне): печь стоит, сырьё остаётся во входе,
# топливо не горит, новая руда не принимается, пока способ не выберут снова
func stop() -> void:
	super.stop()
	progress_recipe = ""

func get_save_data() -> Dictionary:
	var data: Dictionary = super.get_save_data()
	data["Fuel_Item"] = fuel_item
	data["Fuel_Count"] = fuel_count
	data["Burning_Item"] = burning_item
	data["Fuel_Remaining"] = fuel_remaining
	data["Fuel_Duration"] = fuel_duration
	return data

func load_save_data(data: Dictionary) -> void:
	super.load_save_data(data)
	queue.clear()
	paused = false
	# Выбранный рецепт переживает сохранение; рецепт другой станции или исчезнувший — сбрасываем
	if auto_recipe != "" and (not Database.craftings.has(auto_recipe) or Database.craftings[auto_recipe].get("Station", "") != station):
		auto_recipe = ""
	fuel_item = str(data.get("Fuel_Item", ""))
	fuel_count = int(data.get("Fuel_Count", 0))
	# Старые печи хранили уголь во входе и расходовали его рецептом. Переносим его в новую ячейку топлива.
	if input.has("Coal"):
		if fuel_item == "":
			fuel_item = "Coal"
		fuel_count += int(input["Coal"])
		input.erase("Coal")
	if not Database.items.has(fuel_item) or Database.items.get(fuel_item, {}).get("Fuel_Time", 0.0) <= 0.0:
		fuel_item = ""
		fuel_count = 0
	fuel_count = clampi(fuel_count, 0, FUEL_STACK)
	if fuel_count <= 0:
		fuel_item = ""
	burning_item = str(data.get("Burning_Item", ""))
	fuel_remaining = maxf(float(data.get("Fuel_Remaining", 0.0)), 0.0)
	fuel_duration = maxf(float(data.get("Fuel_Duration", fuel_remaining)), fuel_remaining)
	if fuel_remaining <= 0.0:
		burning_item = ""
	if auto_recipe == "" and auto_pick and not input.is_empty():
		auto_recipe = _find_recipe_for(input.keys()[0])
