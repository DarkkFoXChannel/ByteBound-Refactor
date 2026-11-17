extends SceneTree

# Верстак: ручная станция без энергии для базовых деталей и снаряжения. Ручного крафта «из воздуха» нет:
# рецепт загружают в верстак, он делает его со временем, готовое забирают кнопкой Collect.
# Снаряжение надевается щелчком в кармане. Ассемблер собирается без процессора
var main: Node
var gm
var bus
var b
var db
var inv
var menu
var station
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_workbench.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_game(seconds: float) -> void:
	Engine.time_scale = 4.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	inv = gm.player.inventory
	menu = gm.crafting_menu
	station = gm.station_window
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))

	print("== Постройка")
	check(db.items["Workbench"]["Category"] == "Production" and db.get_build_cost("Workbench") == {"Wood": 10, "Stone": 4}, "верстак во вкладке Production за 10 дерева и 4 камня")
	check(not db.get_build_cost("Assembler").has("Processor"), "ассемблер без процессора: %s" % db.get_build_cost("Assembler"))
	bus.add_item_to_inventory.emit("Wood", 10)
	bus.add_item_to_inventory.emit("Stone", 4)
	check(b.can_place("Workbench", Vector2i(34, 26)), "верстак ставится")
	b.place("Workbench", Vector2i(34, 26))
	var bench = b.get_building(Vector2i(35, 26))
	check(bench != null and bench.size == Vector2i(2, 1) and inv.get_amount("Wood") == 0, "верстак 2x1 стоит, дерево ушло")
	check(bench.power_use == 0.0 and not bench.is_data_endpoint, "без энергии и не в сети")

	print("== Рецепты верстака")
	for item in ["Iron Ingot", "Copper Ingot", "Wood"]:
		bus.add_item_to_inventory.emit(item, 20)
	bench.interact()
	await frames(2)
	check(station.machine == bench and not menu.visible, "F открыл окно верстака")
	check(station.selected == station.get_recipes()[0] and not bench.has_input_port(), "выбран первый рецепт; руки верстак не кормят")
	var recipes: Array = station.get_recipes()
	check(recipes.has("Workbench Iron Gear") and recipes.has("Workbench Copper Wire") and recipes.has("Backpack"), "шестерня, провод и рюкзак — на верстаке: %s" % str(recipes))
	check(not recipes.has("Motor") and not recipes.has("Processor"), "мотора и процессора на верстаке нет")

	print("== Загрузить, подождать, забрать")
	station._pick("Workbench Iron Gear")
	station.amount = 2
	station._make()
	check(inv.get_amount("Iron Ingot") == 16 and bench.queue.size() == 1, "в верстак ушло 4 слитка, задание в очереди")
	await wait_game(6.0)
	check(bench.output.get("Iron Gear", 0) == 2, "верстак сделал 2 шестерни: %s" % bench.output)
	station._take()
	check(inv.get_amount("Iron Gear") == 2, "шестерни забраны")

	print("== Рюкзак из верстака надевается из кармана")
	var types_before: int = inv.max_item_types
	station._pick("Backpack")
	station._make()
	await wait_game(5.0)
	# Без рюкзака в кармане 4 типа, все заняты: освободить место под рюкзак
	bus.remove_item_from_inventory.emit("Copper Ingot", inv.get_amount("Copper Ingot"))
	station._take()
	check(inv.get_amount("Backpack") == 1 and inv.max_item_types == types_before, "рюкзак в кармане, ещё не надет: %d шт., типов %d (было %d)" % [inv.get_amount("Backpack"), inv.max_item_types, types_before])
	main.get_node("UI/ItemTransfer").equip_from_pocket("Backpack")
	check(inv.get_amount("Backpack") == 0 and inv.max_item_types == types_before + 4, "щелчок надел рюкзак: +4 типа")
	station.close()

	print("== Ассемблер не делает снаряжение")
	var assembler_recipes: Array = []
	for recipe in db.craftings:
		if db.craftings[recipe]["Station"] == "Hand":
			assembler_recipes.append(recipe)
	check(assembler_recipes.has("Iron Gear") and assembler_recipes.has("Processor"), "ассемблер делает детали и процессоры")
	check(not assembler_recipes.has("Backpack") and not assembler_recipes.has("Network Link"), "снаряжение — только верстак")

	print("FAILURES: ", failures)
	quit(failures)
