extends SceneTree

# Продолжение first_line. На входе только сырьё и слитки, без open_all и готовых деталей.
# Подготовительные партии ускорены. Руки и обе линии идут на физических кадрах.
var main: Node
var gm
var db
var bus
var b
var panel
var quests
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	db = root.get_node("Database")
	bus = root.get_node("EventBus")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_production.sav"
	gm.save_manager.pending_seed = 42
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()
	create_timer(70.0, true, false, true).timeout.connect(func() -> void: quit(1))

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("  OK   " if ok else "  FAIL ", message)

func build(item: String, x: int, y: int, direction: Vector2i = Vector2i.RIGHT) -> Node:
	var cell := Vector2i(x, y)
	gm.player.global_position = b.terrain.map_to_local(cell + Vector2i.UP * 2)
	if not db.is_item_open(item) or not b.can_place(item, cell):
		check(false, "Недоступно %s %s, карман %s" % [item, cell, gm.player.inventory.inventory_list])
		quit(1)
		return null
	var before: Dictionary = gm.player.inventory.inventory_list.duplicate()
	b.build_direction = direction
	b.place(item, cell)
	for part in db.get_build_cost(item):
		var qty: Variant = db.get_build_cost(item)[part]
		if not qty is int or qty <= 0 or int(before[part]) - gm.player.inventory.get_amount(part) != qty:
			check(false, "Оплата %s за %s" % [part, item])
	return b.get_building(cell)

func load_batch(machine: Node, recipe: String, count: int) -> void:
	machine.interact()
	if not panel.get_recipes().has(recipe):
		check(false, "Рецепт недоступен " + recipe)
		return
	if panel.selected != recipe:
		panel._pick(recipe)
	var cost: Dictionary = db.craftings[recipe].Ingredients
	for part in cost:
		var qty: int = cost[part] * count
		if panel.deposit(part, qty) != qty:
			check(false, "Не загрузить %s для %s" % [part, recipe])
	panel.close()

func produce(machine: Node, recipe: String, count: int) -> void:
	load_batch(machine, recipe, count)
	if machine.network:
		machine.network.update(0.0)
	for i in count:
		machine._physics_process(float(db.craftings[recipe].get("Time", 1.0)))
	machine.interact()
	panel.hovered_kind = "out"
	check(panel.withdraw(db.get_recipe_result(recipe)) == count * db.get_recipe_amount(recipe), "Выход " + recipe)
	panel.close()

func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path: String = ProjectSettings.globalize_path("res://tests/logs/shots/")
	DirAccess.make_dir_recursive_absolute(path)
	check(root.get_texture().get_image().save_png(path + name + ".png") == OK, "Снимок " + name)

func run() -> void:
	for i in 6:
		await process_frame
	b = gm.buildings
	panel = gm.station_window
	quests = gm.tutorial
	for chapter in load("res://Questbook/questbook_data.gd").all_chapters():
		if chapter.Id == "electronics":
			break
		for quest in chapter.Quests:
			if not quest.get("Optional", false):
				quests.completed[quest.Id] = true
	gm.world.deposits.clear_deposits()
	for x in range(28, 46):
		for y in range(20, 36):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	for recipe in db.craftings:
		if db.craftings[recipe].Station in ["Stone Furnace", "Electric Furnace"]:
			check(db.craftings[recipe].Ingredients.size() == 1, "Один вход " + recipe)
	var stock := {"Copper Ingot": 44, "Iron Ingot": 84, "Gold Ingot": 8, "Wood": 10, "Stone": 76, "Coal": 30}
	for part in stock:
		bus.add_item_to_inventory.emit(part, stock[part])
	var crate := build("Storage Crate", 34, 23)
	var book = main.get_node("UI/RecipeBook")
	check(book._get_recipes_making("Circuit") == ["Circuit"], "Сначала только простой способ")
	for x in [30, 33, 36, 39, 42]:
		var generator := build("Burner Generator", x, 32)
		load_batch(generator, "Burn Coal", 6)
	var assembler := build("Assembler", 30, 26)
	produce(assembler, "Iron Gear", 15)
	produce(assembler, "Copper Wire", 24)
	produce(assembler, "Copper Wire", 9)
	produce(assembler, "Circuit", 3)
	var crusher := build("Crusher", 38, 22)
	produce(crusher, "Sand", 8)
	var furnace := build("Electric Furnace", 41, 22)
	produce(furnace, "Electric Glass", 8)
	crate.interact()
	gm.storage_panel.deposit("Iron Gear")
	gm.storage_panel.close()
	check(book._get_recipes_making("Circuit") == ["Circuit", "Board Circuit"], "Второй способ до процессора")
	produce(assembler, "Blank Board", 5)
	check(not quests.is_quest_completed("BoardCircuits"), "Быстрые схемы не заменяют сборку из плат")
	produce(assembler, "Board Circuit", 2)
	produce(assembler, "Heating Coil", 2)
	var smelter := build("Alloy Smelter", 30, 22)
	smelter.interact()
	check(panel.get_recipes().has("Bronze Ingot") and not db.is_item_open("Boiler"), "Бронза доступна до пара")
	panel.close()
	bus.add_item_to_inventory.emit("Coal", 13)
	produce(smelter, "Steel Ingot", 13)
	crate.interact()
	gm.storage_panel.deposit("Blank Board")
	gm.storage_panel.deposit("Circuit")
	gm.storage_panel.withdraw("Iron Gear")
	gm.storage_panel.close()
	produce(assembler, "Motor", 2)
	bus.add_item_to_inventory.emit("Wood", 20)
	var wh := build("Warehouse", 37, 26)
	build("Robot Arm", 40, 23)
	build("Robot Arm", 32, 27)
	build("Robot Arm", 34, 25, Vector2i.DOWN)
	build("Robot Arm", 36, 27)
	crate.interact()
	gm.storage_panel.deposit("Iron Gear")
	gm.storage_panel.withdraw("Blank Board")
	gm.storage_panel.withdraw("Circuit")
	gm.storage_panel.close()
	check(not db.is_item_open("Advanced Assembler"), "До процессора улучшенный сборщик закрыт")
	produce(assembler, "Processor", 1)
	var advanced := build("Advanced Assembler", 33, 26)
	check(quests.is_quest_completed("BuildAdvancedAssembler") and not db.is_item_open("Boiler"), "Серийный выпуск без пара")
	produce(advanced, "Batch Processor", 1)
	crate.interact()
	gm.storage_panel.withdraw("Iron Gear")
	gm.storage_panel.close()
	produce(advanced, "Batch Motor", 1)
	bus.add_item_to_inventory.emit("Gold Ingot", 2)
	crate.interact()
	check(gm.storage_panel.deposit("Gold Ingot", 2) == 2, "Золото в ящике")
	gm.storage_panel.close()
	gm.player.global_position = b.terrain.map_to_local(Vector2i(36, 28))
	gm.camera.zoom_level = 3
	gm.camera.snap_to_player()
	advanced.select_recipe("Batch Circuit")
	advanced.output["Circuit"] = 45
	check(advanced.is_output_full(), "Партия из шести не помещается в пять свободных мест")
	advanced.output.clear()
	furnace.select_recipe("Electric Gold Dust")
	bus.add_item_to_inventory.emit("Raw Gold", 5)
	load_batch(crusher, "Crushed Gold", 5)
	load_batch(assembler, "Blank Board", 2)
	Engine.time_scale = 3.0
	await create_timer(10.0).timeout
	Engine.time_scale = 1.0
	check(advanced.has_job() and not quests.is_quest_completed("BatchCircuits"), "Подаются оба компонента, ждём выпуск")
	await shot("production")
	advanced.interact()
	await create_timer(0.35).timeout
	await shot("batch_recipe")
	panel.close()
	Engine.time_scale = 3.0
	await create_timer(21.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.get("Gold Ingot", 0) == 10 and quests.is_quest_completed("FastSmelting"), "Пять руды дали десять слитков через руку")
	check(wh.get_stock("Circuit") == 12 and advanced.input.is_empty() and advanced.output.is_empty(), "Обе партии в складе без потерь")
	check(quests.is_quest_completed("BatchCircuits") and quests.is_quest_completed("SupplyBoards"), "Учтены только серийные схемы и доставка плат")
	wh.interact()
	check(gm.storage_panel.withdraw("Circuit", 2) == 2, "Берём схемы со склада")
	gm.storage_panel.close()
	build("Advanced Warehouse", 41, 26)
	check(quests.is_quest_completed("BuildAdvancedWarehouse"), "Оплата из кармана и цель на улучшенный склад")
	quests.load_save_data(quests.get_save_data())
	check(quests.is_quest_completed("BatchCircuits") and quests.counters.get("Recipe:Batch Circuit") == 12, "Сохранён выпуск по рецепту")
	var journal = main.get_node("UI/Questbook")
	journal.open()
	journal.select_chapter("mass_production")
	journal.select_quest("BatchCircuits")
	await create_timer(0.4).timeout
	await shot("production_quests")
	journal.close()
	book.open("Circuit")
	await create_timer(0.35).timeout
	await shot("circuit_recipes")
	book.close()
	furnace.load_save_data({Auto = "Steel Ingot", Progress_Recipe = "Steel Ingot", Progress = 4.0, Queue = [{Recipe = "Steel Ingot", Count = 2}], Output = {"Steel Ingot": 1}})
	check(furnace.auto_recipe == "" and furnace.queue.is_empty() and not furnace.has_job(), "Старая электропечь прекратила делать сплавы")
	check(furnace.get_stock("Iron Ingot") == 4 and furnace.get_stock("Coal") == 2 and furnace.output.get("Steel Ingot") == 1, "Сырьё и готовое сохранены")
	print("FAILURES: ", failures)
	quit(failures)
