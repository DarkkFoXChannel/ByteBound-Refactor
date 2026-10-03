class_name CraftingCpu
extends Machine

# Ведёт один заказ автокрафта: держит зарезервированное сырьё в своём буфере,
# раздаёт задания свободным машинам сети, собирает их результаты и сдаёт итог на склад

# Сколько крафтов за раз отдаётся одной машине
const BATCH_SIZE: int = 4
const DISPATCH_INTERVAL: float = 0.25

# {Recipe, Crafts, Steps = [{Recipe, Count, Dispatched, Done, Manual}], Buffer = {item: amount}, Target}
# Manual — последний шаг ручного крафта: его делает игрок (Target = NO_OWNER, результат в инвентарь)
# или машина, в чьём меню нажали Load (Target — её клетка)
var order: Dictionary = {}
var dispatch_timer: float = 0.0

func _physics_process(delta: float) -> void:
	is_working = not order.is_empty() and is_powered() and is_data_online()
	dispatch_timer += delta
	if not is_working or dispatch_timer < DISPATCH_INTERVAL:
		return
	dispatch_timer = 0.0
	if _is_all_done():
		_deliver()
	else:
		_dispatch()

func has_job() -> bool:
	return not order.is_empty()

func is_powered() -> bool:
	return get_power_ratio() > 0.0

func interact() -> void:
	EventBus.list_panel_opened.emit(self)

func can_interact() -> bool:
	return true

# Забрать зарезервированное сырьё со склада (при ручном крафте недостающее — из инвентаря) и начать заказ
func start_order(recipe: String, crafts: int, plan: Dictionary, use_inventory: bool = false, target: Vector2i = NO_OWNER) -> void:
	var buffer: Dictionary = {}
	for item in plan["Reserve"]:
		var need: int = plan["Reserve"][item]
		var taken: int = data_network.take(item, need)
		if use_inventory and taken < need:
			var from_inventory: int = mini(need - taken, GameManager.player.inventory.get_amount(item))
			if from_inventory > 0:
				EventBus.remove_item_from_inventory.emit(item, from_inventory)
				taken += from_inventory
		buffer[item] = taken
	order = {Recipe = recipe, Crafts = crafts, Steps = plan["Steps"], Buffer = buffer, Target = target}

# Шаг готов к раздаче, как только его сырьё оказалось в буфере
func _dispatch() -> void:
	var buffer: Dictionary = order["Buffer"]
	for step in order["Steps"]:
		var left: int = step["Count"] - step["Dispatched"]
		if left <= 0:
			continue
		var ingredients: Dictionary = Database.craftings[step["Recipe"]]["Ingredients"]
		var possible: int = left
		for item in ingredients:
			possible = mini(possible, floori(float(buffer.get(item, 0)) / ingredients[item]))
		if step.get("Manual", false):
			if possible > 0:
				_finish_manual_step(step, possible)
			continue
		var step_station: String = Database.craftings[step["Recipe"]]["Station"]
		for machine in data_network.get_executors(step_station):
			if possible <= 0:
				break
			if not machine.queue.is_empty():
				continue
			var batch: int = mini(possible, BATCH_SIZE)
			for item in ingredients:
				buffer[item] -= ingredients[item] * batch
			machine.enqueue(step["Recipe"], batch, cell)
			step["Dispatched"] += batch
			possible -= batch

# Последний шаг ручного крафта: игрок крафтит мгновенно, результат — в инвентарь
# (не влезло — на склад), а для Load — рецепт загружается в ту машину
func _finish_manual_step(step: Dictionary, count: int) -> void:
	var recipe: String = step["Recipe"]
	var buffer: Dictionary = order["Buffer"]
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	for item in ingredients:
		buffer[item] -= ingredients[item] * count
	step["Dispatched"] += count
	step["Done"] += count
	var target_cell: Vector2i = order.get("Target", NO_OWNER)
	if target_cell != NO_OWNER:
		var target: Machine = GameManager.buildings.get_building(target_cell) as Machine
		if target:
			target.enqueue(recipe, count)
			GameManager.show_text("Loaded x%d" % count, target.global_position, GameManager.TEXT_GOOD)
		else:
			# Машину убрали, пока шёл заказ: сырьё вернётся на склад
			for item in ingredients:
				buffer[item] += ingredients[item] * count
		return
	var result: String = Database.get_recipe_result(recipe)
	var amount: int = Database.get_recipe_amount(recipe) * count
	var to_inventory: int = mini(amount, GameManager.player.inventory.get_free_space(result))
	if to_inventory > 0:
		EventBus.add_item_to_inventory.emit(result, to_inventory)
	if amount > to_inventory:
		buffer[result] = buffer.get(result, 0) + amount - to_inventory
	GameManager.show_text("Crafted %d %s" % [amount, result], GameManager.player.global_position, GameManager.TEXT_GOOD)

func _is_manual_order() -> bool:
	return not order.is_empty() and order["Steps"][-1].get("Manual", false)

func is_waiting_for(recipe: String) -> bool:
	if order.is_empty():
		return false
	for step in order["Steps"]:
		if step["Recipe"] == recipe and step["Done"] < step["Dispatched"]:
			return true
	return false

func receive_result(recipe: String, result: String, amount: int) -> void:
	order["Buffer"][result] = order["Buffer"].get(result, 0) + amount
	for step in order["Steps"]:
		if step["Recipe"] == recipe and step["Done"] < step["Dispatched"]:
			step["Done"] += 1
			return

# Машину с нашими заданиями разобрали: сырьё возвращается в буфер, шаг раздаётся заново
func on_jobs_lost(recipe: String, count: int) -> void:
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	for item in ingredients:
		order["Buffer"][item] = order["Buffer"].get(item, 0) + ingredients[item] * count
	for step in order["Steps"]:
		if step["Recipe"] == recipe and step["Done"] < step["Dispatched"]:
			var lost: int = mini(count, step["Dispatched"] - step["Done"])
			step["Dispatched"] -= lost
			count -= lost
			if count <= 0:
				return

func _is_all_done() -> bool:
	for step in order["Steps"]:
		if step["Done"] < step["Count"]:
			return false
	return true

# Готовое и излишки — на склад. Не влезло — ждём места
func _deliver() -> void:
	var buffer: Dictionary = order["Buffer"]
	for item in buffer.keys():
		buffer[item] -= data_network.put(item, buffer[item])
		if buffer[item] <= 0:
			buffer.erase(item)
	if buffer.is_empty():
		if order["Crafts"] > 0 and not _is_manual_order():
			GameManager.show_text("Crafted %d %s" % [get_order_amount(), get_order_result()], GameManager.player.global_position, GameManager.TEXT_GOOD)
		order = {}

func get_order_result() -> String:
	return Database.get_recipe_result(order["Recipe"])

func get_order_amount() -> int:
	return Database.get_recipe_amount(order["Recipe"]) * order["Crafts"]

# Отмена: недоделанное считается сделанным, буфер возвращается на склад.
# Задания, уже отданные машинам, доделаются и уйдут на склад сами
func cancel_order() -> void:
	if order.is_empty():
		return
	for step in order["Steps"]:
		step["Count"] = step["Done"]
		step["Dispatched"] = step["Done"]
	order["Crafts"] = 0

func get_progress_ratio() -> float:
	if order.is_empty():
		return 0.0
	var total: int = 0
	var done: int = 0
	for step in order["Steps"]:
		total += step["Count"]
		done += step["Done"]
	return float(done) / total if total > 0 else 1.0

func get_contents() -> Dictionary:
	return order["Buffer"].duplicate() if not order.is_empty() else {}

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if order.is_empty():
		lines.append("Idle")
	elif _is_all_done():
		lines.append("Waiting for storage space" if order["Crafts"] > 0 else "Returning items")
	else:
		lines.append("Crafting %d %s  %d%%" % [get_order_amount(), get_order_result(), roundi(get_progress_ratio() * 100.0)])
	lines.append(_get_power_text())
	if not is_data_online():
		lines.append("Data network offline")
	return "\n".join(lines)

func get_panel_title() -> String:
	return item_name

func get_panel_subtitle() -> String:
	return get_status_text().replace("\n", "   ")

func get_panel_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if order.is_empty():
		return rows
	for step in order["Steps"]:
		rows.append({
			Icon = Database.get_recipe_icon(step["Recipe"]),
			Text = "%s   %d/%d" % [Database.get_recipe_name(step["Recipe"]), step["Done"], step["Count"]],
			Action = "",
		})
	return rows

func on_panel_row_action(_index: int) -> void:
	pass

func get_panel_footer() -> String:
	return "Cancel order" if not order.is_empty() and not _is_all_done() else ""

func on_panel_footer() -> void:
	cancel_order()

func get_save_data() -> Dictionary:
	var data: Dictionary = super()
	data["Order"] = order
	return data

func load_save_data(data: Dictionary) -> void:
	super(data)
	order = data.get("Order", {})
