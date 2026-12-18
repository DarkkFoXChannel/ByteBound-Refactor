extends SceneTree

# Остров из генератора. Без выдачи предметов, наград, ручной правки карты и open_all.
# Переходы между точками и клики по окнам сокращены. Добыча, подбор, работа
# машин, стоимость клеток, ленты, жёлоб и рука — обычный код игры.
var gm
var db
var world
var buildings
var inv
var station
var quests
var home: Vector2i
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	db = root.get_node("Database")
	gm.save_manager.save_path = "user://test_first_line.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.pending_seed = 42
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_settings.cfg"
	root.add_child(load("res://main.tscn").instantiate())
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("  OK   " if ok else "  FAIL ", message)

func stand(cell: Vector2i) -> void:
	gm.player.global_position = world.terrain.map_to_local(cell)

func gather(item: String, amount: int) -> void:
	var goal: int = inv.get_amount(item) + amount
	var cells: Array = world.gather_layer.get_used_cells() if item == "Wood" else world.deposits.cells.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(home) < b.distance_squared_to(home))
	for cell: Vector2i in cells:
		if item == "Wood":
			if world.get_object_at(cell) != "Tree":
				continue
		elif world.deposits.get_drop(cell) != item:
			continue
		var point: Vector2 = world.terrain.map_to_local(cell)
		if world.get_object_cell_at_mouse(point) != cell:
			continue
		stand(cell + Vector2i.DOWN)
		for batch in amount:
			for hit in 5:
				world.hit_object(point)
				await create_timer(0.39).timeout
			await create_timer(0.6).timeout
			if inv.get_amount(item) >= goal:
				return
			if item == "Wood":
				break
		if item != "Wood":
			break
	check(false, "Сбор %s, карман %s" % [item, inv.inventory_list])

func build(item: String, cell: Vector2i, direction: Vector2i = Vector2i.RIGHT) -> Node:
	stand(cell + Vector2i(0, -2))
	if not db.is_item_open(item) or not buildings.can_place(item, cell):
		check(false, "Не поставить %s в %s с запасами %s" % [item, cell, inv.inventory_list])
		quit(1)
		return null
	buildings.build_direction = direction
	buildings.place(item, cell)
	return buildings.get_building(cell)

func open_at(machine: Node) -> void:
	stand(machine.cell + Vector2i(0, -2))
	world._on_cell_interaction(machine.global_position)

func produce(machine: Node, recipe: String, count: int) -> void:
	open_at(machine)
	if not station.get_recipes().has(recipe):
		check(false, "Нет рецепта " + recipe)
		return
	if station.selected != recipe:
		station._pick(recipe)
	for item: String in db.craftings[recipe].Ingredients:
		var qty: int = db.craftings[recipe].Ingredients[item] * count
		check(station.deposit(item, qty) == qty, "Загрузка %d %s" % [qty, item])
	station.close()
	await create_timer(float(db.craftings[recipe].get("Time", 1.0)) * count + 1.0).timeout
	open_at(machine)
	station.hovered_kind = "out"
	check(station.withdraw(db.get_recipe_result(recipe)) == count * db.get_recipe_amount(recipe), "Готово: " + recipe)
	station.close()

# Место под короткую прямую линию, ящик и соседнюю печь.
func find_site(resource: String) -> Vector2i:
	for cell: Vector2i in world.deposits.cells:
		if world.deposits.get_drop(cell) != resource:
			continue
		var clear: bool = true
		for x in 6:
			for y in 7:
				var pos: Vector2i = cell + Vector2i(x, y)
				if not world.is_land(pos) or world.get_object_at(pos) != "" or buildings.get_building(pos) != null:
					clear = false
		if clear:
			return cell
	return Vector2i(-1, -1)

func run() -> void:
	for i in 6:
		await process_frame
	world = gm.world
	buildings = gm.buildings
	inv = gm.player.inventory
	station = gm.station_window
	quests = gm.tutorial
	home = world.terrain.local_to_map(gm.player.global_position)
	check(world.map_seed == 42 and inv.inventory_list.is_empty(), "Новый остров с пустым карманом")
	seed(42)
	Engine.time_scale = 6.0
	await gather("Stone", 12)
	var furnace := build("Stone Furnace", home + Vector2i(-4, 0))
	await gather("Coal", 8)
	open_at(furnace)
	check(station.deposit("Coal", 5) == 5, "Топливо для 20 плавок")
	station.close()
	await gather("Raw Copper", 4)
	await produce(furnace, "Copper Ingot", 4)
	check(quests.is_quest_completed("FirstIngot"), "Медь первой ведёт к генератору")
	await gather("Stone", 6)
	var generator := build("Burner Generator", home + Vector2i(-4, -3))
	open_at(generator)
	check(station.deposit("Coal") == 3, "Генератор заправлен")
	station.close()
	await gather("Raw Iron", 6)
	await produce(furnace, "Iron Ingot", 6)
	await gather("Wood", 10)
	var site: Vector2i = find_site("Raw Iron")
	if site == Vector2i(-1, -1):
		check(false, "Нет площадки")
		quit(1)
		return
	var drill := build("Electric Drill", site)
	var box := build("Storage Crate", site + Vector2i(1, 5))
	open_at(box)
	gm.storage_panel.deposit("Iron Ingot", 1)
	check(not quests.is_quest_completed("FirstDelivery"), "Ручной вклад не засчитывается как доставка")
	gm.storage_panel.withdraw("Iron Ingot", 1)
	gm.storage_panel.close()
	for i in 3:
		build("Conveyor Belt", drill.get_chute_cell() + Vector2i.DOWN * i, Vector2i.DOWN)
	check(inv.get_amount("Iron Ingot") == 1 and not quests.is_quest_completed("FirstDelivery"), "Три клетки за три слитка, одних построек мало")
	stand(home)
	await create_timer(19.0).timeout
	check(box.get_stock("Raw Iron") >= 6 and quests.is_quest_completed("FirstDelivery"), "Бур доставил железо в ящик в отсутствие игрока")
	check(not inv.discovered_items.has("Iron Gear"), "Первая линия работает до производства деталей")
	open_at(box)
	check(gm.storage_panel.withdraw("Raw Iron", 6) == 6, "Железо на развитие из ящика")
	gm.storage_panel.close()
	await produce(furnace, "Iron Ingot", 6)
	var assembler := build("Assembler", home + Vector2i(0, -3))
	await produce(assembler, "Iron Gear", 2)
	await gather("Raw Copper", 2)
	await produce(furnace, "Copper Ingot", 2)
	await produce(assembler, "Copper Wire", 1)
	check(quests.is_quest_completed("FirstParts"), "Обе детали изготовлены в сборщике")
	await gather("Stone", 12)
	await gather("Coal", 2)
	var second := build("Stone Furnace", site + Vector2i(4, 5))
	open_at(second)
	station.deposit("Coal")
	station.close()
	build("Robot Arm", site + Vector2i(3, 5))
	stand(home)
	await create_timer(9.0).timeout
	check(second.output.get("Iron Ingot", 0) > 0 and quests.is_quest_completed("FeedFurnace"), "Рука подала руду, печь выплавила железо")
	check(quests.get_chapter_progress(load("res://Questbook/questbook_data.gd").find_chapter("automation")).Done == 2, "Первая линия завершена")
	check(quests.is_quest_available(quests.find_quest("FirstCircuit")), "Открыта электроника")
	check(not inv.discovered_items.has("Bronze Ingot") and not quests.is_quest_completed("FeedGenerator"), "Без бронзы и ложного зачёта подачи угля")
	await coal_loop(generator, furnace, assembler, box)
	print("FAILURES: ", failures)
	quit(failures)

# Запуск на одном угле. Второй генератор остаётся единственным источником
# и должен получить новый уголь до того, как догорит первый.
func coal_loop(generator: Node, furnace: Node, assembler: Node, box: Node) -> void:
	var site: Vector2i = find_site("Coal")
	if site == Vector2i(-1, -1):
		check(false, "Нет площадки под уголь")
		return
	await gather("Coal", 6)
	open_at(generator)
	station.deposit("Coal", 2)
	station.close()
	open_at(furnace)
	station.deposit("Coal", 3)
	station.close()
	await gather("Raw Copper", 4)
	await produce(furnace, "Copper Ingot", 4)
	await gather("Stone", 6)
	var second_generator := build("Burner Generator", site + Vector2i(1, 4))
	open_at(box)
	check(gm.storage_panel.withdraw("Raw Iron", 8) == 8, "Запас из железной линии")
	gm.storage_panel.close()
	await produce(furnace, "Iron Ingot", 8)
	await produce(assembler, "Iron Gear", 2)
	await produce(assembler, "Copper Wire", 1)
	open_at(second_generator)
	check(station.deposit("Coal", 1) == 1, "Один уголь на запуск")
	station.close()
	generator.stop()
	build("Electric Drill", site)
	build("Conveyor Belt", site + Vector2i(1, 2), Vector2i.DOWN)
	build("Robot Arm", site + Vector2i(1, 3), Vector2i.DOWN)
	stand(home)
	await create_timer(38.0).timeout
	check(second_generator.get_stock("Coal") >= 2 and quests.is_quest_completed("FeedGenerator"), "Угольный бур снабжает собственный генератор")
