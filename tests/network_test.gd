extends SceneTree

var main: Node
var gm
var bus
var inv
var world
var buildings
var failures: int = 0

const SAVE_PATH := "user://test_network.sav"

func _initialize() -> void:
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
	world = gm.world
	buildings = gm.buildings

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_game(seconds: float) -> void:
	Engine.time_scale = 4.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0


# Клетка 16: постройка 2x2 из старой клетки c (32) стоит в 2c, объект карты — в 2c+1
func c16(old: Vector2i) -> Vector2i:
	return old * 2

func o16(old: Vector2i) -> Vector2i:
	return old * 2 + Vector2i.ONE

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func place(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	buildings.place(item, cell)
	return buildings.get_building(cell)

func run() -> void:
	await frames(5)
	bind()
	gm.player.global_position = Vector2(20, 7) * 32.0 + Vector2(16, 16)

	print("== Саженец")
	var sapling = place("Sapling", o16(Vector2i(22, 5)))
	check(sapling != null and not buildings.can_place("Sapling", o16(Vector2i(22, 5))), "саженец посажен")
	sapling.growth = sapling.grow_time - 0.5
	await wait_game(1.5)
	check(world.get_object_at(o16(Vector2i(22, 5))) == "Tree", "саженец вырос в дерево")
	check(buildings.get_building(o16(Vector2i(22, 5))) == null, "постройка саженца убрана")
	var saplings_before: int = inv.get_amount("Sapling")
	var wood_before: int = inv.get_amount("Wood")
	gm.player.global_position = Vector2(22, 6) * 32.0 + Vector2(16, 16)
	for i in 20:
		world.gather_layer.set_cell(o16(Vector2i(22, 5)), 0, Vector2i(3, 0))
		for hit in 10:
			world.hit_object(Vector2(22, 5) * 32.0 + Vector2(16, 16))
		for drop in world.drops.get_children():
			drop._pick_up()
	check(inv.get_amount("Wood") > wood_before and inv.get_amount("Sapling") == saplings_before, "с деревьев падает только древесина")
	gm.player.global_position = Vector2(20, 7) * 32.0 + Vector2(16, 16)

	print("== Восстановление ресурсов")
	var objects_before: int = world.gather_layer.get_used_cells().size()
	world.object_limit = objects_before + 2
	world.respawn_interval = 0.3
	await wait_game(3.0)
	var objects_after: int = world.gather_layer.get_used_cells().size()
	check(objects_after == objects_before + 2, "выросло 2 объекта и не больше лимита: %d -> %d" % [objects_before, objects_after])
	world.respawn_interval = 9999.0

	print("== Солнце и батарея")
	var solar = place("Solar Panel", c16(Vector2i(21, 2)))
	var battery = place("Battery", c16(Vector2i(22, 2)))
	await wait_game(10.0)
	check(battery.charge > 60.0 and battery.charge < 140.0, "батарея заряжается от солнца (~100 Дж): %d" % battery.charge)
	check(solar.network == battery.network and is_equal_approx(solar.network.supply, 10.0), "солнце даёт 10 Вт")

	print("== Сеть данных")
	# Проводов нет: сеть данных одна на весь мир, в ней только устройства сети
	var generator = place("Burner Generator", c16(Vector2i(2, 11)))
	var core = place("Network Core", c16(Vector2i(3, 11)))
	var crate = place("Storage Crate", c16(Vector2i(4, 11)))
	var drive = place("Storage Drive", c16(Vector2i(5, 11)))
	drive.add("Data Disk 4K", 2)
	var crusher = place("Crusher", c16(Vector2i(6, 11)))
	var drill = place("Electric Drill", c16(Vector2i(7, 11)))
	var furnace = place("Electric Furnace", c16(Vector2i(11, 11)))
	var terminal = place("Network Terminal", c16(Vector2i(16, 11)))
	var big_battery = place("Battery", c16(Vector2i(1, 10)))
	var data_network = buildings.data_network
	check(data_network.get_cells().size() == 2, "склад сети — только два диска накопителя, ящик не в счёт")
	check(data_network.endpoints.size() == 3 and core in data_network.endpoints and drive in data_network.endpoints and terminal in data_network.endpoints, "в сети ядро, накопитель и терминал; машины, ящик и батарея — нет: %d" % data_network.endpoints.size())
	check(furnace.data_network == null and crate.data_network == null and big_battery.data_network == null, "электропечь, ящик и батарея не в сети")
	await frames(3)
	check(data_network.is_online, "солнце и батарея далеко, но энергия общая — ядро сразу онлайн")

	# Машины со складом не обмениваются: сырьё и топливо им носят руки (из принтера)
	crate.add("Coal", 60)
	data_network.put("Coal", 30)
	data_network.put("Raw Tin", 10)
	data_network.put("Tin Ingot", 7)
	generator.auto_recipe = "Burn Coal"
	crusher.auto_recipe = "Crushed Tin"
	generator.put_input("Wood", 1)
	generator.enqueue("Burn Wood", 1)
	await wait_game(1.0)
	check(data_network.is_online, "генератор запустил ядро — сеть онлайн")
	await wait_game(40.0)
	var items: Dictionary = data_network.get_items()
	print("  network items: ", items)
	check(items.get("Coal", 0) == 30 and items.get("Raw Tin", 0) == 10, "генератор и дробилка со склада ничего не берут")
	check(not crusher.has_job() and crusher.output.is_empty(), "дробилка ждёт руки")
	check(drill.output.get(drill.get_ore(), 0) > 0 and items.get(drill.get_ore(), 0) == 10, "бур в сеть не сдаёт — руда копится в нём: %s" % drill.output)
	check(drive_items(drive).size() == 3, "на дисках уголь, руда и слитки олова")

	print("== Терминал")
	bus.storage_opened.emit(terminal)
	await frames(3)
	check(gm.storage_panel.is_open() and gm.storage_panel.slots_grid.get_child_count() == data_network.get_items().size(), "терминал показывает склад сети")
	check(gm.storage_panel.search_row.visible, "у склада сети есть поиск")
	gm.storage_panel.search_field.text = "tin"
	gm.storage_panel._apply_search()
	var found: Array = gm.storage_panel.slots_grid.get_children().filter(func(slot: Control) -> bool: return slot.visible)
	check(not found.is_empty() and found.all(func(slot: Control) -> bool: return slot.item.to_lower().contains("tin")), "поиск «tin» оставил только оловянное: %d" % found.size())
	gm.storage_panel.search_field.text = "zzz"
	gm.storage_panel._apply_search()
	check(gm.storage_panel.empty_label.visible and gm.storage_panel.empty_label.text == "Nothing found", "ничего не нашлось — подсказка")
	gm.storage_panel.search_field.text = ""
	gm.storage_panel._apply_search()
	var tin_in_network: int = data_network.get_amount("Tin Ingot")
	gm.storage_panel.withdraw("Tin Ingot")
	check(inv.get_amount("Tin Ingot") == tin_in_network and data_network.get_amount("Tin Ingot") == 0, "забрали слитки через терминал")
	gm.storage_panel.deposit("Tin Ingot")
	check(data_network.get_amount("Tin Ingot") == tin_in_network, "положили обратно через терминал")
	gm.storage_panel.close()

	print("== Сохранение и загрузка")
	bus.add_item_to_inventory.emit("Iron Gear", 7)
	var expect := {
		Crate = crate.get_items().duplicate(),
		Drive = drive_items(drive),
		Battery = big_battery.charge,
		Generator_Auto = generator.auto_recipe,
		Crusher_Auto = crusher.auto_recipe,
		Drill_Ore = drill.get_ore(),
		Deposits = world.deposits.get_save_data(),
		Inventory = inv.inventory_list.duplicate(),
		Types = inv.max_item_types,
		Count = buildings.buildings.size(),
		Objects = world.gather_layer.tile_map_data,
		Player = gm.player.global_position,
	}
	root.get_node("GameManager").save_manager.save_game()
	check(FileAccess.file_exists(SAVE_PATH), "файл сохранения записан")
	main.queue_free()
	await frames(2)
	spawn_main()
	await frames(5)
	bind()
	check(buildings.buildings.size() == expect.Count, "постройки восстановлены: %d" % buildings.buildings.size())
	var crate2 = buildings.get_building(c16(Vector2i(4, 11)))
	var drive2 = buildings.get_building(c16(Vector2i(5, 11)))
	check(crate2.get_items() == expect.Crate, "содержимое ящика")
	check(drive_items(drive2) == expect.Drive, "содержимое накопителя")
	check(absf(buildings.get_building(c16(Vector2i(1, 10))).charge - expect.Battery) < 1.0, "заряд батареи")
	check(buildings.get_building(c16(Vector2i(2, 11))).auto_recipe == expect.Generator_Auto, "авторецепт генератора")
	check(buildings.get_building(c16(Vector2i(6, 11))).auto_recipe == expect.Crusher_Auto, "авторецепт дробилки")
	var drill_loaded = buildings.get_building(c16(Vector2i(7, 11)))
	check(expect.Drill_Ore != "" and drill_loaded.get_ore() == expect.Drill_Ore, "бур на той же залежи: %s" % expect.Drill_Ore)
	check(world.deposits.get_save_data() == expect.Deposits, "все источники сохранились на месте")
	check(inv.inventory_list == expect.Inventory, "инвентарь")
	check(inv.max_item_types == expect.Types, "лимит типов")
	check(world.gather_layer.tile_map_data == expect.Objects, "объекты на карте")
	check(gm.player.global_position.distance_to(expect.Player) < 1.0, "позиция игрока")
	check(buildings.data_network.endpoints.size() == 3 and buildings.networks.size() >= 1, "сети пересобраны")
	await wait_game(2.0)
	check(buildings.data_network.is_online, "после загрузки сеть снова онлайн")

	print("== Офлайн без ядра")
	gm.player.global_position = Vector2(3, 13) * 32.0 + Vector2(16, 16)
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))
	bus.cell_dismantle.emit(Vector2(3, 11) * 32.0 + Vector2(16, 16))
	check(not buildings.data_network.is_online or buildings.get_building(c16(Vector2i(3, 11))) == null, "ядро разобрано")
	await wait_game(8.0)
	var drill2 = buildings.get_building(c16(Vector2i(7, 11)))
	check(not drill2.output.is_empty(), "без ядра бур копит руду у себя: %s" % str(drill2.output))

	print("== Пауза")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await frames(2)
	check(paused and main.get_node("UI/PauseMenu").visible, "Esc открыл меню и поставил паузу")
	esc = esc.duplicate()
	Input.parse_input_event(esc)
	await frames(2)
	check(not paused, "Esc снял паузу")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)

# Всё содержимое дисков накопителя
func drive_items(d) -> Dictionary:
	var result: Dictionary = {}
	for cell in d.get_storage_cells():
		for item in cell.contents:
			result[item] = result.get(item, 0) + cell.contents[item]
	return result
