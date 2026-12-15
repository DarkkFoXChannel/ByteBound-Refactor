extends SceneTree

# Принтер и сканер сети: принтер печатает выбранный предмет со склада в лоток (руки забирают), сканер
# переводит принесённое в сеть; пока работают — занимают процесс CPU (2 ядра по 4 процесса), без
# свободного процесса ждут и энергию не тратят; офлайн, без предмета, с полным лотком — стоят; фильтр
# сканера; машины и ящики в сеть не входят; панель выбора с поиском; выбор переживает сохранение
var main: Node
var gm
var bus
var b
var inv
var panel
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_network_io.sav"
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

func wait_game(seconds: float) -> void:
	Engine.time_scale = 4.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func place(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	b = gm.buildings
	inv = gm.player.inventory
	inv.max_item_types = 30
	panel = gm.network_io_panel
	gm.player.global_position = Vector2(30, 28) * 16.0 + Vector2(8, 8)
	for x in range(14, 50):
		for y in range(14, 44):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))

	print("== Сеть: устройства сети где угодно, машины и ящики — нет")
	var generator = place("Burner Generator", Vector2i(16, 22))
	generator.put_input("Coal", 50)
	generator.enqueue("Burn Coal", 50)
	for x in [16, 18, 20, 22]:
		place("Solar Panel", Vector2i(x, 40))
	place("Network Core", Vector2i(20, 22))
	var drive = place("Storage Drive", Vector2i(22, 22))
	drive.add("Data Disk 4K", 2)
	var printer = place("Printer", Vector2i(24, 22))
	var scanner = place("Scanner", Vector2i(28, 22))
	var furnace = place("Stone Furnace", Vector2i(32, 22))
	var crate = place("Storage Crate", Vector2i(34, 22))
	crate.add("Coal", 5)
	await frames(5)
	var net = b.data_network
	check(net.is_online and printer.get_signal_network() == net and scanner.get_signal_network() == net, "принтер и сканер — в общей сети")
	check(furnace.data_network == null and furnace.get_signal_network() == null, "печь в сеть не входит")
	check(net.get_amount("Coal") == 0, "ящик — не склад сети")
	check(printer.size == Vector2i(2, 1) and scanner.size == Vector2i(2, 1), "принтер и сканер — 2x1")

	print("== Принтер без CPU")
	check(printer.get_problem() == "Pick an item" and printer.get_badge().is_empty(), "без выбора стоит, значка нет")
	printer.set_print_item("Iron Ingot")
	check(printer.get_problem() == "No Iron Ingot in network" and not printer.has_job(), "железа в сети нет — не печатает")
	check(printer.get_badge().get("State") == "waiting", "значок ждёт")
	net.put("Iron Ingot", 15)
	await wait_game(1.0)
	check(printer.output.is_empty() and printer.get_problem() == "No free process" and not printer.is_working, "процессов нет (нет CPU) — не печатает: " + printer.get_problem())
	check(printer.get_power_demand() == 0.0 and printer.get_badge().get("State") == "waiting", "без процесса энергию не тратит, значок ждёт")

	print("== CPU и процессы")
	var cpu = place("CPU", Vector2i(36, 22))
	await ticks(3)
	check(net.processes_total == 8 and cpu.get_cores() == 2, "CPU: 2 ядра по 4 — 8 процессов")
	await wait_game(1.0)
	var printed: int = printer.output.get("Iron Ingot", 0)
	check(printed > 0 and net.get_amount("Iron Ingot") == 15 - printed, "печатает со склада: %d в лотке" % printed)
	check(net.processes_used == 1 and printer.get_power_demand() > 0.0, "печатает — занят один процесс и тратится энергия: %d" % net.processes_used)
	check(printer.get_takeable_items() == ["Iron Ingot"] and printer.extract_item("Iron Ingot", 1) == 1, "рука забирает из лотка")
	check(printer.get_insert_space("Coal") == 0 and printer.insert_item("Coal", 1) == 0, "в принтер ничего не кладут")
	await wait_game(6.0)
	check(printer.output.get("Iron Ingot", 0) == printer.TRAY_LIMIT and printer.get_problem() == "Tray full", "лоток полон — печать стоит: %d" % printer.output.get("Iron Ingot", 0))
	check(printer.get_badge().get("State") == "full", "значок «full»")
	await ticks(2)
	check(net.processes_used == 0, "стоит — процесс свободен")

	print("== Сканер")
	check(scanner.get_insert_space("Copper Ingot") > 0, "сканер в сети принимает любой предмет")
	check(scanner.insert_item("Copper Ingot", 3) == 3, "рука положила 3 меди")
	await wait_game(1.0)
	check(net.get_amount("Copper Ingot") == 3 and scanner.input.is_empty(), "медь оцифрована: %d" % net.get_amount("Copper Ingot"))
	scanner.set_filter_item("Coal")
	check(scanner.get_insert_space("Copper Ingot") == 0 and scanner.get_insert_space("Coal") > 0, "фильтр: только уголь")

	print("== Процессов 8 на 9 принтеров")
	net.put("Copper Ingot", 300)
	var crowd: Array = []
	for n in 9:
		var crowd_printer = place("Printer", Vector2i(16 + (n % 8) * 3, 28 + floori(n / 8.0) * 2))
		crowd_printer.set_print_item("Copper Ingot")
		crowd.append(crowd_printer)
	await ticks(5)
	var working: int = crowd.filter(func(p) -> bool: return p.is_working).size()
	var waiting: Array = crowd.filter(func(p) -> bool: return p.get_problem() == "No free process")
	check(net.processes_used == 8 and working == 8, "работают 8, процессы заняты: %d / %d" % [net.processes_used, net.processes_total])
	check(waiting.size() == 1 and waiting[0] == crowd[8], "9-й (самый новый) ждёт процесса")
	check(net.get_process_text() == "Processes: 8 / 8", "строка процессов: " + net.get_process_text())
	for crowd_printer in crowd:
		crowd_printer.set_print_item("")
	await ticks(3)

	print("== Офлайн")
	gm.player.global_position = Vector2(20, 25) * 16.0 + Vector2(8, 8)
	await frames(2)
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))
	b.dismantle(Vector2i(20, 22))
	await ticks(3)
	check(not net.is_online and printer.get_signal_network() == null and printer.get_problem() == "Network offline", "ядро разобрано — сеть офлайн: " + printer.get_problem())
	check(printer.extract_item("Iron Ingot", 1) == 1, "напечатанное забрать можно и без сети")
	place("Network Core", Vector2i(20, 22))
	await ticks(3)
	check(net.is_online, "ядро вернулось — сеть онлайн")
	gm.player.global_position = Vector2(30, 28) * 16.0 + Vector2(8, 8)
	await frames(2)

	print("== Панель")
	bus.network_io_opened.emit(printer)
	await frames(3)
	check(panel.is_open() and panel.building == printer and panel.window != null, "F по принтеру открыл панель")
	check(panel.get_items().size() == root.get_node("Database").items.size(), "в выборе — все предметы игры")
	await create_timer(0.15).timeout
	var original_size: Vector2 = panel.size
	panel.size += Vector2(320, 100)
	await frames(2)
	check(is_equal_approx(panel.window.get_rect().end.x, panel.size.x - 10.0), "панель принтера прижата справа после расширения окна")
	panel.size = original_size
	panel.search = "ingot"
	check(panel.get_items().all(func(item: String) -> bool: return item.to_lower().contains("ingot")) and panel.get_items().has("Steel Ingot"), "поиск по названию")
	panel._pick("Steel Ingot")
	check(printer.print_item == "Steel Ingot", "щелчок выбрал сталь")
	panel.search = ""
	bus.network_io_opened.emit(scanner)
	await frames(3)
	check(panel.building == scanner and panel.get_items()[0] == "", "у сканера первая плитка — Any")
	await create_timer(0.15).timeout
	check(is_equal_approx(panel.window.get_rect().end.x, panel.size.x - 10.0), "панель сканера целиком в пределах экрана")
	panel._pick("")
	check(scanner.filter_item == "", "Any — любой предмет")
	bus.station_opened.emit(furnace)
	await frames(3)
	check(not panel.is_open() and gm.station_window.is_open(), "панель машины закрыла панель сканера")
	bus.network_io_opened.emit(scanner)
	await frames(3)
	check(panel.is_open() and not gm.station_window.is_open(), "и наоборот")
	panel.close()

	print("== Сохранение выбора")
	var data: Dictionary = printer.get_save_data()
	var copy = load("res://Entities/Buildings/Printer/printer.tscn").instantiate()
	copy.load_save_data(data)
	check(copy.print_item == "Steel Ingot" and copy.output.get("Iron Ingot", 0) == printer.output.get("Iron Ingot", 0), "принтер помнит предмет и лоток")
	copy.free()
	scanner.set_filter_item("Coal")
	var scanner_copy = load("res://Entities/Buildings/Scanner/scanner.tscn").instantiate()
	scanner_copy.load_save_data(scanner.get_save_data())
	check(scanner_copy.filter_item == "Coal", "сканер помнит фильтр")
	scanner_copy.free()

	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
