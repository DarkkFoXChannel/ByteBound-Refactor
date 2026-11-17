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

	print("== Печь: панель справа, Make N")
	var furnace = put("Stone Furnace", Vector2i(34, 26))
	await open(furnace)
	check(station.is_open() and station.machine == furnace and station.window != null, "F по печи открыл панель")
	await frames(15)
	var rect: Rect2 = station.window.get_rect()
	check(rect.end.x <= station.size.x and rect.position.x > station.size.x * 0.7 and rect.size.x <= station.size.x * 0.25, "панель справа, не шире четверти экрана: %s" % rect)
	check(station.get_recipes().has("Copper Ingot") and station.selected == station.get_recipes()[0] and station.get_state()[0] == "Idle", "рецепты печи, выбран первый, печь стоит")
	station._pick("Copper Ingot")
	bus.add_item_to_inventory.emit("Raw Copper", 10)
	bus.add_item_to_inventory.emit("Coal", 5)
	station._set_max()
	check(station.amount == 5, "Max: сырья на 5 плавок: %d" % station.amount)
	station.amount = 3
	station._make()
	check(furnace.queue.size() == 1 and furnace.queue[0]["Count"] == 3 and inv.get_amount("Raw Copper") == 4 and inv.get_amount("Coal") == 2, "Craft 3: заказ на 3 плавки, сырьё из кармана")
	check(furnace.input.get("Raw Copper", 0) == 6 and furnace.input.get("Coal", 0) == 3, "сырьё лежит во входе, пока плавки не закончатся: %s" % furnace.input)
	check(furnace.auto_recipe == "", "Make не включает Endless")
	await frames(3)
	check(furnace.has_job() and station.get_state()[0] == "Working" and station.get_jobs_left() == 3, "печь работает, осталось 3")
	var badge: Dictionary = furnace.get_badge()
	check(badge.get("Item") == "Copper Ingot" and badge.get("State") == "working", "значок над печью: медный слиток, работает: %s" % badge)

	print("== Панель перестраивается только при изменениях")
	station.refresh()
	var window_before = station.window
	station.refresh()
	check(station.window == window_before, "ничего не поменялось — панель та же")
	furnace.output["Copper Ingot"] = 4
	station.refresh()
	check(station.window != window_before, "в выходе появились слитки — панель обновилась")
	check(furnace.get_badge().get("Count") == 4, "на значке — 4 готовых")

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

	print("== Stop: вход и выход не трогаются")
	station._stop()
	check(furnace.queue.is_empty() and furnace.progress == 0.0 and furnace.output.is_empty() and furnace.input.get("Raw Copper", 0) == 6 and furnace.input.get("Coal", 0) == 3, "Stop: заказы сняты, сырьё во входе как было: %s" % furnace.input)
	check(furnace.insert_item("Raw Copper", 2) == 0 and furnace.auto_recipe == "", "после Stop рука печь сама не включает")
	check(furnace.get_collectable().is_empty(), "Take сырьё входа не трогает — оно в ячейках входа")
	station.hovered_kind = "in"
	station.withdraw("Raw Copper")
	station.hovered_kind = "in"
	station.withdraw("Coal")
	check(inv.get_amount("Raw Copper") == 10 and inv.get_amount("Coal") == 5 and furnace.input.is_empty(), "щелчок по ячейкам входа вернул сырьё в карман")
	var flying: int = transfer.get_child_count()
	check(transfer._move("Inventory", "Raw Copper", 2) == 2 and furnace.input.get("Raw Copper", 0) == 2 and inv.get_amount("Raw Copper") == 8, "щелчок по руде в кармане — она во входе")
	check(transfer.get_child_count() > flying, "иконка руды полетела из кармана к печи")
	check(station.deposit("Coal") == 5 and furnace.input.get("Coal", 0) == 5 and inv.get_amount("Coal") == 0, "уголь из кармана — весь во вход")
	check(station.deposit("Wood", 1) == 0 and station.get_free_space("Wood") == 0, "не сырьё печи во вход не кладётся")
	check(furnace.put_input("Raw Iron", 1) == 1 and furnace.put_input("Wood", 1) == 0, "во вход кладётся только сырьё печи")
	furnace.take_input("Raw Iron", 1)
	station.amount = 1
	station._make()
	check(furnace.queue.size() == 1 and furnace.input.get("Raw Copper", 0) == 2 and furnace.input.get("Coal", 0) == 5 and inv.get_amount("Raw Copper") == 8, "Craft 1: сырья во входе хватает, карман не тронут, вход тратится только в конце плавки")
	station._stop()
	station.amount = 20
	station._make()
	check(furnace.queue.is_empty() and station.shake_key == "craft" and station.flash_items.has("Raw Copper"), "на 20 плавок сырья нет: Craft покачивается, ячейка меди вспыхивает: %s" % [station.flash_items])
	station._rebuild()
	check(station.shake_key == "" and station.flash_items.is_empty(), "после перестройки отклик сброшен")

	print("== Плавка тратит сырьё в конце")
	station.amount = 1
	station._make()
	var smelt_time: float = db.craftings["Copper Ingot"].get("Time", 1.0)
	Engine.time_scale = 4.0
	await create_timer(smelt_time * 0.5).timeout
	check(furnace.input.get("Raw Copper", 0) == 2 and furnace.output.is_empty() and furnace.get_progress_ratio() > 0.0, "полплавки: руда ещё во входе, прогресс идёт")
	await create_timer(smelt_time * 0.6).timeout
	Engine.time_scale = 1.0
	check(furnace.input.get("Raw Copper", 0) == 0 and furnace.input.get("Coal", 0) == 4 and furnace.output.get("Copper Ingot", 0) == 2 and furnace.queue.is_empty(), "плавка готова: из входа ушло 2 руды и уголь, в выходе 2 слитка")
	station._take()
	furnace.input["Raw Copper"] = 2

	print("== Loop и пауза")
	station._toggle_endless()
	check(furnace.auto_recipe == "Copper Ingot" and not furnace.paused, "Loop включён на выбранном рецепте")
	furnace.input["Raw Copper"] = 4
	await frames(3)
	check(furnace.has_job() and furnace.get_badge().get("State") == "working", "Loop: печь плавит то, что во входе")
	station._toggle_endless()
	await frames(2)
	var frozen: float = furnace.progress
	await frames(5)
	check(furnace.paused and furnace.auto_recipe == "Copper Ingot" and furnace.progress == frozen and not furnace.is_working, "второй щелчок — пауза: рецепт и начатая плавка на месте")
	check(furnace.get_insert_space("Raw Copper") == 0 and furnace.get_power_demand() == 0.0 and furnace.get_badge().get("State") == "paused" and furnace.get_alert() == "", "на паузе руки не носят, энергии не надо, значок паузы, не тревога")
	check(station.get_state()[0] == "Paused", "в шапке — Paused")
	station._make()
	check(furnace.auto_recipe == "Copper Ingot", "Craft Loop не выключает")
	station._toggle_endless()
	await frames(3)
	check(not furnace.paused and furnace.is_working, "третий щелчок — дальше")
	station._stop()

	print("== Рецепт меняется всегда")
	furnace.output["Copper Ingot"] = 4
	furnace.input["Raw Copper"] = 2
	station._toggle_endless()
	station._pick("Iron Ingot")
	station._toggle_endless()
	check(furnace.auto_recipe == "Iron Ingot" and furnace.output.get("Copper Ingot", 0) == 4, "Loop на железе сразу, медь осталась в выходе")
	check(station.get_input_items() == ["Raw Iron", "Coal", "Raw Copper"], "ячейки входа: сырьё рецепта, потом остаток меди: %s" % [station.get_input_items()])
	var furnace2 = put("Stone Furnace", Vector2i(38, 26))
	furnace2.auto_recipe = "Copper Ingot"
	furnace2.output["Copper Ingot"] = 2
	check(furnace2.insert_item("Raw Iron", 2) == 0 and furnace2.auto_recipe == "Copper Ingot", "рука сама рецепт не меняет, пока в печи что-то есть")
	furnace2.output.clear()
	check(furnace2.insert_item("Raw Iron", 2) == 2 and furnace2.auto_recipe == "Iron Ingot", "пустая печь сама берёт рецепт по руде")
	station._stop()
	station._take()
	for item in furnace.input.keys():
		station.hovered_kind = "in"
		station.withdraw(item)

	print("== Потолок выхода")
	furnace.input.clear()
	furnace.output.clear()
	station._pick("Copper Ingot")
	station._toggle_endless()
	furnace.output["Copper Ingot"] = furnace.OUTPUT_LIMIT
	furnace.input["Raw Copper"] = 2
	furnace.input["Coal"] = 1
	await frames(3)
	check(furnace.is_output_full() and not furnace.has_job() and station.get_state()[0] == "Output full" and furnace.get_badge().get("State") == "full", "50 слитков в выходе — печь стоит, значок «full»")
	station._take()
	await frames(3)
	check(furnace.has_job() and inv.get_amount("Copper Ingot") >= furnace.OUTPUT_LIMIT, "забрали — печь снова работает")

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
