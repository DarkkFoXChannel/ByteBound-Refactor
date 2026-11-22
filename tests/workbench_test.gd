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
var station
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_workbench.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	# Весь контент сразу: эры проверяет progression_test
	main.get_node("Progression").open_all = true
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
	check(station.machine == bench, "F открыл окно верстака")
	check(station.selected == "" and not bench.has_input_port(), "способ не выбран; руки верстак не кормят")
	var recipes: Array = station.get_recipes()
	check(recipes.has("Workbench Iron Gear") and recipes.has("Workbench Copper Wire") and recipes.has("Network Link") and not recipes.has("Backpack"), "шестерня, провод и Network Link — на верстаке, рюкзака больше нет: %s" % str(recipes))
	check(not recipes.has("Motor") and not recipes.has("Processor"), "мотора и процессора на верстаке нет")

	print("== Выбрать способ, положить, подождать, забрать")
	station._pick("Workbench Iron Gear")
	check(station.deposit("Copper Ingot") == 0, "медь в способ шестерни не ложится")
	check(station.deposit("Iron Ingot", 4) == 4 and inv.get_amount("Iron Ingot") == 16, "в верстак легло 4 слитка")
	await wait_game(6.0)
	check(bench.output.get("Iron Gear", 0) == 2, "верстак сам сделал 2 шестерни: %s" % bench.output)
	station.hovered_kind = "out"
	station.withdraw("Iron Gear")
	check(inv.get_amount("Iron Gear") == 2, "шестерни забраны щелчком по ячейке")
	check(station.selected == "Workbench Iron Gear" and bench.auto_recipe == "Workbench Iron Gear", "верстак держит выбранный рецепт")
	station._pick("Workbench Iron Gear")
	station._rebuild()
	check(station.selected == "" and bench.auto_recipe == "" and station.window != null, "повторный щелчок снял выбор, панель на месте")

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
