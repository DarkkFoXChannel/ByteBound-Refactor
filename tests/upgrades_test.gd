extends SceneTree

# Улучшения машин (Motor, Heating Coil, Bellows) и вход/выход машин без Servo
var main: Node
var gm
var bus
var db
var b
var inv
var panel
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_upgrades.sav"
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

func physics(n: int) -> void:
	for i in n:
		await physics_frame

# Подкладывать предметы на ленту, пока не войдут все
func feed(belt, item: String, amount: int) -> void:
	var left: int = amount
	while left > 0:
		left -= belt.insert_item(item, 1)
		await physics_frame

func wait_game(seconds: float) -> void:
	Engine.time_scale = 4.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

# Клетка 16: машины 2x2, кабель (если нужен) — под всеми клетками машины
func put(item: String, cell: Vector2i, cable: String = ""):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	var building = b.buildings.get(cell)
	if cable != "":
		for area_cell in building.get_cells():
			bus.add_item_to_inventory.emit(cable, 1)
			b.place(cable, area_cell)
	return building

func open_menu(machine) -> void:
	gm.player.global_position = machine.global_position + Vector2(0, 40)
	bus.station_opened.emit(machine)
	await frames(2)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	inv = gm.player.inventory
	inv.max_item_types = 30
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 40)
	for x in range(14, 48):
		for y in range(6, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	panel = gm.crafting_menu.upgrades_panel

	print("== Motor и энергия")
	var generator = put("Burner Generator", Vector2i(18, 12))
	var crusher = put("Crusher", Vector2i(22, 12))
	generator.enqueue("Burn Coal", 50)
	# два генератора по 40 Вт: хватит и дробилке с двумя моторами (60 Вт)
	put("Burner Generator", Vector2i(20, 14)).enqueue("Burn Coal", 50)
	await open_menu(crusher)
	check(panel.visible, "у дробилки окно улучшений")
	check(panel.rows_list.get_child_count() == 1, "дробилке подходит Motor: %d" % panel.rows_list.get_child_count())
	check(is_equal_approx(crusher.get_speed(), 1.0) and is_equal_approx(crusher.get_power_use(), 30.0), "без улучшений: скорость 1, 30 Вт")
	panel._install("Motor")
	check(crusher.upgrades.is_empty(), "без мотора в инвентаре и сети ничего не ставится")
	bus.add_item_to_inventory.emit("Motor", 3)
	panel._install("Motor")
	check(crusher.get_upgrade_level("Motor") == 1 and inv.get_amount("Motor") == 2, "мотор взят из инвентаря")
	check(is_equal_approx(crusher.get_speed(), 1.5) and is_equal_approx(crusher.get_power_use(), 45.0), "1 мотор: 150%%, 45 Вт (%s, %s)" % [crusher.get_speed(), crusher.get_power_use()])
	panel._install("Motor")
	panel._install("Motor")
	check(crusher.get_upgrade_level("Motor") == 2 and inv.get_amount("Motor") == 1, "больше 2 моторов не ставится")
	check(is_equal_approx(crusher.get_speed(), 2.0) and is_equal_approx(crusher.get_power_use(), 60.0), "2 мотора: 200%, 60 Вт")
	check(crusher.get_status_text().contains("Speed 200%"), "в состоянии видна скорость")
	check(not crusher.can_install("Heating Coil") and not crusher.can_install("Bellows"), "спираль и меха дробилке не подходят")
	# Работа вдвое быстрее: рецепт на 2 с по времени — за ~1 с
	var crush_recipe: String = db.craftings.keys().filter(func(r): return db.craftings[r]["Station"] == "Crusher")[0]
	var crush_time: float = db.craftings[crush_recipe].get("Time", 1.0)
	crusher.enqueue(crush_recipe, 1)
	await wait_game(crush_time * 0.5 + 0.4)
	check(not crusher.output.is_empty(), "с 2 моторами крафт за половину времени (%s с)" % crush_time)
	panel._remove("Motor")
	check(crusher.get_upgrade_level("Motor") == 1 and inv.get_amount("Motor") == 2, "снятый мотор вернулся в инвентарь")
	gm.crafting_menu.close()

	print("== Heating Coil и Bellows")
	var e_furnace = put("Electric Furnace", Vector2i(24, 12))
	bus.add_item_to_inventory.emit("Heating Coil", 2)
	await open_menu(e_furnace)
	panel._install("Heating Coil")
	panel._install("Heating Coil")
	check(is_equal_approx(e_furnace.get_speed(), 2.0) and e_furnace.get_power_use() > e_furnace.power_use, "2 спирали: 200%% скорости, больше энергии")
	gm.crafting_menu.close()
	var stone = put("Stone Furnace", Vector2i(28, 18))
	bus.add_item_to_inventory.emit("Bellows", 1)
	await open_menu(stone)
	check(panel.rows_list.get_child_count() == 1, "каменной печи подходят меха")
	panel._install("Bellows")
	check(is_equal_approx(stone.get_speed(), 1.5) and stone.get_power_use() == 0.0, "меха: 150%, энергии не нужно")
	gm.crafting_menu.close()


	print("== Установка из сети")
	var gen2 = put("Burner Generator", Vector2i(34, 8), "Data Cable")
	put("Network Core", Vector2i(36, 8), "Data Cable")
	var net_crate = put("Storage Crate", Vector2i(38, 8), "Data Cable")
	var net_crusher = put("Crusher", Vector2i(40, 8), "Data Cable")
	gen2.enqueue("Burn Coal", 50)
	net_crate.add("Motor", 1)
	bus.remove_item_from_inventory.emit("Motor", inv.get_amount("Motor"))
	await frames(5)
	check(net_crusher.is_data_online(), "дробилка в сети")
	await open_menu(net_crusher)
	check(inv.get_amount("Motor") == 0, "в инвентаре моторов нет")
	panel._install("Motor")
	check(net_crusher.get_upgrade_level("Motor") == 1 and net_crate.get_items().get("Motor", 0) == 0, "мотор взят из сети")
	gm.crafting_menu.close()

	print("== Руки: руда слева, уголь снизу -> каменная печь -> рука -> ящик")
	b.build_direction = Vector2i.RIGHT
	var ore_belt = put("Conveyor Belt", Vector2i(26, 18))
	put("Robot Arm", Vector2i(27, 18))
	put("Robot Arm", Vector2i(30, 18))
	var crate_out = put("Storage Crate", Vector2i(31, 18))
	b.build_direction = Vector2i.UP
	var coal_belt = put("Conveyor Belt", Vector2i(28, 21))
	put("Robot Arm", Vector2i(28, 20))
	b.build_direction = Vector2i.RIGHT
	await feed(ore_belt, "Raw Copper", 4)
	await feed(coal_belt, "Coal", 2)
	await wait_game(14.0)
	print("  печь: ", stone.get_status_text().replace("\n", " | "))
	check(stone.auto_recipe == "Copper Ingot", "печь сама выбрала плавку меди")
	check(crate_out.get_items().get("Copper Ingot", 0) == 4, "слитки уехали в ящик: %s" % crate_out.get_items())
	check(stone.output.is_empty(), "в самой печи готового не копится")

	print("== Бур -> жёлоб -> лента -> рука -> дробилка -> рука -> ящик (без сети)")
	var ore_cell := Vector2i(36, 26)
	gm.world.gather_layer.set_cell(ore_cell, 0, db.objects["Copper Ore"]["Atlas_Coords"][0])
	var gen3 = put("Burner Generator", Vector2i(34, 30))
	gen3.enqueue("Burn Coal", 50)
	var drill = put("Electric Drill", ore_cell)
	put("Conveyor Belt", Vector2i(37, 28))
	put("Conveyor Belt", Vector2i(38, 28))
	put("Robot Arm", Vector2i(39, 28))
	var crusher2 = put("Crusher", Vector2i(40, 27))
	put("Robot Arm", Vector2i(42, 28))
	var crate_dust = put("Storage Crate", Vector2i(43, 27))
	check(drill != null and drill.deposit == "Copper Ore", "бур на медной руде")
	await open_menu(drill)
	check(gm.crafting_menu.visible and panel.visible and gm.crafting_menu.empty_label.text == "Works on its own", "у бура открылось меню с улучшениями")
	gm.crafting_menu.close()
	await wait_game(18.0)
	print("  бур: ", drill.get_status_text().replace("\n", " | "))
	print("  дробилка: ", crusher2.get_status_text().replace("\n", " | "))
	check(drill.output.get("Raw Copper", 0) <= 1, "бур отдаёт руду на ленту: %s" % drill.output)
	check(crusher2.auto_recipe != "" and not crusher2.get_status_text().contains("no arm"), "дробилка сама выбрала рецепт по руде с бура")
	check(crate_dust.get_items().get("Crushed Copper", 0) > 0, "пыль дошла до ящика: %s" % crate_dust.get_items())

	print("== Лента от дробилки ничего не получает: продукция уходит в сеть")
	put("Conveyor Belt", Vector2i(42, 8))
	var side_crate = put("Storage Crate", Vector2i(43, 8))
	net_crusher.output["Crushed Copper"] = 6
	await physics(20)
	check(net_crusher.output.is_empty() and net_crate.get_items().get("Crushed Copper", 0) == 6 and side_crate.get_items().is_empty(), "дробилка отдала всё в сеть, лента пустая: %s" % net_crate.get_items())

	print("== Жёлоб бура важнее сети")
	gm.world.gather_layer.set_cell(Vector2i(40, 10), 0, db.objects["Copper Ore"]["Atlas_Coords"][0])
	var net_drill = put("Electric Drill", Vector2i(40, 10), "Data Cable")
	var ore: String = net_drill.get_ore()
	net_drill.output[ore] = 3
	put("Conveyor Belt", Vector2i(41, 12))
	var chute_crate = put("Storage Crate", Vector2i(42, 12))
	await frames(2)
	check(net_drill.is_data_online(), "бур в сети")
	await wait_game(3.0)
	check(chute_crate.get_items().get(ore, 0) >= 3 and net_crate.get_items().get(ore, 0) == 0, "руда из жёлоба едет по ленте в ящик, а не в сеть: %s" % chute_crate.get_items())
	b.dismantle(Vector2i(41, 12))
	net_drill.output[ore] = 2
	await physics(20)
	check(net_drill.output.get(ore, 0) <= 1 and net_crate.get_items().get(ore, 0) >= 2, "ленты под жёлобом нет — руда ушла в сеть: %s" % net_crate.get_items())

	print("== Сохранение и разборка")
	var saved: Dictionary = stone.get_save_data()
	var copy = load(db.items["Stone Furnace"]["Scene"]).instantiate()
	copy.load_save_data(saved)
	check(copy.upgrades == stone.upgrades and copy.auto_recipe == stone.auto_recipe and copy.input == stone.input, "улучшения, рецепт и буфер сохраняются")
	copy.free()
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])
	gm.player.global_position = Vector2(12, 8) * 32.0 + Vector2(16, 16)
	await frames(2)
	bus.cell_dismantle.emit(Vector2(11, 6) * 32.0 + Vector2(16, 16))
	check(inv.get_amount("Motor") == 1 and inv.get_amount("Crusher") == 1, "разборка вернула дробилку и мотор: %s" % inv.inventory_list)

	print("FAILURES: ", failures)
	quit(failures)
