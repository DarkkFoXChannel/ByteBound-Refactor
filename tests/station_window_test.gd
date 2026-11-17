extends SceneTree

# Панель машины (UI/StationWindow): справа и не шире четверти экрана; Craft N (сырьё из входа, потом из кармана),
# Max, ячейки входа (ЛКМ доложить, ПКМ забрать) и выхода (ЛКМ забрать), Take all, Stop (сырьё во вход), Loop и пауза,
# рецепт меняется всегда; верстак — без Loop; потолок выхода; значки над машинами; мир не темнеет; окна закрывают друг друга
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
	gm.save_manager.save_path = "user://test_station_window.sav"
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

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func clear_inventory() -> void:
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func open(machine) -> void:
	bus.station_opened.emit(machine)
	await frames(2)

func wheel_down() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN
	event.pressed = true
	return event

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	inv = gm.player.inventory
	inv.max_item_types = 30
	station = gm.station_window
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	clear_inventory()

	print("== Печь: панель, список рецептов, пустое состояние")
	var furnace = put("Stone Furnace", Vector2i(34, 26))
	await open(furnace)
	check(station.is_open() and station.machine == furnace and station.window != null, "F по печи открыл панель")
	await frames(15)
	var rect: Rect2 = station.window.get_rect()
	check(rect.end.x <= station.size.x and rect.end.x >= station.size.x - 20.0 and rect.size.x <= station.size.x * 0.31, "панель справа, около трети экрана: %s" % rect)
	check(station.get_recipes().size() >= 5 and station.get_recipes()[0] == "Copper Ingot", "список рецептов начинается с меди: %s" % [station.get_recipes()])
	check(station.selected == "Copper Ingot" and furnace.auto_recipe == "Copper Ingot", "рецепт выбран и печь его держит")
	check(station.get_state()[0].begins_with("Needs "), "пустая печь просит сырьё: %s" % station.get_state()[0])
	var empty_cells: Array = station.transfer_cells
	check(empty_cells.any(func(cell: Dictionary) -> bool: return cell["Item"] == "Raw Copper" and cell["Kind"] == "in" and not cell["Available"]), "пустой вход — силуэт руды выбранного рецепта")
	check(empty_cells.any(func(cell: Dictionary) -> bool: return cell["Item"] == "" and cell["Kind"] == "fuel"), "пустое топливо — силуэт огня")
	var panel_buttons: Array = []
	for node in station.window.find_children("*", "Button", true, false):
		panel_buttons.append(node.text)
	check(not panel_buttons.has("Loop") and not panel_buttons.has("Stop") and not panel_buttons.has("Craft"), "в панели печи нет Loop, Stop и кнопки количества: %s" % [panel_buttons])
	station._pick("Copper Ingot")
	print("== Топливо отдельно от сырья, плавка идёт сама")
	bus.add_item_to_inventory.emit("Raw Copper", 10)
	bus.add_item_to_inventory.emit("Coal", 5)
	check(station.deposit("Coal") == 5 and furnace.fuel_item == "Coal" and furnace.fuel_count == 4 and furnace.fuel_remaining > 0.0 and furnace.input.is_empty(), "уголь из кармана — в топку, один сразу горит: %s" % [furnace.input])
	station.hovered_kind = "fuel"
	check(station.withdraw("Coal", 1) == 1 and furnace.fuel_count == 3, "запас угля в топке можно забрать обратно")
	furnace.put_fuel("Coal", 1)
	check(station.deposit("Raw Copper") == 10 and furnace.input.get("Raw Copper", 0) == 10 and inv.get_amount("Raw Copper") == 0, "руда из кармана — во вход")
	await frames(10)
	check(furnace.is_working and furnace.progress_recipe == "Copper Ingot" and station.get_state()[0] == "Smelting", "с рудой и углём печь плавит: %s" % station.get_state()[0])
	var badge: Dictionary = furnace.get_badge()
	check(badge.get("Item") == "Copper Ingot" and badge.get("State") == "working", "значок над печью: медный слиток, работает: %s" % badge)

	print("== Панель перестраивается только при изменениях")
	var window_before = station.window
	station.refresh()
	station.refresh()
	check(station.window == window_before, "ничего не поменялось — панель та же")
	furnace.output["Copper Ingot"] = 4
	station.refresh()
	check(station.window != window_before, "в выходе появились слитки — панель обновилась")

	print("== Выход: ячейки и перенос мышью")
	var transfer = main.get_node("UI/ItemTransfer")
	furnace.output["Tin Ingot"] = 2
	station._rebuild()
	var buttons: Array = []
	for node in station.window.find_children("*", "Button", true, false):
		buttons.append(node.text)
	check(buttons.has("Take all"), "в выходе два предмета — есть Take all: %s" % [buttons])
	check(transfer._get_window() == station, "панель машины — окно для переноса мышью")
	station.hovered_kind = "out"
	check(station.withdraw("Tin Ingot") == 2 and not furnace.output.has("Tin Ingot") and furnace.output.get("Copper Ingot", 0) == 4 and inv.get_amount("Tin Ingot") == 2, "щелчок по ячейке выхода забрал только олово")
	station._take()
	check(furnace.output.is_empty() and inv.get_amount("Copper Ingot") == 4, "Take all забрал слитки")

	print("== Печь без руды не плавит")
	furnace.input.clear()
	furnace.progress = 0.0
	furnace.progress_recipe = ""
	Engine.time_scale = 4.0
	await create_timer(1.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.is_empty() and not furnace.is_working, "вход пуст — печь стоит")

	print("== Один уголь дожигает плавку до конца")
	furnace.output.clear()
	furnace.input.clear()
	furnace.fuel_item = ""
	furnace.fuel_count = 0
	furnace.burning_item = ""
	furnace.fuel_remaining = 0.0
	furnace.progress = 0.0
	furnace.progress_recipe = ""
	furnace.put_fuel("Coal", 1)
	station._rebuild()
	check(station.transfer_cells.any(func(cell: Dictionary) -> bool: return cell["Item"] == "" and cell["Kind"] == "fuel"), "горящий уголь не остаётся иконкой в топке")
	furnace.input["Raw Copper"] = 2
	Engine.time_scale = 8.0
	await create_timer(21.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.get("Copper Ingot", 0) == 2 and furnace.input.is_empty(), "20 секунд одного угля хватает ровно на две плавки по 10: %s" % [furnace.output])

	print("== Рецепт меняется всегда")
	furnace.output["Copper Ingot"] = 4
	furnace.input["Raw Copper"] = 2
	station._pick("Iron Ingot")
	station._rebuild()
	check(furnace.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot" and furnace.output.get("Copper Ingot", 0) == 4, "рецепт сменился, готовая медь осталась в выходе")
	check(station.get_input_items() == ["Raw Iron", "Raw Copper"], "ячейки входа: сырьё рецепта, потом остаток меди: %s" % [station.get_input_items()])
	check(station.transfer_cells.any(func(cell: Dictionary) -> bool: return cell["Item"] == "Raw Copper" and cell["Kind"] == "in" and cell["Available"]), "остаток чужого сырья видно и можно забрать")
	station.hovered_kind = "in"
	station.withdraw("Raw Copper")
	station._take()
	check(furnace.input.is_empty() and furnace.output.is_empty(), "остатки убраны")

	print("== Потолок выхода")
	station._pick("Copper Ingot")
	furnace.output["Copper Ingot"] = furnace.OUTPUT_LIMIT
	furnace.input["Raw Copper"] = 2
	furnace.fuel_item = "Coal"
	furnace.fuel_count = 5
	await frames(5)
	check(furnace._is_output_full("Copper Ingot") and not furnace.is_working and station.get_state()[0] == "Output full", "50 слитков в выходе — печь стоит и пишет Output full")
	station._take()
	await frames(10)
	check(furnace.is_working or furnace.output.get("Copper Ingot", 0) > 0, "забрали — печь снова плавит")

	print("== Генератор: топливо")
	var generator = put("Burner Generator", Vector2i(34, 30))
	await open(generator)
	station._pick("Burn Wood")
	bus.add_item_to_inventory.emit("Wood", 20)
	station.amount = 4
	station._make()
	check(generator.queue.size() == 1 and generator.queue[0]["Count"] == 4 and inv.get_amount("Wood") == 16 and station.window != null, "Make 4: генератор жжёт 4 дров")
	station._toggle_endless()
	station._toggle_endless()
	check(generator.paused and generator.get_power_supply() == 0.0, "генератор на паузе энергии не даёт")
	station._toggle_endless()
	check(not generator.paused and generator.get_power_supply() > 0.0, "снял паузу — даёт снова")

	print("== Ассемблер: много рецептов — прокрутка")
	# Ассемблер делает только детали (рядов меньше 4) — для прокрутки на время теста ему добавляются заглушки
	for n in 20:
		db.craftings["Test Part %d" % n] = {Station = "Hand", Ingredients = {"Stone": 1}, Result = "Stone"}
	var assembler = put("Assembler", Vector2i(38, 30))
	await open(assembler)
	var rows: int = ceili(station.get_recipes().size() / float(station.GRID_COLUMNS))
	check(rows > station.GRID_ROWS, "рецептов ассемблера больше 4 рядов: %d" % station.get_recipes().size())
	for i in rows + 2:
		station._on_grid_wheel(wheel_down(), rows - station.GRID_ROWS)
	check(station.grid_scroll == rows - station.GRID_ROWS, "колесо докрутило до последнего ряда: %d" % station.grid_scroll)
	station.close()
	for n in 20:
		db.craftings.erase("Test Part %d" % n)

	print("== Верстак: Craft N, без Loop")
	var bench = put("Workbench", Vector2i(30, 26))
	await open(bench)
	check(station.machine == bench and station.selected == station.get_recipes()[0], "панель верстака, выбран первый рецепт")
	station._pick("Workbench Iron Gear")
	bus.add_item_to_inventory.emit("Iron Ingot", 6)
	station.amount = 4
	check(station.logic.get_block_reason("Workbench Iron Gear", 4) != "", "на 4 шестерни железа не хватает")
	station.amount = 3
	station._make()
	check(bench.queue.size() == 1 and bench.queue[0]["Count"] == 3 and inv.get_amount("Iron Ingot") == 0, "3 шестерни в очереди, железо ушло")
	check(bench.get_insert_space("Iron Ingot") == 0, "руки в верстак не кладут")

	print("== Панель лёгкая: мир не темнеет, значки рисуются")
	var dim = main.get_node("UI/WindowDim")
	await frames(20)
	check(station.is_open() and not dim.visible, "панель машины мир не затемняет")
	var badges = main.get_node("MachineBadges")
	check(badges.entries.any(func(entry: Array) -> bool: return entry[2] == bench), "значок над верстаком в списке модуля")

	print("== Окна закрывают друг друга")
	var book = main.get_node("UI/RecipeBook")
	book.open()
	check(book.is_open and not station.is_open(), "книга рецептов закрыла окно станции")
	await open(bench)
	check(station.is_open() and not book.is_open, "окно станции закрыло книгу")
	var crate = put("Storage Crate", Vector2i(30, 30))
	gm.storage_panel.open(crate)
	await frames(2)
	check(gm.storage_panel.is_open() and not station.is_open(), "открылся ящик — окно станции закрылось")
	gm.storage_panel.close()
	await open(furnace)
	gm.player.global_position = Vector2(80, 29) * 16.0
	await frames(3)
	check(not station.is_open(), "отошёл — окно закрылось")
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	await open(furnace)
	b.dismantle(Vector2i(34, 26))
	await frames(3)
	check(not station.is_open(), "печь разобрана — окно закрылось")

	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
