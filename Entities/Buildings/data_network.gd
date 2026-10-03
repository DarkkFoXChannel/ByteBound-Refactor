class_name DataNetwork
extends RefCounted

# Сеть данных как в AE2: хранилища сети — один общий склад,
# машины сами берут из него сырьё и сдают туда продукцию

# Узлы передают данные дальше (кабели, ядро), устройства только подключены
var nodes: Array[Building] = []
var endpoints: Array[Building] = []
var storages: Array[Storage] = []
# Сеть работает, пока хоть одно ядро получает энергию
var is_online: bool = false

func update() -> void:
	is_online = false
	for node in nodes:
		if node is NetworkCore and node.is_powered():
			is_online = true

func get_items() -> Dictionary:
	var items: Dictionary = {}
	if not is_online:
		return items
	for storage in storages:
		for item in storage.contents:
			items[item] = items.get(item, 0) + storage.contents[item]
	return items

func get_amount(item: String) -> int:
	if not is_online:
		return 0
	var amount: int = 0
	for storage in storages:
		amount += storage.contents.get(item, 0)
	return amount

func has_items(items: Dictionary, multiplier: int = 1) -> bool:
	for item in items:
		if get_amount(item) < items[item] * multiplier:
			return false
	return true

func get_free_space(item: String) -> int:
	if not is_online:
		return 0
	var space: int = 0
	for storage in storages:
		space += storage.get_free_space(item)
	return space

# Положить сколько влезет. Сначала туда, где такой предмет уже лежит
func put(item: String, amount: int) -> int:
	if not is_online:
		return 0
	var left: int = amount
	for prefer_same in [true, false]:
		for storage in storages:
			if left <= 0 or storage.contents.has(item) != prefer_same:
				continue
			var stored: int = mini(left, storage.get_free_space(item))
			if stored > 0:
				storage.add(item, stored)
				left -= stored
	return amount - left

func take(item: String, amount: int) -> int:
	if not is_online:
		return 0
	var left: int = amount
	for storage in storages:
		var taken: int = mini(left, storage.contents.get(item, 0))
		if taken > 0:
			storage.remove(item, taken)
			left -= taken
	return amount - left

# ---------- автокрафт ----------

const MAX_PLAN_DEPTH: int = 12

func get_patterns() -> Array[String]:
	var patterns: Array[String] = []
	for endpoint in endpoints:
		var provider: PatternProvider = endpoint as PatternProvider
		if provider:
			patterns.append_array(provider.patterns)
	return patterns

func has_pattern(recipe: String) -> bool:
	return get_patterns().has(recipe)

# Записать рецепт в первое хранилище шаблонов со свободным местом
func add_pattern(recipe: String) -> bool:
	for endpoint in endpoints:
		var provider: PatternProvider = endpoint as PatternProvider
		if provider and provider.has_free_slot():
			provider.patterns.append(recipe)
			return true
	return false

# Каким закодированным рецептом сеть умеет делать этот предмет ("" — никаким)
func find_pattern_for(item: String) -> String:
	for recipe in get_patterns():
		if Database.get_recipe_result(recipe) == item:
			return recipe
	return ""

# Сделает ли сеть сама amount штук предмета: есть шаблон, а на всех этапах хватает
# сырья и машин (как пошаговая проверка в AE2)
func can_autocraft(item: String, amount: int) -> bool:
	var recipe: String = find_pattern_for(item)
	if recipe == "" or amount <= 0:
		return false
	var plan: Dictionary = plan_order(recipe, ceili(amount / float(Database.get_recipe_amount(recipe))))
	return plan["Missing"].is_empty() and plan["Missing_Stations"].is_empty()

# Машины сети, которые выполняют рецепты станции ("Hand" — ассемблеры)
func get_executors(station: String) -> Array[Machine]:
	var executors: Array[Machine] = []
	for endpoint in endpoints:
		var machine: Machine = endpoint as Machine
		if machine and machine.station == station and not machine is Generator:
			executors.append(machine)
	return executors

func get_free_cpu() -> CraftingCpu:
	for endpoint in endpoints:
		var cpu: CraftingCpu = endpoint as CraftingCpu
		if cpu and cpu.order.is_empty() and cpu.is_powered():
			return cpu
	return null

# План заказа: шаги от сырья к результату, что зарезервировать со склада,
# чего не хватает и каких машин нет. Нехватку закрывают шаблоны рекурсивно
# extra_stock — ещё сырьё (инвентарь игрока при ручном крафте). is_manual — последний шаг
# делает сам игрок или машина, в чьём меню нажали Load, а не машины сети
func plan_order(recipe: String, crafts: int, extra_stock: Dictionary = {}, is_manual: bool = false) -> Dictionary:
	var plan: Dictionary = {Steps = [], Reserve = {}, Missing = {}, Missing_Stations = []}
	var stock: Dictionary = get_items()
	for item in extra_stock:
		stock[item] = stock.get(item, 0) + extra_stock[item]
	_plan_recipe(recipe, crafts, plan, stock, {}, 0)
	plan["Steps"][-1]["Manual"] = is_manual
	for step in plan["Steps"]:
		if step.get("Manual", false):
			continue
		var station: String = Database.craftings[step["Recipe"]]["Station"]
		if get_executors(station).is_empty() and not plan["Missing_Stations"].has(station):
			plan["Missing_Stations"].append(station)
	return plan

func _plan_recipe(recipe: String, crafts: int, plan: Dictionary, stock: Dictionary, surplus: Dictionary, depth: int) -> void:
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	for item in ingredients:
		var need: int = ingredients[item] * crafts
		# Сначала излишки прошлых шагов, потом склад, потом подзаказ по шаблону
		var from_surplus: int = mini(need, surplus.get(item, 0))
		surplus[item] = surplus.get(item, 0) - from_surplus
		need -= from_surplus
		var from_stock: int = mini(need, stock.get(item, 0))
		stock[item] = stock.get(item, 0) - from_stock
		need -= from_stock
		if from_stock > 0:
			plan["Reserve"][item] = plan["Reserve"].get(item, 0) + from_stock
		if need <= 0:
			continue
		var sub_recipe: String = find_pattern_for(item)
		if sub_recipe != "" and depth < MAX_PLAN_DEPTH:
			var amount: int = Database.get_recipe_amount(sub_recipe)
			var sub_crafts: int = ceili(float(need) / amount)
			_plan_recipe(sub_recipe, sub_crafts, plan, stock, surplus, depth + 1)
			surplus[item] = surplus.get(item, 0) + sub_crafts * amount - need
		else:
			plan["Missing"][item] = plan["Missing"].get(item, 0) + need
	plan["Steps"].append({Recipe = recipe, Count = crafts, Dispatched = 0, Done = 0})

func get_total_amount() -> int:
	var total: int = 0
	for storage in storages:
		total += storage.get_total_amount()
	return total

# Типы считаются по ячейкам хранилищ: у каждого свой лимит типов
func get_summary() -> String:
	if not is_online:
		return "Network offline: needs a powered Network Core"
	var types: int = 0
	var max_types: int = 0
	var capacity: int = 0
	for storage in storages:
		types += storage.contents.size()
		max_types += storage.max_types
		capacity += storage.capacity
	return "Storage: %d / %d types   %d / %d items" % [types, max_types, get_total_amount(), capacity]

# Имя сети хранит ядро. Ядер может быть несколько — переименовываются все
func get_network_name() -> String:
	for node in nodes:
		if node is NetworkCore:
			return node.network_name
	return ""

func set_network_name(new_name: String) -> void:
	for node in nodes:
		if node is NetworkCore:
			node.network_name = new_name
