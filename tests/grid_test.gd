extends SceneTree

# Энергия и сеть данных общие на весь мир: проводов нет. Старые сохранения с дата-кабелями,
# точками доступа и шаблонами загружаются без них, Crafting CPU становится CPU
var main: Node
var gm
var bus
var b
var db
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_grid.sav"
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

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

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

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func clear_all() -> void:
	for building in b.get_placed_buildings():
		building.free()
	b.buildings.clear()
	b.rebuild_networks()

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	b = gm.buildings
	db = root.get_node("Database")
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 16)
	# На нарисованной карте здесь руда — расчищаем площадку
	for x in range(28, 50):
		for y in range(16, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	await frames(2)

	print("== Убранное из игры")
	for removed in ["Copper Cable", "Data Cable", "Wireless Access Point", "Pattern Provider", "Blank Pattern", "Crafting CPU"]:
		check(not db.items.has(removed) and not db.craftings.has(removed), "нет предмета и рецепта %s" % removed)
	check(db.items.has("CPU") and db.items["CPU"]["Cores"] == 2 and db.get_current_name("Crafting CPU") == "CPU", "Crafting CPU теперь CPU, 2 ядра")

	print("== Энергия общая")
	var gen = put("Burner Generator", Vector2i(34, 22))
	var furnace = put("Electric Furnace", Vector2i(38, 22))
	var far = put("Electric Furnace", Vector2i(30, 32))
	check(b.networks.size() == 1 and gen.network != null and gen.network == furnace.network and furnace.network == far.network, "одна энергосеть на весь мир, без проводов")
	var smelt: String = db.craftings.keys().filter(func(r): return db.craftings[r]["Station"] == "Electric Furnace")[0]
	gen.put_input("Coal", 3)
	gen.enqueue("Burn Coal", 3)
	load_machine(far, smelt, 2)
	await ticks(5)
	check(far.get_power_ratio() > 0.0, "далёкая печь работает от генератора без проводов")

	print("== Сеть данных общая")
	var drive = put("Storage Drive", Vector2i(44, 30))
	check(drive.data_network == b.data_network and not drive.is_data_online(), "накопитель сразу в общей сети, без ядра она офлайн")
	check(drive.get_signal_network() == null and b.data_network.get_summary().contains("offline"), "сигнала нет: " + b.data_network.get_summary())
	var core = put("Network Core", Vector2i(30, 18))
	await ticks(3)
	check(core.data_network == b.data_network and drive.is_data_online(), "ядро далеко от накопителя — сеть онлайн")
	check(furnace.data_network == null and gen.data_network == null, "машины и генератор в сеть не входят")
	var crate = put("Storage Crate", Vector2i(46, 22))
	check(crate.data_network == null and not crate.storage_cell in b.data_network.get_cells(), "ящик — не склад сети: в сеть только через сканер")
	check(not (furnace.get_info() + furnace.get_network_text() + gen.get_info()).contains("Cable"), "подсказки без проводов")
	check(core.get_network_text().contains("Storage:") and core.get_network_text().contains("Processes: 0 / 0") and not core.get_network_text().contains("Network:"), "у ядра склад и процессы, имени сети нет: " + core.get_network_text().replace("\n", " | "))
	var cpu = put("CPU", Vector2i(34, 26))
	await ticks(3)
	check(cpu.get_cores() == 2 and b.data_network.processes_total == 8, "CPU с энергией: 2 ядра по 4 процесса — %d" % b.data_network.processes_total)
	check(cpu.get_status_text().begins_with("2 cores: 8 processes"), "у CPU в подсказке ядра: " + cpu.get_status_text().replace("\n", " | "))

	print("== Сохранение и старые записи")
	var saved: Array = b.get_save_data()
	saved.append({Item = "Data Cable", Cell = Vector2i(40, 30), Data = {}})
	saved.append({Item = "Wireless Access Point", Cell = Vector2i(40, 32), Data = {}})
	saved.append({Item = "Pattern Provider", Cell = Vector2i(44, 26), Data = {Patterns = ["Iron Gear"]}})
	saved.append({Item = "Crafting CPU", Cell = Vector2i(46, 26), Data = {Order = {}}})
	var count: int = b.get_placed_buildings().size()
	clear_all()
	b.load_save_data(saved)
	await ticks(3)
	check(b.get_placed_buildings().size() == count + 1, "загрузились все постройки, убранные пропущены: %d" % b.get_placed_buildings().size())
	var old_cpu = b.get_building(Vector2i(46, 26))
	check(old_cpu != null and old_cpu.item_name == "CPU" and old_cpu.has_method("get_cores"), "Crafting CPU из старого сохранения стал CPU")
	check(b.get_building(Vector2i(40, 30)) == null and b.get_building(Vector2i(44, 26)) == null, "на месте кабеля и шаблонов пусто")
	check(b.data_network.is_online and b.data_network.processes_total == 16, "после загрузки сеть онлайн, два CPU — 16 процессов")
	check(b.networks.size() == 1 and b.get_building(Vector2i(34, 22)).network == b.get_building(Vector2i(30, 32)).network, "энергосеть снова одна")
	check(db.known_items({"Crafting CPU": 2, "Blank Pattern": 5, "Coal": 3}) == {"CPU": 2, "Coal": 3}, "карман и ящики: Crafting CPU -> CPU, шаблоны пропали")

	print("FAILURES: ", failures)
	quit(failures)
