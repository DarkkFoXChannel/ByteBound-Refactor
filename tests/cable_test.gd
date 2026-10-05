extends SceneTree

# Провода под машинами: подключение только через провод на своей клетке
var main: Node
var gm
var bus
var b
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_cable.sav"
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

func give(item: String, amount: int = 1) -> void:
	bus.add_item_to_inventory.emit(item, amount)

func put(item: String, cell: Vector2i) -> bool:
	give(item)
	if not b.can_place(item, cell):
		bus.remove_item_from_inventory.emit(item, 1)
		return false
	b.place(item, cell)
	return true

func clear_all() -> void:
	for building in b.get_placed_buildings() + b.cables.values():
		building.free()
	b.buildings.clear()
	b.cables.clear()
	b.rebuild_networks()

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	b = gm.buildings
	var inv = gm.player.inventory
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 16)
	# На нарисованной карте здесь руда — расчищаем площадку
	for x in range(30, 50):
		for y in range(18, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	await frames(2)

	# --- Энергия: общая на весь мир, проводов нет ---
	# Клетка 16: машины 2x2
	var gen_cell := Vector2i(34, 22)
	var f1_cell := Vector2i(38, 22)
	var far_cell := Vector2i(30, 32)
	put("Burner Generator", gen_cell)
	put("Electric Furnace", f1_cell)
	put("Electric Furnace", far_cell)
	var gen = b.get_building(gen_cell)
	var f1 = b.get_building(f1_cell)
	var far = b.get_building(far_cell)
	check(b.networks.size() == 1 and gen.network != null and gen.network == f1.network and f1.network == far.network, "одна энергосеть на весь мир, без проводов")
	var smelt: String = root.get_node("Database").craftings.keys().filter(func(r): return root.get_node("Database").craftings[r]["Station"] == "Electric Furnace")[0]
	gen.enqueue("Burn Wood", 3)
	far.enqueue(smelt, 2)
	for i in 5:
		await physics_frame
	check(far.get_power_ratio() > 0.0, "далёкая печь работает от генератора без проводов")
	check(not root.get_node("Database").items.has("Copper Cable"), "медного провода больше нет")

	# --- Дата-кабель под машиной ---
	put("Data Cable", Vector2i(36, 22))
	check(put("Data Cable", f1_cell), "дата-кабель кладётся под машину")
	check(b.get_building(f1_cell) == f1 and b.get_cable(f1_cell) != null, "на клетке и машина, и кабель")
	check(not b.can_place("Data Cable", f1_cell), "тот же кабель второй раз не кладётся")
	put("Data Cable", Vector2i(42, 22))
	check(put("Electric Furnace", Vector2i(42, 22)), "машина ставится на кабель")
	put("Data Cable", Vector2i(45, 24))
	check(not b.can_place("Sapling", Vector2i(45, 24)), "саженец на кабель нельзя")
	put("Sapling", Vector2i(45, 25))
	check(not b.can_place("Data Cable", Vector2i(45, 25)), "кабель под саженец нельзя")

	# --- Разборка ---
	f1.auto_recipe = smelt
	b.set_build_item("Data Cable")
	await frames(2)
	check(b.get_cable(f1_cell).z_index > f1.z_index, "с кабелем в руке кабели под машинами поверх них")
	check(b.get_cable(Vector2i(36, 22)).z_index == 0, "открытые кабели не поднимаются")
	var data_before: int = inv.get_amount("Data Cable")
	b.dismantle(f1_cell)
	check(b.get_cable(f1_cell) == null and is_instance_valid(f1) and b.get_building(f1_cell) == f1, "X с кабелем в руке убрал только кабель")
	check(f1.auto_recipe == smelt and inv.get_amount("Data Cable") == data_before + 1, "машина с настройками осталась, кабель в инвентаре")
	check(f1.network == gen.network, "без кабеля машина всё равно в энергосети")
	b.dismantle(f1_cell)
	check(b.get_building(f1_cell) == f1, "X с кабелем в руке по машине без кабеля ничего не ломает")
	b.set_build_item("")
	await frames(2)
	var f3_cell := Vector2i(42, 22)
	b.dismantle(f3_cell)
	check(b.get_cable(f3_cell) != null and b.get_building(f3_cell) == b.get_cable(f3_cell), "X без кабеля в руке убрал машину, кабель остался")
	b.dismantle(f3_cell)
	check(b.get_building(f3_cell) == null, "второй X убрал кабель")

	# --- Данные ---
	check(not (f1.get_info() + f1.get_network_text() + gen.get_info() + gen.get_network_text()).contains("Cable"), "подсказка: про провода под машиной ничего")
	for x in [34, 35, 36]:
		put("Data Cable", Vector2i(x, 28))
	put("Network Core", Vector2i(34, 28))
	put("Storage Crate", Vector2i(37, 28))
	var crate = b.get_building(Vector2i(37, 28))
	var core = b.get_building(Vector2i(34, 28))
	check(core.data_network != null and core.data_network == b.get_cable(Vector2i(36, 28)).data_network, "ядро на дата-кабеле в сети")
	check(crate.data_network == null, "ящик рядом с дата-кабелем, но без кабеля под ним — не в сети")
	put("Data Cable", Vector2i(37, 28))
	check(crate.data_network == core.data_network and crate.storage_cell in core.data_network.get_cells(), "дата-кабель под ящиком — склад сети")
	check(b.get_cable(Vector2i(37, 28)).network == null, "по дата-кабелю ток не идёт: он только для данных")

	# --- Сохранение: две записи на клетке ---
	var saved: Array = b.get_save_data()
	var on_core_cell: int = 0
	for entry in saved:
		if entry["Cell"] == Vector2i(34, 28):
			on_core_cell += 1
	check(on_core_cell == 2, "в сохранении ядро и кабель под ним")
	var counts: Array = [b.buildings.size(), b.cables.size()]
	clear_all()
	b.load_save_data(saved)
	check([b.buildings.size(), b.cables.size()] == counts, "загрузка вернула постройки и кабели: %s" % [counts])
	check(b.get_building(Vector2i(34, 28)).data_network == b.get_cable(Vector2i(36, 28)).data_network, "после загрузки ядро в сети")
	check(b.networks.size() == 1 and b.get_building(gen_cell).network == b.get_building(far_cell).network, "после загрузки энергосеть снова одна")

	print("FAILURES: ", failures)
	quit(failures)
