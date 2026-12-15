extends SceneTree

# Окно машины (UI/StationWindow), макет B3: справа; слева продукты, справа способы и производство.
# Способ выбирается щелчком и остаётся, повторный щелчок снимает выбор; вход берёт только сырьё
# выбранного рецепта; сменить рецепт мешают чужое сырьё и другой продукт в выходе; новая машина
# выбирает рецепт по первому сырью; кнопок заказа, Loop, Stop и Take all нет; ингредиенты строками,
# время в постоянной колонке; перенос мышью между карманом и ячейками; генератор, ассемблер, верстак;
# мир не темнеет; окна закрывают друг друга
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

func button_texts() -> Array:
	var texts: Array = []
	for node in station.window.find_children("*", "Button", true, false):
		texts.append(node.text)
	return texts

func has_label(text: String) -> bool:
	for label: Label in station.window.find_children("*", "Label", true, false):
		if label.text == text:
			return true
	return false

func has_cell(kind: String, item: String, available: bool) -> bool:
	return station.transfer_cells.any(func(cell: Dictionary) -> bool: return cell["Kind"] == kind and cell["Item"] == item and cell["Available"] == available)

# Где в окне значок часов (колонка времени способа)
func clock_x() -> float:
	for node in station.window.find_children("*", "TextureRect", true, false):
		if node.texture == station.icons["clock"]:
			return node.global_position.x
	return -1.0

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

	print("== Бур с лентой и длинной строкой состояния")
	var site := Vector2i(36, 24)
	gm.world.deposits.set_deposit(site, "Coal Deposit")
	var drill = put("Electric Drill", site)
	put("Conveyor Belt", drill.get_chute_cell())
	await open(drill)
	await create_timer(0.15).timeout
	var drill_rect: Rect2 = station.window.get_rect()
	check(drill.get_output_belt() != null and button_texts().has("+"), "у бура есть лента и кнопки улучшения")
	check(is_equal_approx(drill_rect.end.x, station.size.x - 10.0), "окно бура отступает от правого края: %s" % drill_rect)
	var status: String = drill.get_status_text().split("\n")[-1]
	check(status.contains("belt") and has_label(status), "видна строка про ленту под жёлобом")
	for control: Control in station.window.find_children("*", "Control", true, false):
		if control is Button or control is Label:
			check(station.get_global_rect().encloses(control.get_global_rect()), "в пределах экрана — " + (control.text if control.text != "" else "крестик"))
	var initial_size: Vector2 = station.size
	station.size += Vector2(320, 100)
	await frames(2)
	check(is_equal_approx(station.window.get_rect().end.x, station.size.x - 10.0), "бур остаётся справа после изменения размера")
	station.size = initial_size
	b.dismantle(drill.get_chute_cell())
	station.refresh()
	await frames(2)
	check(not has_label(status), "после разборки ленты подсказка исчезла")
	station.close()
	b.dismantle(site)
	clear_inventory()

	print("== Печь: окно, продукты, ничего не выбрано")
	var furnace = put("Stone Furnace", Vector2i(34, 26))
	await open(furnace)
	check(station.is_open() and station.machine == furnace and station.window != null, "F по печи открыл окно")
	await frames(15)
	var rect: Rect2 = station.window.get_rect()
	check(rect.end.x <= station.size.x and rect.end.x >= station.size.x - 20.0 and rect.size.x <= station.size.x * 0.42, "окно справа, не шире 0.42 экрана: %s" % rect)
	check(station.get_products().size() >= 5 and station.get_products()[0] == "Copper Ingot", "продукты начинаются с меди: %s" % [station.get_products()])
	check(station.selected == "" and furnace.auto_recipe == "" and station.viewed_product == "Copper Ingot", "новая печь: способ не выбран, видны способы меди")
	check(station.get_methods("Copper Ingot").size() >= 2, "у меди два способа — из руды и из пыли: %s" % [station.get_methods("Copper Ingot")])
	check(has_cell("fuel", "", false), "пустая топка — силуэт огня")
	var texts: Array = button_texts()
	check(not texts.has("Loop") and not texts.has("Stop") and not texts.has("Craft") and not texts.has("Take all") and not texts.has("Max"), "нет Loop, Stop, Craft, Max и Take all: %s" % [texts])
	station._pick("Copper Ingot")
	station._rebuild()
	check(station.selected == "Copper Ingot" and furnace.auto_recipe == "Copper Ingot", "щелчок по способу выбрал рецепт, печь его держит")
	check(station.get_state()[0].begins_with("Needs "), "печь просит сырьё: %s" % station.get_state()[0])
	check(has_cell("in", "Raw Copper", false), "пустой вход — силуэт руды выбранного способа")

	print("== Топливо отдельно от сырья, вход — только сырьё способа")
	bus.add_item_to_inventory.emit("Raw Copper", 10)
	bus.add_item_to_inventory.emit("Raw Iron", 3)
	bus.add_item_to_inventory.emit("Coal", 5)
	check(station.deposit("Coal") == 5 and furnace.fuel_item == "Coal" and furnace.fuel_count == 4 and furnace.fuel_remaining > 0.0 and furnace.input.is_empty(), "уголь из кармана — в топку, один сразу горит")
	station.hovered_kind = "fuel"
	check(station.withdraw("Coal", 1) == 1 and furnace.fuel_count == 3, "запас угля в топке можно забрать обратно")
	furnace.put_fuel("Coal", 1)
	check(station.deposit("Raw Iron") == 0 and inv.get_amount("Raw Iron") == 3, "железная руда в медный способ не ложится")
	check(station.deposit("Raw Copper") == 10 and furnace.input.get("Raw Copper", 0) == 10 and inv.get_amount("Raw Copper") == 0, "медная руда из кармана — во вход")
	await frames(10)
	check(furnace.is_working and furnace.progress_recipe == "Copper Ingot" and station.get_state()[0] == "Smelting", "с рудой и углём печь плавит: %s" % station.get_state()[0])
	var badge: Dictionary = furnace.get_badge()
	check(badge.get("Item") == "Copper Ingot" and badge.get("State") == "working", "значок над печью: медный слиток, работает: %s" % badge)

	print("== Окно перестраивается только при изменениях")
	station.refresh()
	var window_before = station.window
	station.refresh()
	station.refresh()
	check(station.window == window_before, "ничего не поменялось — окно то же")
	furnace.output["Copper Ingot"] = 4
	station.refresh()
	check(station.window != window_before, "в выходе появились слитки — окно обновилось")

	print("== Выход: ячейки и перенос мышью")
	var transfer = main.get_node("UI/ItemTransfer")
	furnace.output["Tin Ingot"] = 2
	station._rebuild()
	check(has_cell("out", "Copper Ingot", true) and has_cell("out", "Tin Ingot", true), "в выходе ячейки меди и чужого олова")
	check(transfer._get_window() == station, "окно машины — окно для переноса мышью")
	station.hovered_kind = "out"
	check(station.withdraw("Tin Ingot") == 2 and not furnace.output.has("Tin Ingot") and furnace.output.get("Copper Ingot", 0) == 4 and inv.get_amount("Tin Ingot") == 2, "щелчок по ячейке выхода забрал только олово")
	check(station.withdraw("Copper Ingot") == 4 and furnace.output.is_empty() and inv.get_amount("Copper Ingot") == 4, "щелчок по меди забрал слитки")

	print("== Печь без руды не плавит")
	furnace.input.clear()
	furnace.progress = 0.0
	furnace.progress_recipe = ""
	Engine.time_scale = 4.0
	await create_timer(1.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.is_empty() and not furnace.is_working, "вход пуст — печь стоит")

	print("== Один уголь дожигает две плавки")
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
	check(has_cell("fuel", "", false), "горящий уголь не остаётся иконкой в топке")
	furnace.input["Raw Copper"] = 2
	Engine.time_scale = 8.0
	await create_timer(21.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.get("Copper Ingot", 0) == 2 and furnace.input.is_empty(), "20 секунд одного угля хватает ровно на две плавки по 10: %s" % [furnace.output])

	print("== Сменить способ мешают чужое сырьё и другой продукт")
	furnace.output["Copper Ingot"] = 4
	furnace.input["Raw Copper"] = 2
	station._view("Iron Ingot")
	station._rebuild()
	check(station.selected == "Copper Ingot" and station.viewed_product == "Iron Ingot" and furnace.auto_recipe == "Copper Ingot", "щелчок по продукту только показывает его способы")
	station._press(station._pick.bind("Iron Ingot"), "method:Iron Ingot")
	check(station.selected == "Copper Ingot" and furnace.auto_recipe == "Copper Ingot", "во входе медная руда, в выходе медь — способ не сменить")
	station.hovered_kind = "in"
	station.withdraw("Raw Copper")
	station.hovered_kind = "out"
	station.withdraw("Copper Ingot")
	check(furnace.input.is_empty() and furnace.output.is_empty(), "остатки забраны")
	furnace.progress = 0.0
	station._pick("Iron Ingot")
	station._rebuild()
	check(furnace.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot", "печь пуста — способ сменился")
	check(has_cell("in", "Raw Iron", false) and not has_cell("in", "Raw Copper", false), "ячейка входа — руда нового способа")

	print("== Повторный щелчок по выбранному способу снимает выбор")
	station._pick("Iron Ingot")
	station._rebuild()
	check(furnace.auto_recipe == "" and station.selected == "" and not furnace.auto_pick and station.viewed_product == "Iron Ingot", "выбор снят — печь стоит, видны способы железа")
	check(furnace.put_input("Raw Iron", 2) == 0 and furnace.put_input("Raw Copper", 2) == 0, "без выбранного способа руда не принимается")
	station.refresh()
	check(station.selected == "" and furnace.auto_recipe == "", "обновление окна не выбирает способ само")
	station._pick("Iron Ingot")
	check(furnace.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot", "щелчок снова выбрал способ")

	print("== Потолок выхода")
	station._pick("Copper Ingot")
	furnace.output["Copper Ingot"] = furnace.OUTPUT_LIMIT
	furnace.input["Raw Copper"] = 2
	furnace.fuel_item = "Coal"
	furnace.fuel_count = 5
	await frames(5)
	check(furnace._is_output_full("Copper Ingot") and not furnace.is_working and station.get_state()[0] == "Output full", "50 слитков в выходе — печь стоит")
	station.hovered_kind = "out"
	station.withdraw("Copper Ingot")
	await frames(10)
	check(furnace.is_working or furnace.output.get("Copper Ingot", 0) > 0, "забрали — печь снова плавит")

	print("== Новая печь выбирает способ по первой руде")
	var fresh = put("Stone Furnace", Vector2i(38, 26))
	await open(fresh)
	bus.add_item_to_inventory.emit("Raw Iron", 3)
	check(station.deposit("Raw Iron", 3) == 3 and fresh.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot" and station.viewed_product == "Iron Ingot", "руда легла, способ выбран по ней")

	print("== Генератор: топливо — способы энергии")
	var generator = put("Burner Generator", Vector2i(34, 30))
	await open(generator)
	check(station.get_products() == [station.POWER] and station.get_product_name(station.POWER) == "Power", "у генератора один продукт — энергия")
	check(station.get_methods(station.POWER).has("Burn Wood") and station.get_methods(station.POWER).has("Burn Coal"), "способы — дерево и уголь")
	station._pick("Burn Wood")
	bus.add_item_to_inventory.emit("Wood", 4)
	bus.add_item_to_inventory.emit("Coal", 2)
	check(station.deposit("Wood") == 4 and generator.input.get("Wood", 0) == 4, "дрова легли во вход")
	check(station.deposit("Coal") == 0, "уголь в способ дерева не ложится")
	check(generator.get_power_supply() > 0.0, "генератор с дровами даёт энергию")

	print("== Ассемблер: ингредиенты строками, время на месте, прокрутка списка")
	bus.add_item_to_inventory.emit("Iron Gear", 1) # открывает мотор
	var assembler = put("Assembler", Vector2i(38, 30))
	await open(assembler)
	station._view("Copper Wire")
	station._rebuild()
	await frames(2)
	var one_ingredient_x: float = clock_x()
	station._view("Motor")
	station._rebuild()
	await frames(2)
	var three_ingredients_x: float = clock_x()
	check(one_ingredient_x > 0.0 and is_equal_approx(one_ingredient_x, three_ingredients_x), "время стоит на одном месте при 1 и 3 ингредиентах: %s и %s" % [one_ingredient_x, three_ingredients_x])
	var names: Array = []
	for node in station.window.find_children("*", "Label", true, false):
		names.append(node.text)
	check(names.has("Copper Wire") and names.has("Iron Ingot") and names.has("Iron Gear") and names.has("×4"), "у мотора каждый ингредиент со своим названием: %s" % [names])
	station.close()
	# Продуктов больше, чем строк в списке, — список прокручивается
	var extra: Array = []
	for item in db.items:
		if extra.size() >= 12:
			break
		if not db.items[item].has("Stage") and db.items[item].get("Type", "") != "Building":
			extra.append(item)
	for n in extra.size():
		db.craftings["Test Part %d" % n] = {Station = "Hand", Ingredients = {"Stone": 1}, Result = extra[n]}
	await open(assembler)
	await frames(3)
	check(station.get_products().size() > station.LIST_VISIBLE, "продуктов больше %d: %d" % [station.LIST_VISIBLE, station.get_products().size()])
	var bar: VScrollBar = station.list_scroll.get_v_scroll_bar()
	check(bar.max_value > station.list_scroll.size.y + 1.0, "список прокручивается: %s > %s" % [bar.max_value, station.list_scroll.size.y])
	station.close()
	for n in extra.size():
		db.craftings.erase("Test Part %d" % n)

	print("== Верстак: выбрал способ, положил — делает сам")
	var bench = put("Workbench", Vector2i(30, 26))
	await open(bench)
	check(station.machine == bench and station.selected == "", "окно верстака, способ не выбран")
	station._pick("Workbench Iron Gear")
	bus.add_item_to_inventory.emit("Iron Ingot", 6)
	check(station.deposit("Iron Ingot") == 6 and bench.input.get("Iron Ingot", 0) == 6 and inv.get_amount("Iron Ingot") == 0, "железо легло во вход верстака")
	check(bench.get_insert_space("Iron Ingot") == 0, "руки в верстак не кладут")
	Engine.time_scale = 4.0
	await create_timer(9.0).timeout
	Engine.time_scale = 1.0
	check(bench.output.get("Iron Gear", 0) == 3 and bench.input.is_empty(), "верстак сам сделал 3 шестерни: %s" % bench.output)

	print("== Окно лёгкое: мир не темнеет, значки рисуются")
	var dim = main.get_node("UI/WindowDim")
	await frames(20)
	check(station.is_open() and not dim.visible, "окно машины мир не затемняет")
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
