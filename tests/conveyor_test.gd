extends SceneTree

# Ленты на клетке 16: бур выдаёт руду только из жёлоба, остальные машины с лентами не связаны —
# их загружают и разгружают руки. Шлюзы, по предмету на ленте, боковая подача, протяжка, сохранение
var main: Node
var gm
var bus
var b
var db
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_conveyor.sav"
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

func put(item: String, cell: Vector2i, direction: Vector2i = Vector2i.RIGHT):
	bus.add_item_to_inventory.emit(item, 1)
	b.build_direction = direction
	b.place(item, cell)
	return b.get_building(cell)

# Ленты от клетки from по направлению, count штук
func line(from: Vector2i, direction: Vector2i, count: int) -> Array:
	var belts: Array = []
	for n in count:
		belts.append(put("Conveyor Belt", from + direction * n, direction))
	return belts

# Подкладывать предметы на ленту, пока не войдут все
func feed(belt, item: String, amount: int) -> void:
	var left: int = amount
	while left > 0:
		left -= belt.insert_item(item, 1)
		await physics_frame

func step_belts() -> void:
	var conveyor = load("res://Entities/Buildings/conveyor.gd")
	conveyor._resolve_step(conveyor.resolved_step + 1)

func test_full_warehouse() -> void:
	print("== Три заполненные линии на последнее место склада")
	var warehouse = put("Warehouse", Vector2i(31, 28))
	var first := line(Vector2i(29, 28), Vector2i.RIGHT, 2)
	var second := line(Vector2i(29, 29), Vector2i.RIGHT, 2)
	var copper := line(Vector2i(29, 30), Vector2i.RIGHT, 2)
	warehouse.add("Coal", warehouse.capacity - 1)
	for belt in first + second:
		belt.insert_item("Coal", 1)
	for belt in copper:
		belt.insert_item("Raw Copper", 1)
	step_belts()
	check(warehouse.get_stock("Coal") == warehouse.capacity and first[0].items.is_empty() and first[1].items.size() == 1, "первый груз принят, очередь продвинулась без пробела")
	for belt in second + copper:
		check(belt.items.size() == 1, "занятую клетку %s не освободили под следующий груз" % belt.cell)
	warehouse.remove("Coal", 5)
	step_belts()
	check(warehouse.get_total_amount() == warehouse.capacity - 2, "при достаточном месте прошли три груза за шаг")
	step_belts()
	check(warehouse.get_stock("Coal") == warehouse.capacity - 2 and warehouse.get_stock("Raw Copper") == 2, "после разгрузки сохранились все четыре угля и обе руды")

	print("== Одно место под новый вид товара")
	warehouse.max_types = 3
	warehouse.remove("Coal", 10)
	first[1].insert_item("Stone", 1)
	second[1].insert_item("Wood", 1)
	second[0].insert_item("Wood", 1)
	copper[1].insert_item("Raw Copper", 1)
	step_belts()
	check(warehouse.get_stock("Stone") == 1 and warehouse.get_stock("Raw Copper") == 3, "новый и уже известный типы приняты за один шаг")
	check(warehouse.get_stock("Wood") == 0 and second[0].items.size() == 1 and second[1].items.size() == 1, "для второго нового типа места нет, вся линия ждёт")

	print("== Лишний груз старого сохранения")
	var middle = first[0]
	var tail = put("Conveyor Belt", Vector2i(28, 28))
	middle.load_save_data({Items = ["Coal", "Raw Copper"], FromDrill = true})
	for i in 2:
		middle.load_save_data(middle.get_save_data())
	var saved: Dictionary = middle.get_save_data()
	check(middle.items.size() == 1 and saved.Items == ["Coal", "Raw Copper"] and saved.FromDrill, "повторное сохранение оставляет один видимый груз и сохраняет оба")
	tail.insert_item("Stone", 1)
	step_belts()
	check(middle.get_contents() == {"Raw Copper": 1} and not middle.get_save_data().FromDrill and tail.get_stock("Stone") == 1, "второй груз занимает место первого раньше следующей ленты")
	step_belts()
	check(middle.get_contents() == {"Stone": 1} and first[1].get_stock("Raw Copper") == 1, "линия снова движется без пробела")
	step_belts()
	check(warehouse.get_stock("Raw Copper") == 4 and warehouse.get_stock("Coal") == warehouse.capacity - 11, "оба старых груза выгружены ровно раз")
	step_belts()
	var head = first[1]
	head.load_save_data({Items = ["Coal", "Coal", "Raw Copper"]})
	check(head.extract_item("Coal", 1) == 1 and head.get_contents() == {"Coal": 1, "Raw Copper": 1}, "рука забирает только один предмет")
	var coal: int = gm.player.inventory.get_amount("Coal")
	var ore: int = gm.player.inventory.get_amount("Raw Copper")
	b.dismantle(head.cell)
	check(gm.player.inventory.get_amount("Coal") == coal + 1 and gm.player.inventory.get_amount("Raw Copper") == ore + 1, "разборка возвращает оба оставшихся предмета ровно раз")

func test_terminal_inputs() -> void:
	print("== Независимые лимиты терминала")
	var terminal = put("Planetary Terminal", Vector2i(33, 20))
	terminal.insert_item("Motor", terminal.get_insert_space("Motor") - 1)
	var left := line(Vector2i(33, 24), Vector2i.UP, 2)
	var right := line(Vector2i(34, 24), Vector2i.UP, 2)
	var circuit = put("Conveyor Belt", Vector2i(35, 23), Vector2i.UP)
	for belt in left + right:
		belt.insert_item("Motor", 1)
	circuit.insert_item("Circuit", 1)
	step_belts()
	check(terminal.get_insert_space("Motor") == 0 and terminal.get_stock("Circuit") == 1, "последний мотор и схема поступили одновременно")
	check(left[0].items.is_empty() and left[1].items.size() == 1 and right[0].items.size() == 1 and right[1].items.size() == 1, "терминал освободил только одну очередь моторов")

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	# Медная залежь под бур
	gm.world.deposits.set_deposit(Vector2i(30, 24), "Copper Deposit")
	gm.world.deposits.set_deposit(Vector2i(31, 25), "Copper Deposit")
	await frames(2)

	print("== Бур -> жёлоб -> лента -> рука -> электропечь -> рука -> лента -> ящик")
	var generator = put("Burner Generator", Vector2i(42, 20))
	generator.put_input("Coal", 20)
	generator.enqueue("Burn Coal", 20)
	var drill = put("Electric Drill", Vector2i(30, 24))
	var drill_side_belt = put("Conveyor Belt", Vector2i(32, 24))
	var belts_in: Array = line(Vector2i(31, 26), Vector2i.RIGHT, 4)
	put("Robot Arm", Vector2i(35, 26))
	var furnace = put("Electric Furnace", Vector2i(36, 25))
	put("Robot Arm", Vector2i(38, 26))
	var belts_out: Array = line(Vector2i(39, 26), Vector2i.RIGHT, 2)
	var crate = put("Storage Crate", Vector2i(41, 25))
	check(drill != null and furnace != null and crate != null, "всё поставлено")
	check(drill.size == Vector2i(2, 2) and b.get_building(Vector2i(31, 25)) == drill, "бур занимает клетки 2x2")
	check(drill.get_ore() == "Raw Copper" and drill.has_job(), "бур добывает медь с двух клеток под основанием")
	check(drill.get_chute_cell() == Vector2i(31, 26) and drill.get_output_belt() == belts_in[0], "жёлоб — под правой нижней клеткой бура")
	check(furnace.auto_recipe == "", "рецепт печи не выбран")
	await frames(2)
	check(belts_in[0].edges == 0 and belts_in[3].edges == 0 and belts_out[1].edges == 1, "стыки только у ящика: %d %d %d" % [belts_in[0].edges, belts_in[3].edges, belts_out[1].edges])
	await wait_game(24.0)
	print("  печь: ", furnace.get_status_text().replace("\n", " | "))
	print("  ящик: ", crate.get_items())
	check(furnace.auto_recipe != "" and db.craftings[furnace.auto_recipe]["Ingredients"].has("Raw Copper"), "печь сама выбрала рецепт по сырью: %s" % furnace.auto_recipe)
	var ingot: String = db.get_recipe_result(furnace.auto_recipe)
	check(crate.get_items().get(ingot, 0) > 0, "слитки доехали до ящика: %s" % crate.get_items())
	check(drill_side_belt.items.is_empty(), "лента сбоку от бура руды не получила")
	check(drill.get_status_text().contains("Drops ore onto the belt under its chute"), "бур: руда падает на ленту под жёлобом")

	print("== Отражённый бур: жёлоб слева")
	gm.world.deposits.set_deposit(Vector2i(26, 29), "Copper Deposit")
	b.build_mirrored = true
	var mirrored_drill = put("Electric Drill", Vector2i(26, 29))
	b.build_mirrored = false
	var left_belt = put("Conveyor Belt", Vector2i(26, 31), Vector2i.LEFT)
	var right_belt = put("Conveyor Belt", Vector2i(27, 31))
	check(mirrored_drill.mirrored and mirrored_drill.sprite.flip_h and mirrored_drill.get_chute_cell() == Vector2i(26, 31), "бур отражён, жёлоб под левой клеткой")
	await wait_game(8.0)
	check(not left_belt.items.is_empty() and right_belt.items.is_empty(), "руда падает только на ленту под жёлобом: %d слева, %d справа" % [left_belt.items.size(), right_belt.items.size()])
	mirrored_drill.set_mirrored(false)
	check(not mirrored_drill.sprite.flip_h and mirrored_drill.get_output_belt() == right_belt, "R на поставленном буре отражает его обратно")
	mirrored_drill.set_mirrored(true)

	print("== Каменная печь лентами не связана: руду и уголь носят руки")
	# Лента прямо в печь: печь с неё ничего не берёт
	var dead_belt = put("Conveyor Belt", Vector2i(35, 33))
	var ore_belt = put("Conveyor Belt", Vector2i(34, 32))
	put("Robot Arm", Vector2i(35, 32))
	# Уголь — по ленте из трёх клеток, рука снизу кладёт его в печь
	var coal_line: Array = line(Vector2i(37, 37), Vector2i.UP, 3)
	var coal_belt = coal_line[0]
	put("Robot Arm", Vector2i(37, 34), Vector2i.UP)
	var stone = put("Stone Furnace", Vector2i(36, 32))
	put("Robot Arm", Vector2i(38, 32))
	# Лента от печи — пустая: печь на ленты ничего не отдаёт
	var away_belt = put("Conveyor Belt", Vector2i(38, 33))
	var stone_crate = put("Storage Crate", Vector2i(39, 32))
	# Лента вдоль печи (сверху, едет вправо) с ней не связана
	var passing = put("Conveyor Belt", Vector2i(36, 31))
	dead_belt.insert_item("Raw Copper", 1)
	await wait_game(1.5)
	check(dead_belt.items.size() == 1 and stone.input.is_empty() and stone.auto_recipe == "" and dead_belt.edges == 0, "лента в печь стоит с рудой: печь с лент не берёт")
	# Сначала уголь: рука кладёт его в топку, но без руды печь не горит
	await feed(coal_belt, "Coal", 3)
	await wait_game(1.5)
	check(stone.auto_recipe == "" and stone.input.is_empty() and is_equal_approx(stone.fuel_remaining, db.items["Coal"]["Fuel_Time"]), "уголь без руды лёг в топку и не горит")
	await feed(ore_belt, "Raw Copper", 6)
	# Ждём шесть слитков в ящике: шесть плавок по времени рецепта, с большим запасом на ленты и нагрузку
	var waited: float = 0.0
	while stone_crate.get_items().get("Copper Ingot", 0) < 6 and waited < 3.0 * 6.0 * db.craftings["Copper Ingot"]["Time"]:
		await wait_game(1.0)
		waited += 1.0
	print("  печь: ", stone.get_status_text().replace("\n", " | "))
	check(stone.input.is_empty() and stone.auto_recipe == "Copper Ingot", "руда переплавлена, рецепт меди остался выбранным: %s" % stone.auto_recipe)
	check(stone_crate.get_items().get("Copper Ingot", 0) == 6, "6 слитков в ящике: %s" % stone_crate.get_items())
	check(passing.items.is_empty() and away_belt.items.is_empty() and away_belt.edges & 2 == 0, "ленты вдоль печи и от печи слитков не получили")

	print("== Ящик сам ничего не выдаёт")
	var from_crate = put("Conveyor Belt", Vector2i(41, 33))
	await wait_game(1.0)
	check(from_crate.items.is_empty() and from_crate.edges == 0, "лента от ящика пустая: ящик не машина")

	print("== Дробилка лентам ничего не отдаёт")
	var crusher = put("Crusher", Vector2i(28, 34))
	var up_belt = put("Conveyor Belt", Vector2i(28, 33), Vector2i.UP)
	var crusher_belt = put("Conveyor Belt", Vector2i(30, 35))
	crusher.output["Crushed Copper"] = 2
	await wait_game(0.5)
	check(up_belt.items.is_empty() and crusher_belt.items.is_empty() and crusher.output.get("Crushed Copper", 0) == 2, "продукция осталась в дробилке")

	print("== По предмету на ленте")
	var pair: Array = line(Vector2i(30, 21), Vector2i.RIGHT, 2)
	for n in 12:
		pair[0].insert_item("Coal", 1)
		await wait_game(0.2)
	await wait_game(1.0)
	check(pair[0].items.size() == 1 and pair[1].items.size() == 1, "на двух лентах подряд 2 предмета: %d + %d" % [pair[0].items.size(), pair[1].items.size()])
	check(pair[1].items[0]["From"] == Vector2.ZERO, "предмет стоит в середине последней ленты")
	b.dismantle(Vector2i(30, 21))
	b.dismantle(Vector2i(31, 21))

	print("== Боковая подача кладёт в середину ленты")
	var column: Array = line(Vector2i(44, 26), Vector2i.DOWN, 3)
	var main_mid = column[1]
	var side_belt = put("Conveyor Belt", Vector2i(43, 27))
	await frames(2)
	check(main_mid.bend == 0, "лента с подачей сзади и сбоку — прямая")
	side_belt.insert_item("Stone", 1)
	for i in 120:
		await physics_frame
		if not main_mid.items.is_empty():
			break
	check(not main_mid.items.is_empty() and main_mid.items[0]["From"] == Vector2(-16, 0), "предмет сбоку въезжает в середину ленты сбоку: %s" % [main_mid.items])
	await wait_game(0.3)
	check(not column[2].items.is_empty() or (not main_mid.items.is_empty() and main_mid.items[0]["From"] == Vector2.ZERO), "и дальше едет по ленте")

	print("== Протяжка поворачивает ленту")
	# Запас лент: когда предмет в руке кончается, режим стройки сбрасывает протяжку
	bus.add_item_to_inventory.emit("Conveyor Belt", 10)
	b.is_dragging = true
	b.last_placed_cell = Vector2i.MAX
	var first = put("Conveyor Belt", Vector2i(42, 36))
	b.is_dragging = true
	var second = put("Conveyor Belt", Vector2i(43, 36))
	b.is_dragging = true
	var third = put("Conveyor Belt", Vector2i(43, 37))
	b.is_dragging = false
	await frames(2)
	check(first.direction == Vector2i.RIGHT and second.direction == Vector2i.DOWN and third.direction == Vector2i.DOWN, "лента повернула за протяжкой: %s %s %s" % [first.direction, second.direction, third.direction])
	check(second.bend != 0 and first.bend == 0 and third.bend == 0, "на углу лента рисуется поворотом")
	third.rotate_clockwise()
	check(third.direction == Vector2i.LEFT, "R поворачивает ленту по часовой")
	check(not second.accepts_items_from(Vector2i.DOWN) and second.accepts_items_from(Vector2i.LEFT), "лента не берёт спереди, берёт сзади")

	print("== Конвейер с предметами: разборка и сохранение")
	# Уголь — на последнюю ленту: дальше ехать некуда, и пока ждём кадры, общий шаг лент его не увезёт
	third.insert_item("Coal", 1)
	var saved: Array = b.get_save_data()
	for building in b.get_placed_buildings():
		building.free()
	b.buildings.clear()
	b.load_save_data(saved)
	await frames(2)
	var loaded_third = b.get_building(Vector2i(43, 37))
	check(loaded_third != null and "items" in loaded_third and loaded_third.direction == Vector2i.LEFT and loaded_third.items.size() == 1, "повёрнутая лента, её направление и уголь на ней сохранились")
	check(b.get_building(Vector2i(42, 36)).direction == Vector2i.RIGHT, "первая лента и её направление сохранились")
	check(b.get_building(Vector2i(37, 33)) == b.get_building(Vector2i(36, 32)) and b.get_building(Vector2i(37, 33)).auto_recipe == "Copper Ingot", "рецепт печи сохранился, печь занимает 2x2")
	check(b.get_building(Vector2i(27, 30)).mirrored and b.get_building(Vector2i(27, 30)).sprite.flip_h, "отражённый бур сохранился отражённым")
	var coal_before: int = gm.player.inventory.get_amount("Coal")
	b.dismantle(Vector2i(43, 37))
	check(gm.player.inventory.get_amount("Coal") == coal_before + 1, "уголь с разобранной ленты вернулся в инвентарь")
	for item in gm.player.inventory.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, gm.player.inventory.get_amount(item))
	b.dismantle(Vector2i(31, 25))
	check(b.get_building(Vector2i(30, 24)) == null and gm.world.deposits.get_drop(Vector2i(31, 25)) == "Raw Copper", "бур разобран за любую клетку, медь под ним осталась")
	check(not db.items.has("Servo"), "Servo больше нет")

	test_full_warehouse()
	test_terminal_inputs()
	print("FAILURES: ", failures)
	quit(failures)
