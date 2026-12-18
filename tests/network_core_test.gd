extends SceneTree

# Ядро сети и его окно, подсказки без строк про провода, «F use» только там, где F что-то делает,
# ввод в поле поиска склада не двигает игрока и не нажимает игровые клавиши
var main: Node
var gm
var bus
var b
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_netcore.sav"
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

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func key(code: int, unicode: int) -> void:
	for is_pressed in [true, false]:
		var event := InputEventKey.new()
		event.pressed = is_pressed
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode if is_pressed else 0
		Input.parse_input_event(event)
		await ticks(2)

func type_text(text: String) -> void:
	for n in text.length():
		var c: String = text[n]
		var code: int = KEY_SPACE if c == " " else c.to_upper().unicode_at(0)
		await key(code, c.unicode_at(0))

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	b = gm.buildings
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 16)
	for x in range(28, 50):
		for y in range(16, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	await frames(2)
	var panel = main.get_node("UI/NetworkPanel")

	print("== Ядро и сеть")
	var gen = put("Burner Generator", Vector2i(30, 20))
	var core = put("Network Core", Vector2i(32, 20))
	var drive = put("Storage Drive", Vector2i(34, 20))
	var printer = put("Printer", Vector2i(36, 20))
	var terminal = put("Network Terminal", Vector2i(38, 20))
	gen.put_input("Coal", 5)
	gen.enqueue("Burn Coal", 5)
	await ticks(10)
	check(core.data_network.is_online, "сеть онлайн")
	check(core.get_network_text().contains("Energy: ") and core.get_network_text().contains("Storage: ") and core.get_network_text().contains("Processes: "), "у ядра энергия, склад и процессы: " + core.get_network_text().replace("\n", " | "))
	check(drive.get_network_text() == "" and not drive.get_info().contains("Part of"), "у накопителя строк сети нет (свои лимиты)")
	check(not printer.get_network_text().contains("Energy") and not printer.get_network_text().contains("Storage"), "у принтера строк сети нет (у него своё Power %)")
	check(terminal.get_network_text().begins_with("Storage: "), "у терминала — склад сети")
	check(gen.get_network_text().contains("Energy: ") and gen.data_network == null, "у генератора энергия, в сеть данных он не входит")

	print("== F только там, где есть действие")
	for x in [35, 36]:
		put("Pipe", Vector2i(x, 29))
	var turbine = put("Steam Turbine", Vector2i(30, 29))
	var boiler = put("Boiler", Vector2i(36, 29))
	var solar = put("Solar Panel", Vector2i(40, 29))
	var cpu = put("CPU", Vector2i(44, 20))
	var lone = put("Stone Furnace", Vector2i(46, 24))
	check(not turbine.can_interact() and not solar.can_interact() and not cpu.can_interact() and not b.get_pipe(Vector2i(35, 29)).can_interact(), "турбина, панель, CPU, труба: F нет")
	check(boiler.can_interact() and printer.can_interact() and drive.can_interact() and core.can_interact() and gen.can_interact() and lone.can_interact(), "котёл, печь, принтер, накопитель, ядро, генератор: F есть")
	check(not boiler.get_status_text().contains("pipe") and boiler.get_status_text().contains("Tank: Water"), "котёл: свой бак подписан, про трубу ни слова")
	put("Solar Panel", Vector2i(42, 26))
	var battery = put("Battery", Vector2i(44, 26))
	await ticks(5)
	check(battery.rate >= 1.0 and battery.get_info().contains("Charging +") and battery.get_info().contains("full in"), "батарея заряжается от общей сети: " + battery.get_info().replace("\n", " | "))
	check(battery.get_network_text().begins_with("Energy: ") and battery.get_network_text().contains("Batteries"), "у батареи общая энергия в блоке")
	battery.rate = -40.0
	battery.charge = 3000.0
	check(battery.get_info().contains("Discharging 40 W, empty in 75 s"), "батарея: разряжается, пустая через 75 s")

	print("== Окно ядра")
	core.interact()
	await frames(2)
	check(panel.visible and panel.status_label.text.contains(gm.settings.menu_text("Энергия: ", "Energy: ")) and panel.status_label.text.contains(gm.settings.menu_text("Склад: ", "Storage: ")) and panel.status_label.text.contains(gm.settings.menu_text("Процессы: ", "Processes: ") + "0 / 8"), "F по ядру: состояние сети — " + panel.status_label.text.replace("\n", " | "))
	check(panel.get_node_or_null("%NameEdit") == null, "имени сети больше нет")
	await key(KEY_ESCAPE, 0)
	await frames(2)
	check(not panel.visible, "Esc закрыл окно ядра")

	print("== Ввод в поле поиска склада")
	var pos: Vector2 = gm.player.global_position
	var storage = gm.storage_panel
	terminal.interact()
	await frames(2)
	storage.search_field.grab_focus()
	await frames(1)
	check(gm.is_typing(), "поле поиска в фокусе")
	var items_before: int = gm.player.inventory.get_amount("Pipe")
	# В тексте клавиши игры: F X Q C T M и WASD
	await type_text("Fox CTQM wasd")
	await frames(2)
	check(storage.search_field.text == "Fox CTQM wasd", "текст набран: " + storage.search_field.text)
	check(gm.player.global_position.distance_to(pos) < 0.5, "игрок не сдвинулся от WASD в поле")
	check(not main.get_node("UI/RecipeBook").is_open and not gm.camera.is_map_view and storage.visible, "C, T, M не открыли и не закрыли окна")
	check(b.get_building(Vector2i(32, 20)) == core and gm.player.inventory.get_amount("Pipe") == items_before, "X и Q ничего не сделали")
	await key(KEY_ESCAPE, 0)
	await frames(2)
	check(not gm.is_typing() and storage.visible, "Esc снял фокус, окно осталось")
	await key(KEY_ESCAPE, 0)
	await frames(2)
	check(not storage.visible, "второй Esc закрыл окно")
	Input.action_press("move_right")
	await ticks(5)
	Input.action_release("move_right")
	check(gm.player.global_position.x > pos.x, "после закрытия окна игрок снова ходит")

	print("FAILURES: ", failures)
	quit(failures)
