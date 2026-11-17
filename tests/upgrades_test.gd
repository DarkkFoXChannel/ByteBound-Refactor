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

# Заказ на крафты вместе с сырьём во входе: промежуточного буфера нет, сырьё тратится в конце крафта
func load_machine(machine, recipe: String, crafts: int) -> void:
	var ingredients: Dictionary = root.get_node("Database").craftings[recipe]["Ingredients"]
	for item in ingredients:
		machine.put_input(item, ingredients[item] * crafts)
	machine.enqueue(recipe, crafts)

# Клетка 16: машины 2x2, кабель (если нужен) — под всеми клетками машины
func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.buildings.get(cell)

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
	panel = gm.station_window

	print("== Motor и энергия")
	var generator = put("Burner Generator", Vector2i(18, 12))
	var crusher = put("Crusher", Vector2i(22, 12))
	generator.put_input("Coal", 50)
	generator.enqueue("Burn Coal", 50)
	# два генератора по 40 Вт: хватит и дробилке с двумя моторами (60 Вт)
	load_machine(put("Burner Generator", Vector2i(20, 14)), "Burn Coal", 50)
	await open_menu(crusher)
	check(panel.machine == crusher, "у дробилки окно с улучшениями")
	check(db.get_upgrades_for("Crusher") == ["Motor"], "дробилке подходит Motor: %s" % db.get_upgrades_for("Crusher"))
	check(is_equal_approx(crusher.get_speed(), 1.0) and is_equal_approx(crusher.get_power_use(), 30.0), "без улучшений: скорость 1, 30 Вт")
	panel._install_upgrade("Motor")
	check(crusher.upgrades.is_empty(), "без мотора в инвентаре и сети ничего не ставится")
	bus.add_item_to_inventory.emit("Motor", 3)
	panel._install_upgrade("Motor")
	check(crusher.get_upgrade_level("Motor") == 1 and inv.get_amount("Motor") == 2, "мотор взят из инвентаря")
	check(is_equal_approx(crusher.get_speed(), 1.5) and is_equal_approx(crusher.get_power_use(), 45.0), "1 мотор: 150%%, 45 Вт (%s, %s)" % [crusher.get_speed(), crusher.get_power_use()])
	panel._install_upgrade("Motor")
	panel._install_upgrade("Motor")
	check(crusher.get_upgrade_level("Motor") == 2 and inv.get_amount("Motor") == 1, "больше 2 моторов не ставится")
	check(is_equal_approx(crusher.get_speed(), 2.0) and is_equal_approx(crusher.get_power_use(), 60.0), "2 мотора: 200%, 60 Вт")
	check(crusher.get_status_text().contains("Speed 200%"), "в состоянии видна скорость")
	check(not crusher.can_install("Heating Coil") and not crusher.can_install("Bellows"), "спираль и меха дробилке не подходят")
	# Работа вдвое быстрее: рецепт на 2 с по времени — за ~1 с
	var crush_recipe: String = db.craftings.keys().filter(func(r): return db.craftings[r]["Station"] == "Crusher")[0]
	var crush_time: float = db.craftings[crush_recipe].get("Time", 1.0)
	load_machine(crusher, crush_recipe, 1)
	await wait_game(crush_time * 0.5 + 0.4)
	check(not crusher.output.is_empty(), "с 2 моторами крафт за половину времени (%s с)" % crush_time)
	panel._remove_upgrade("Motor")
	check(crusher.get_upgrade_level("Motor") == 1 and inv.get_amount("Motor") == 2, "снятый мотор вернулся в инвентарь")
	panel.close()

	print("== Heating Coil и Bellows")
	var e_furnace = put("Electric Furnace", Vector2i(24, 12))
	bus.add_item_to_inventory.emit("Heating Coil", 2)
	await open_menu(e_furnace)
	panel._install_upgrade("Heating Coil")
	panel._install_upgrade("Heating Coil")
	check(is_equal_approx(e_furnace.get_speed(), 2.0) and e_furnace.get_power_use() > e_furnace.power_use, "2 спирали: 200%% скорости, больше энергии")
	panel.close()
	var stone = put("Stone Furnace", Vector2i(28, 18))
	bus.add_item_to_inventory.emit("Bellows", 1)
	await open_menu(stone)
	check(db.get_upgrades_for("Stone Furnace") == ["Bellows"], "каменной печи подходят меха")
	panel._install_upgrade("Bellows")
	check(is_equal_approx(stone.get_speed(), 1.5) and stone.get_power_use() == 0.0, "меха: 150%, энергии не нужно")
	panel.close()


	print("== Улучшения — только из кармана, склад сети не трогается")
	var gen2 = put("Burner Generator", Vector2i(34, 8))
	put("Network Core", Vector2i(36, 8))
	var net_drive = put("Storage Drive", Vector2i(38, 8))
	net_drive.add("Data Disk 4K", 1)
	put("Network Terminal", Vector2i(40, 8))
	var net_crusher = put("Crusher", Vector2i(42, 8))
	gen2.put_input("Coal", 50)
	gen2.enqueue("Burn Coal", 50)
	await frames(5)
	var storage = net_drive.data_network
	storage.put("Motor", 1)
	bus.remove_item_from_inventory.emit("Motor", inv.get_amount("Motor"))
	check(not net_crusher.is_data_online() and storage.get_amount("Motor") == 1, "дробилка в сеть не входит, мотор на складе")
	await open_menu(net_crusher)
	panel._install_upgrade("Motor")
	check(net_crusher.get_upgrade_level("Motor") == 0 and storage.get_amount("Motor") == 1, "мотора в кармане нет — не ставится, склад сети не тронут")
	bus.add_item_to_inventory.emit("Motor", 1)
	panel._install_upgrade("Motor")
	check(net_crusher.get_upgrade_level("Motor") == 1 and inv.get_amount("Motor") == 0, "мотор из кармана встал")
	panel.close()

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
	gm.world.deposits.set_deposit(ore_cell, "Copper Deposit", 1000)
	var gen3 = put("Burner Generator", Vector2i(34, 30))
	gen3.put_input("Coal", 50)
	gen3.enqueue("Burn Coal", 50)
	var drill = put("Electric Drill", ore_cell)
	put("Conveyor Belt", Vector2i(37, 28))
	put("Conveyor Belt", Vector2i(38, 28))
	put("Robot Arm", Vector2i(39, 28))
	var crusher2 = put("Crusher", Vector2i(40, 27))
	put("Robot Arm", Vector2i(42, 28))
	var crate_dust = put("Storage Crate", Vector2i(43, 27))
	check(drill != null and drill.get_ore() == "Raw Copper", "бур на медной залежи")
	await open_menu(drill)
	check(panel.machine == drill and panel.get_recipes().is_empty(), "у бура открылось окно с улучшениями, без рецептов")
	panel.close()
	await wait_game(18.0)
	print("  бур: ", drill.get_status_text().replace("\n", " | "))
	print("  дробилка: ", crusher2.get_status_text().replace("\n", " | "))
	check(drill.output.get("Raw Copper", 0) <= 1, "бур отдаёт руду на ленту: %s" % drill.output)
	check(crusher2.auto_recipe != "" and not crusher2.get_status_text().contains("no arm"), "дробилка сама выбрала рецепт по руде с бура")
	check(crate_dust.get_items().get("Crushed Copper", 0) > 0, "пыль дошла до ящика: %s" % crate_dust.get_items())

	print("== Лента от дробилки ничего не получает, в сеть продукция тоже не уходит")
	put("Conveyor Belt", Vector2i(44, 8))
	var side_crate = put("Storage Crate", Vector2i(45, 8))
	net_crusher.output["Crushed Copper"] = 6
	await physics(20)
	check(net_crusher.output.get("Crushed Copper", 0) == 6 and storage.get_amount("Crushed Copper") == 0 and side_crate.get_items().is_empty(), "пыль ждёт руку в дробилке: %s" % net_crusher.output)

	print("== Жёлоб бура; в сеть бур не сдаёт")
	gm.world.deposits.set_deposit(Vector2i(40, 10), "Copper Deposit", 1000)
	var net_drill = put("Electric Drill", Vector2i(40, 10))
	var ore: String = net_drill.get_ore()
	net_drill.output[ore] = 3
	put("Conveyor Belt", Vector2i(41, 12))
	var chute_crate = put("Storage Crate", Vector2i(42, 12))
	await frames(2)
	check(not net_drill.is_data_online(), "бур на кабеле в сеть не входит")
	await wait_game(3.0)
	check(chute_crate.get_items().get(ore, 0) >= 3 and storage.get_amount(ore) == 0, "руда из жёлоба едет по ленте в ящик: %s" % chute_crate.get_items())
	b.dismantle(Vector2i(41, 12))
	net_drill.output[ore] = 2
	await physics(20)
	check(net_drill.output.get(ore, 0) >= 2 and storage.get_amount(ore) == 0, "ленты под жёлобом нет — руда копится в буре: %s" % net_drill.output)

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
	check(inv.get_amount("Motor") == 1 and inv.get_amount("Crusher") == 0 and inv.get_amount("Bronze Ingot") == 4, "разборка вернула материалы дробилки и мотор: %s" % inv.inventory_list)

	print("FAILURES: ", failures)
	quit(failures)
