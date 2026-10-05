extends SceneTree

var main: Node
var gm
var bus
var inv
var buildings
var menu
var failures: int = 0
var shots_dir: String

const SAVE_PATH := "user://test_autocraft.sav"

func _initialize() -> void:
	shots_dir = OS.get_environment("SHOTS_DIR")
	var save_manager = root.get_node("GameManager").save_manager
	save_manager.save_path = SAVE_PATH
	save_manager.is_autosave_enabled = false
	root.get_node("GameManager").settings.settings_path = "user://test_settings.cfg"
	root.get_node("GameManager").settings.apply_on_start = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	spawn_main()
	run.call_deferred()

func spawn_main() -> void:
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)

func bind() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	inv = gm.player.inventory
	buildings = gm.buildings
	menu = gm.crafting_menu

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

func shot(name: String) -> void:
	await frames(4)
	root.get_texture().get_image().save_png(shots_dir + "/" + name + ".png")

func cell_pos(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 32.0 + Vector2(16, 16)

# Клетки теста — по старой карте 32 пикселя: машина 2x2 из старой клетки c стоит в 2c (клетка 16)
func c16(old: Vector2i) -> Vector2i:
	return old * 2

func cable(cell: Vector2i) -> void:
	bus.add_item_to_inventory.emit("Data Cable", 1)
	buildings.place("Data Cable", cell)

func place(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	gm.player.global_position = cell_pos(cell) + Vector2(0, 40)
	buildings.place(item, c16(cell))
	var building = buildings.get_building(c16(cell))
	# Машина подключается проводом под собой — кабель под всеми её клетками
	for area_cell in building.get_cells():
		if buildings.get_cable(area_cell) == null:
			cable(area_cell)
	return building

func stand_at(cell: Vector2i) -> void:
	gm.player.global_position = cell_pos(cell)
	await frames(2)

# Открыть меню машины по F и нажать Encode на рецепте
func encode_in_machine(cell: Vector2i, recipe: String) -> void:
	await stand_at(cell + Vector2i(0, -2))
	bus.cell_interaction.emit(cell_pos(cell))
	await frames(2)
	menu._select_recipe(recipe)
	menu._on_order_button_pressed()

func net():
	return buildings.data_networks[0]

func run() -> void:
	await frames(5)
	bind()
	# Линия кабеля в два ряда: к ней примыкают кабели под машинами сверху и снизу
	for x in range(2, 48):
		cable(Vector2i(x, 20))
		cable(Vector2i(x, 21))
	var generators: Array = [place("Burner Generator", Vector2i(1, 11)), place("Burner Generator", Vector2i(1, 9)), place("Burner Generator", Vector2i(11, 9)), place("Burner Generator", Vector2i(16, 9))]
	place("Network Core", Vector2i(2, 11))
	var drive = place("Storage Drive", Vector2i(3, 11))
	drive.add("Data Disk 4K", 4)
	var provider = place("Pattern Provider", Vector2i(4, 11))
	var cpu1 = place("Crafting CPU", Vector2i(5, 11))
	var cpu2 = place("Crafting CPU", Vector2i(6, 11))
	place("Assembler", Vector2i(11, 11))
	place("Assembler", Vector2i(16, 11))
	place("Electric Furnace", Vector2i(21, 11))
	place("Crusher", Vector2i(22, 11))
	place("Network Terminal", Vector2i(22, 9))
	for generator in generators:
		generator.auto_recipe = "Burn Coal"
		generator.enqueue("Burn Wood", 1)
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])
	drive.insert_item("Coal", 300)
	drive.insert_item("Raw Copper", 40)
	drive.insert_item("Gold Ingot", 10)
	drive.insert_item("Glass", 10)
	drive.insert_item("Blank Pattern", 6)
	drive.insert_item("Crushed Copper", 0)
	for item in ["Copper Wire", "Copper Ingot", "Circuit", "Crushed Copper", "Tin Ingot"]:
		gm.discover(item)
	await wait_game(1.0)
	check(net().is_online, "сеть онлайн")

	print("== Кодирование шаблонов")
	await stand_at(Vector2i(22, 8))
	menu.open(null)
	await frames(2)
	check(menu.network == net(), "у терминала меню видит сеть")
	menu._select_recipe("Circuit")
	check(menu.order_button_background.visible and menu.order_label.text == "Encode", "у платы кнопка Encode")
	menu._on_order_button_pressed()
	check(net().has_pattern("Circuit") and menu.order_label.text == "Order", "шаблон платы записан, кнопка стала Order")
	check(net().get_amount("Blank Pattern") == 5, "чистый шаблон потрачен")
	menu._select_recipe("Copper Wire")
	menu._on_order_button_pressed()
	menu._select_recipe("Backpack")
	check(not menu.order_button_background.visible, "у экипировки автокрафта нет")
	menu.close()
	await encode_in_machine(Vector2i(21, 11), "Electric Copper Dust")
	check(menu.machine != null and net().has_pattern("Electric Copper Dust"), "шаблон в меню электропечи")
	menu.close()
	await encode_in_machine(Vector2i(22, 11), "Crushed Copper")
	menu.close()
	check(provider.patterns.size() == 4, "в хранилище 4 шаблона: %s" % str(provider.patterns))

	print("== План")
	var plan: Dictionary = net().plan_order("Circuit", 3)
	var step_names: Array = plan["Steps"].map(func(step: Dictionary) -> String: return "%s x%d" % [step["Recipe"], step["Count"]])
	print("  steps: ", step_names, " reserve: ", plan["Reserve"])
	check(plan["Missing"].is_empty() and plan["Missing_Stations"].is_empty(), "всего хватает")
	check(step_names == ["Crushed Copper x3", "Electric Copper Dust x5", "Copper Wire x5", "Circuit x3"], "цепочка от руды к плате")
	check(plan["Reserve"] == {"Raw Copper": 3, "Gold Ingot": 3}, "резерв: 3 руды и 3 золота")

	print("== Заказ 3 плат")
	await stand_at(Vector2i(22, 8))
	menu.open(null)
	await frames(2)
	menu._select_recipe("Circuit")
	menu.amount_field.value = 3
	menu._on_order_button_pressed()
	var first_cpu = cpu1 if not cpu1.order.is_empty() else cpu2
	check(not first_cpu.order.is_empty() and (cpu1.order.is_empty() or cpu2.order.is_empty()), "заказ ушёл в одно свободное ядро")
	check(net().get_amount("Raw Copper") == 37 and net().get_amount("Gold Ingot") == 7, "сырьё зарезервировано")
	check(menu.craft_hint.text.begins_with("Ordered"), "сообщение о заказе: " + menu.craft_hint.text)
	menu.close()
	await wait_game(6.0)
	gm.player.global_position = first_cpu.global_position + Vector2(0, 40)
	await frames(2)
	bus.cell_interaction.emit(first_cpu.global_position)
	await frames(3)
	check(gm.list_panel.visible and gm.list_panel.rows_list.get_child_count() == 4, "F по ядру: окно с 4 шагами")
	await shot("cpu_panel")
	gm.list_panel.close()
	await wait_game(40.0)
	print("  cpu: ", first_cpu.get_status_text().replace("\n", " | "))
	check(first_cpu.order.is_empty(), "заказ выполнен")
	check(net().get_amount("Circuit") == 3, "3 платы на складе: %d" % net().get_amount("Circuit"))
	check(net().get_amount("Copper Wire") == 1 and net().get_amount("Crushed Copper") == 1, "излишки (провод, пыль) вернулись на склад")

	print("== Ошибки заказа")
	await stand_at(Vector2i(22, 8))
	menu.open(null)
	await frames(2)
	menu._select_recipe("Circuit")
	menu.amount_field.value = 50
	menu._on_order_button_pressed()
	check(menu.craft_hint.text.begins_with("Missing:") and menu.craft_hint.text.contains("Gold Ingot"), "не хватает золота: " + menu.craft_hint.text)
	net().add_pattern("Bronze Ingot")
	menu._order("Bronze Ingot", 1)
	check(menu.order_message.begins_with("Missing:") or menu.order_message == "No Stone Furnace in network", "бронза: " + menu.order_message)
	drive.insert_item("Copper Ingot", 10)
	drive.insert_item("Tin Ingot", 10)
	menu._order("Bronze Ingot", 1)
	check(menu.order_message == "No Stone Furnace in network", "нет печи: " + menu.order_message)
	menu._order("Copper Wire", 1)
	menu._order("Copper Wire", 1)
	menu._order("Copper Wire", 1)
	check(menu.order_message == "No free Crafting CPU", "все ядра заняты: " + menu.order_message)
	menu.close()
	await wait_game(6.0)

	print("== Отмена")
	await stand_at(Vector2i(22, 8))
	menu.open(null)
	await frames(2)
	var copper_before: int = net().get_amount("Raw Copper")
	menu._order("Circuit", 2)
	var cpu_busy = cpu1 if not cpu1.order.is_empty() else cpu2
	check(not cpu_busy.order.is_empty(), "заказ на отмену запущен")
	menu.close()
	await wait_game(1.0)
	cpu_busy.cancel_order()
	await wait_game(20.0)
	check(cpu_busy.order.is_empty(), "после отмены ядро свободно")
	var copper_after: int = net().get_amount("Raw Copper") + net().get_amount("Crushed Copper") + net().get_amount("Copper Ingot") + net().get_amount("Copper Wire")
	check(copper_after > 0 and net().get_amount("Raw Copper") <= copper_before, "сырьё и полуфабрикаты вернулись на склад")

	print("== Окно шаблонов")
	await stand_at(Vector2i(4, 13))
	bus.cell_interaction.emit(cell_pos(Vector2i(4, 11)))
	await frames(3)
	var rows_before: int = gm.list_panel.rows_list.get_child_count()
	check(gm.list_panel.visible and rows_before == provider.patterns.size(), "F по хранилищу: список шаблонов (%d)" % rows_before)
	await shot("pattern_panel")
	var blanks_before: int = inv.get_amount("Blank Pattern")
	provider.on_panel_row_action(provider.patterns.find("Bronze Ingot"))
	await frames(10)
	check(not provider.patterns.has("Bronze Ingot") and inv.get_amount("Blank Pattern") == blanks_before + 1, "шаблон убран, чистый вернулся")
	gm.list_panel.close()

	print("== Разборка ассемблера посреди заказа")
	drive.insert_item("Gold Ingot", 10)
	await stand_at(Vector2i(22, 8))
	menu.open(null)
	await frames(2)
	var circuits_before: int = net().get_amount("Circuit")
	menu._order("Circuit", 6)
	menu.close()
	var order_cpu = cpu1 if not cpu1.order.is_empty() else cpu2
	await wait_game(5.0)
	await stand_at(Vector2i(16, 13))
	var jobs_in_assembler: int = buildings.get_building(c16(Vector2i(16, 11))).queue.size()
	print("  заданий во втором ассемблере: ", jobs_in_assembler)
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])
	bus.cell_dismantle.emit(cell_pos(Vector2i(16, 11)))
	check(inv.inventory_list.keys() == ["Assembler"], "игроку вернулся только ассемблер: %s" % str(inv.inventory_list))
	check(not buildings.buildings.has(c16(Vector2i(16, 11))) and buildings.get_cable(c16(Vector2i(16, 11))) != null, "второй ассемблер разобран, провод под ним остался")
	await frames(3)
	for item in inv.inventory_list.keys():
		if item != "Assembler" and item != "Blank Pattern":
			drive.insert_item(item, inv.inventory_list[item])
			bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])

	print("== Сохранение посреди заказа")
	var order_cell: Vector2i = order_cpu.cell
	check(not order_cpu.order.is_empty(), "заказ ещё идёт: %s" % order_cpu.get_status_text().replace("
", " | "))
	gm.save_manager.save_game()
	main.queue_free()
	await frames(2)
	spawn_main()
	await frames(5)
	bind()
	var loaded_cpu = buildings.get_building(order_cell)
	check(loaded_cpu != null and not loaded_cpu.order.is_empty(), "после загрузки заказ на месте")
	await wait_game(50.0)
	print("  cpu after load: ", loaded_cpu.get_status_text().replace("\n", " | "))
	check(loaded_cpu.order.is_empty() and net().get_amount("Circuit") == circuits_before + 6, "заказ доделан после загрузки: плат %d (было %d)" % [net().get_amount("Circuit"), circuits_before])

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
