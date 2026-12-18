extends SceneTree

# Руки на клетке 16: берут сзади, кладут вперёд, только то, что цель примет; Keep amount; энергия;
# ждут с предметом над полной лентой; захват над серединой ленты; окно; сохранение
var main: Node
var gm
var bus
var b
var db
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_arm.sav"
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

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	gm.player.global_position = Vector2(37, 27) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	await frames(2)
	check(db.items.has("Robot Arm") and not db.craftings.has("Robot Arm") and not db.get_build_cost("Robot Arm").is_empty(), "рука есть в предметах, покупается в меню построек, рецепта нет")

	print("== Без энергии рука стоит")
	var from_crate = put("Storage Crate", Vector2i(30, 20))
	var keep_arm = put("Robot Arm", Vector2i(32, 20))
	var to_crate = put("Storage Crate", Vector2i(33, 20))
	from_crate.add("Coal", 30)
	await wait_game(1.5)
	check(to_crate.get_items().is_empty() and keep_arm.held == "", "генератора нет — рука ничего не взяла")
	check(keep_arm.get_status_text().contains("No power"), "в состоянии: No power")
	var generator = put("Burner Generator", Vector2i(44, 34))
	generator.put_input("Coal", 50)
	generator.enqueue("Burn Coal", 50)

	print("== Keep amount в ящике")
	keep_arm.set_keep_amount(5)
	await wait_game(12.0)
	check(to_crate.get_items().get("Coal", 0) == 5, "в ящике ровно 5 угля: %s" % to_crate.get_items())
	to_crate.remove("Coal", 3)
	await wait_game(6.0)
	check(to_crate.get_items().get("Coal", 0) == 5, "забрали 3 — рука долила до 5: %s" % to_crate.get_items())
	check(keep_arm.get_power_demand() == 0.0, "стоящая рука энергию не тратит")

	print("== Ящик -> рука -> каменная печь -> рука -> ящик")
	var ore_crate = put("Storage Crate", Vector2i(30, 24))
	var furnace_arm = put("Robot Arm", Vector2i(32, 24))
	var stone = put("Stone Furnace", Vector2i(33, 24))
	put("Robot Arm", Vector2i(35, 24))
	var ingots_crate = put("Storage Crate", Vector2i(36, 24))
	ore_crate.add("Raw Copper", 6)
	ore_crate.add("Coal", 10)
	var max_ore: int = 0
	var max_coal: int = 0
	# Шесть плавок по времени рецепта и запас на руки
	for n in ceili((6.0 * db.craftings["Copper Ingot"]["Time"] + 10.0) / 0.5):
		await wait_game(0.5)
		max_ore = maxi(max_ore, stone.input.get("Raw Copper", 0))
		max_coal = maxi(max_coal, stone.input.get("Coal", 0))
	print("  печь: ", stone.get_status_text().replace("\n", " | "))
	check(ingots_crate.get_items().get("Copper Ingot", 0) == 6, "6 слитков в ящике: %s" % ingots_crate.get_items())
	check(max_ore <= 6 and max_coal == 0, "руда — во вход, уголь — в топку, а не во вход: руды до %d, угля во входе %d" % [max_ore, max_coal])
	check(ore_crate.get_items().get("Coal", 0) + stone.fuel_count + (1 if furnace_arm.held == "Coal" else 0) == 10 - ceili(6.0 * db.craftings["Copper Ingot"]["Time"] / db.items["Coal"]["Fuel_Time"]), "угля сожжено ровно на 3 плавки, остальное в ящике и буфере: %s" % ore_crate.get_items())

	print("== Из смешанного ящика рука берёт только нужное")
	# Печь держит рецепт меди: железо из того же ящика рука не берёт
	ore_crate.add("Raw Copper", 2)
	await wait_game(3.0)
	ore_crate.add("Raw Iron", 5)
	await wait_game(4.0)
	check(ore_crate.get_items().get("Raw Iron", 0) == 5 and stone.auto_recipe == "Copper Ingot", "железо не взято, пока печь плавит медь: %s, %s" % [ore_crate.get_items(), stone.auto_recipe])
	check(ore_crate.get_items().get("Raw Copper", 0) == 0, "медь взята")

	print("== Рука забирает готовое из машины и выгружает ящик на ленту")
	var crusher = put("Crusher", Vector2i(30, 28))
	var take_arm = put("Robot Arm", Vector2i(32, 28))
	var dust_crate = put("Storage Crate", Vector2i(33, 28))
	crusher.output["Crushed Copper"] = 3
	var source_crate = put("Storage Crate", Vector2i(36, 28))
	put("Robot Arm", Vector2i(38, 28))
	put("Conveyor Belt", Vector2i(39, 28))
	put("Conveyor Belt", Vector2i(40, 28))
	var end_crate = put("Storage Crate", Vector2i(41, 28))
	source_crate.add("Wood", 4)
	await wait_game(8.0)
	check(dust_crate.get_items().get("Crushed Copper", 0) == 3 and crusher.output.is_empty(), "пыль из дробилки в ящике: %s" % dust_crate.get_items())
	check(end_crate.get_items().get("Wood", 0) == 4, "ящик выгружен на ленту: %s" % end_crate.get_items())
	check(take_arm.held == "", "рука пустая")

	print("== Рука в машину считается подачей")
	var feed_furnace = put("Electric Furnace", Vector2i(40, 20))
	feed_furnace.auto_recipe = db.craftings.keys().filter(func(r): return db.craftings[r]["Station"] == "Electric Furnace")[0]
	check(feed_furnace.get_status_text().contains("no arm"), "у печи без руки подсказка, что сырьё никто не носит")
	put("Robot Arm", Vector2i(39, 20))
	check(not feed_furnace.get_status_text().contains("no arm"), "у печи с рукой подсказки нет")

	print("== Рука ждёт с предметом над полной лентой и кладёт в первый же пробел")
	var loop: Array = [put("Conveyor Belt", Vector2i(30, 32)), put("Conveyor Belt", Vector2i(31, 32), Vector2i.DOWN), put("Conveyor Belt", Vector2i(31, 33), Vector2i.LEFT), put("Conveyor Belt", Vector2i(30, 33), Vector2i.UP)]
	var loop_arm = put("Robot Arm", Vector2i(32, 32), Vector2i.LEFT)
	var stone_crate = put("Storage Crate", Vector2i(33, 32))
	await frames(3)
	Engine.time_scale = 4.0
	for n in 12:
		for belt in loop:
			belt.insert_item("Coal", 1)
		await create_timer(0.25).timeout
	Engine.time_scale = 1.0
	stone_crate.add("Stone", 5)
	await wait_game(2.0)
	var loop_items: Array = []
	for belt in loop:
		for entry in belt.items:
			loop_items.append(entry["Item"])
	check(loop_items.size() == 4 and not loop_items.has("Stone"), "кольцо полное, камня на нём нет: %s" % [loop_items])
	check(loop_arm.held == "Stone" and loop_arm.swing == 1.0, "рука уже держит камень над лентой: %s, взмах %.2f" % [loop_arm.held, loop_arm.swing])
	loop[0].items.pop_back()
	# Пробел обходит кольцо 2x2 (4 места) за секунду — рука кладёт камень с первого прохода
	await wait_game(1.25)
	loop_items.clear()
	for belt in loop:
		for entry in belt.items:
			loop_items.append(entry["Item"])
	check(loop_items.size() == 4 and loop_items.has("Stone"), "пробел заполнен камнем за один круг: %s" % [loop_items])

	print("== Захват над серединой ленты: кладёт в середину, берёт оттуда же")
	var under_belt = put("Conveyor Belt", Vector2i(42, 22))
	check(under_belt.receive_from("Stone", Vector2i.LEFT) and under_belt.items.size() == 1 and under_belt.items[0]["From"] == Vector2.ZERO, "рука сзади кладёт предмет в середину ленты: %s" % [under_belt.items])
	check(not under_belt.receive_from("Coal", Vector2i.UP), "на занятую ленту второй предмет не кладётся")
	under_belt.items.clear()
	put("Robot Arm", Vector2i(42, 23), Vector2i.DOWN)
	var under_crate = put("Storage Crate", Vector2i(42, 24))
	under_belt.items.append(under_belt._new_item("Coal", Vector2.ZERO))
	await wait_game(1.5)
	check(under_crate.get_items().get("Coal", 0) == 1 and under_belt.items.is_empty(), "рука сняла предмет с середины ленты: %s" % under_crate.get_items())

	print("== R, окно, сохранение, разборка")
	keep_arm.rotate_clockwise()
	check(keep_arm.direction == Vector2i.DOWN, "R поворачивает руку")
	var ghost: Texture2D = keep_arm.get_ghost_texture(Vector2i.DOWN)
	check(ghost.get_size() == Vector2(48, 48) and ghost.get_image().get_pixel(24, 24).a > 0.0, "призрак руки: основание и рука в кадре 48x48")
	keep_arm.rotate_clockwise()
	keep_arm.rotate_clockwise()
	keep_arm.rotate_clockwise()
	gm.player.global_position = keep_arm.global_position + Vector2(0, 20)
	await frames(2)
	keep_arm.interact()
	await frames(2)
	var panel = gm.robot_arm_panel
	check(panel.visible and panel.arm == keep_arm, "F открывает окно руки")
	panel._change(10)
	check(keep_arm.keep_amount == 15, "+10 в окне: %d" % keep_arm.keep_amount)
	panel._change(-100)
	check(keep_arm.keep_amount == 0, "ниже нуля не опускается")
	panel.amount_edit.grab_focus()
	panel.amount_edit.text = "1234567890123456789012345"
	panel._refresh()
	check(panel.amount_edit.has_focus() and panel.amount_edit.text.length() == 25, "обновление не прерывает ввод")
	panel.amount_edit.release_focus()
	check(keep_arm.keep_amount == keep_arm.MAX_KEEP and panel.amount_edit.text == str(keep_arm.MAX_KEEP), "верхняя граница при выходе из поля")
	panel.amount_edit.text = "42x"
	panel._apply_text()
	check(panel.amount_edit.text == str(keep_arm.MAX_KEEP), "неверный ввод отменён")
	panel.amount_edit.text = "-1"
	panel._apply_text()
	check(keep_arm.keep_amount == 0, "отрицательный ввод сбрасывает лимит")
	panel.amount_edit.text = "20"
	panel._apply_text()
	check(keep_arm.keep_amount == 20 and panel.amount_edit.text == "20", "число вписано в поле")
	panel.header.get_node("Close").pressed.emit()
	check(not panel.visible and not panel.amount_edit.has_focus(), "крестик закрыл окно и снял фокус")
	keep_arm.held = "Coal"
	var saved: Dictionary = keep_arm.get_save_data()
	var copy = load(db.items["Robot Arm"]["Scene"]).instantiate()
	copy.load_save_data(saved)
	check(copy.direction == Vector2i.RIGHT and copy.held == "Coal" and copy.keep_amount == 20, "направление, предмет в руке и Keep amount сохраняются")
	copy.free()
	var coal_before: int = gm.player.inventory.get_amount("Coal")
	b.dismantle(Vector2i(32, 20))
	check(gm.player.inventory.get_amount("Coal") == coal_before + 1, "уголь из руки вернулся при разборке")

	print("== Ящик под генератором: рука пополняет запас после сгорания угля")
	generator.stop()
	generator.take_input("Coal", generator.get_stock("Coal"))
	generator.select_recipe("Burn Coal")
	generator.put_input("Coal", 2)
	var fuel_crate = put("Storage Crate", Vector2i(44, 37))
	var fuel_arm = put("Robot Arm", Vector2i(45, 36), Vector2i.UP)
	fuel_crate.add("Coal", 8)
	gm.world.deposits.set_deposit(Vector2i(40, 34), "Coal Deposit")
	put("Electric Drill", Vector2i(40, 34))
	await wait_game(1.5)
	check(generator.progress > 0.0 and fuel_crate.get_stock("Coal") == 8 and fuel_arm.held == "", "при двух углях в работающем генераторе рука ждёт")
	generator.progress = db.craftings["Burn Coal"]["Time"] - 0.1
	await wait_game(2.0)
	check(generator.get_stock("Coal") == 2 and fuel_crate.get_stock("Coal") == 7 and fuel_arm.held == "", "один уголь сгорел — рука из ящика пополнила запас до двух")

	print("FAILURES: ", failures)
	quit(failures)
