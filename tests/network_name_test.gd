extends SceneTree

# Имя сети в ядре, подсказки без строк про провода, «F use» только там, где F что-то делает,
# ввод имени не двигает игрока и не нажимает игровые клавиши
var main: Node
var gm
var bus
var b
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_netname.sav"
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

# Строка «Network: …» из блока сетей подсказки
func net(building) -> String:
	for line in building.get_network_text().split("\n"):
		if line.begins_with("Network:"):
			return line
	return ""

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
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 16)
	for x in range(28, 50):
		for y in range(18, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	await frames(2)
	var panel = main.get_node("UI/NetworkPanel")

	print("== Имя сети")
	# Клетка 16: машины 2x2 в ряд, кабель под их верхним рядом; турбины пака 6x4, котёл 4x2
	for x in range(30, 40):
		put("Data Cable", Vector2i(x, 20))
	var gen = put("Burner Generator", Vector2i(30, 20))
	var core = put("Network Core", Vector2i(32, 20))
	var crate = put("Storage Crate", Vector2i(34, 20))
	var furnace = put("Electric Furnace", Vector2i(36, 20))
	gen.enqueue("Burn Wood", 1)
	await ticks(10)
	check(core.data_network.is_online, "сеть онлайн")
	check(core.network_name == "Network 1", "первое ядро — Network 1: %s" % core.network_name)
	check(net(crate) == "Network: Network 1", "ящик: строка сети %s" % net(crate))
	check(not crate.get_info().contains("Part of"), "у ящика больше нет «Part of the data network»")
	check(net(furnace) == "Network: Network 1", "печь в сети")
	var lone = put("Stone Furnace", Vector2i(46, 20))
	# сети пересобраны — онлайн они снова со следующего такта
	await ticks(2)
	check(net(lone) == "", "постройка вне сети — ничего")
	check(net(gen) == "Network: Network 1", "генератор на дата-кабеле тоже в сети: %s / %s" % [net(gen), gen.data_network])
	put("Data Cable", Vector2i(30, 26))
	var core2 = put("Network Core", Vector2i(30, 26))
	check(core2.network_name == "Network 2", "ядро отдельной сети — Network 2: %s" % core2.network_name)
	await ticks(2)
	check(net(core2) == "Network: Network 2", "отдельная сеть данных со своим именем, энергия у неё общая")

	print("== F только там, где есть действие")
	for x in [35, 36]:
		put("Pipe", Vector2i(x, 29))
	var turbine = put("Steam Turbine", Vector2i(30, 29))
	var boiler = put("Boiler", Vector2i(36, 29))
	var solar = put("Solar Panel", Vector2i(40, 29))
	check(not turbine.can_interact() and not solar.can_interact() and not b.get_cable(Vector2i(30, 20)).can_interact() and not b.get_pipe(Vector2i(35, 29)).can_interact(), "турбина, панель, провод, труба: F нет")
	check(boiler.can_interact() and furnace.can_interact() and crate.can_interact() and core.can_interact() and gen.can_interact() and lone.can_interact(), "котёл, печи, ящик, ядро, генератор: F есть")
	check(not boiler.get_status_text().contains("pipe") and boiler.get_status_text().contains("Tank: Water"), "котёл: свой бак подписан, про трубу ни слова")

	print("== Блок сети: Network, Energy, Storage")
	# Турбина 6x4 стоит нижним рядом на продолжении кабеля
	for x in range(40, 44):
		put("Data Cable", Vector2i(x, 20))
	var turbine2 = put("Steam Turbine", Vector2i(40, 17))
	await ticks(2)
	var cable_text: String = b.get_cable(Vector2i(34, 20)).get_network_text()
	print("  дата-кабель: ", cable_text.replace("\n", " | "))
	print("  турбина: ", turbine2.get_network_text().replace("\n", " | "))
	check(net(turbine2) == "Network: Network 1", "турбина на дата-кабеле показывает сеть")
	check(turbine2.data_network == core.data_network and turbine2 in core.data_network.endpoints, "турбина на дата-кабеле — часть сети Network 1")
	check(turbine2.data_network != core2.data_network and turbine2.network == core2.network, "сеть данных у турбины своя, а энергия общая со всеми")
	check(turbine2.get_network_text().contains("Energy: ") and not turbine2.get_status_text().contains("Grid"), "у турбины энергия сети в блоке, старой строки Grid нет")
	check(cable_text.begins_with("Network: Network 1\nStorage: ") and not cable_text.contains("Energy") and cable_text.contains("\nStorage: 0 / 8 types   0 / 800 items"), "дата-кабель: имя и склад, энергии по нему нет")
	check(not furnace.get_network_text().contains("Energy") and not furnace.get_network_text().contains("Storage"), "у потребителя только имя сети (у него своё Power %)")
	check(gen.get_network_text().contains("Energy: ") and not crate.get_network_text().contains("Storage"), "у генератора энергия, у ящика склада сети нет (свои лимиты)")
	check(core.get_network_text().contains("Energy: ") and core.get_network_text().contains("Storage: "), "у ядра и энергия, и склад")
	check(not turbine.get_network_text().contains("Network"), "турбина без провода — ни сети, ни энергии")
	put("Solar Panel", Vector2i(42, 26))
	var battery = put("Battery", Vector2i(44, 26))
	await ticks(5)
	print("  батарея: ", (battery.get_info() + "\n" + battery.get_network_text()).replace("\n", " | "))
	check(battery.rate >= 1.0 and battery.get_info().contains("Charging +") and battery.get_info().contains("full in"), "батарея заряжается от общей сети: " + battery.get_info().replace("\n", " | "))
	check(net(battery) == "" and battery.get_network_text().begins_with("Energy: ") and battery.get_network_text().contains("Batteries"), "батарея не на дата-кабеле: без имени сети, но с общей энергией")
	battery.rate = -40.0
	battery.charge = 3000.0
	check(battery.get_info().contains("Discharging 40 W, empty in 75 s"), "батарея: разряжается, пустая через 75 s")

	print("== Окно ядра и ввод имени")
	var pos: Vector2 = gm.player.global_position
	var items_before: int = gm.player.inventory.get_amount("Data Cable") + gm.player.inventory.get_amount("Pipe")
	await ticks(2)
	core.interact()
	await frames(2)
	check(panel.visible and panel.name_edit.text == "Network 1", "F по ядру открыл окно с именем")
	check(panel.status_label.text.contains("Energy: ") and panel.status_label.text.contains("Storage: ") and not panel.status_label.text.contains("Network:"),"в окне состояние сети: %s" % panel.status_label.text.replace("\n", " | "))
	panel.name_edit.grab_focus()
	await frames(1)
	check(gm.is_typing(), "поле ввода в фокусе")
	# В имени клавиши игры: F X Q C T M и WASD
	await type_text("Fox Base CTQM wasd")
	await key(KEY_ENTER, 0)
	await frames(2)
	check(core.network_name == "Fox Base CTQM wasd", "Enter сохранил имя: %s" % core.network_name)
	check(not gm.is_typing() and panel.visible, "после Enter ввод закончен, окно открыто")
	check(gm.player.global_position.distance_to(pos) < 0.5, "игрок не сдвинулся от WASD в поле")
	check(not gm.crafting_menu.visible and not gm.storage_panel.visible and not gm.camera.is_map_view, "C, T, M не открыли окна")
	check(b.get_building(Vector2i(32, 20)) == core and gm.player.inventory.get_amount("Data Cable") + gm.player.inventory.get_amount("Pipe") == items_before, "X и Q ничего не сделали")
	check(net(crate) == "Network: Fox Base CTQM wasd", "ящик показывает новое имя")
	check(net(core2) == "Network: Network 2", "другая сеть не переименовалась")

	var core3 = put("Network Core", Vector2i(38, 20))
	check(core3.network_name == "Fox Base CTQM wasd", "второе ядро на этой сети взяло её имя")
	panel.name_edit.grab_focus()
	await frames(1)
	await type_text("Zed")
	await key(KEY_ESCAPE, 0)
	await frames(2)
	check(not panel.visible and core.network_name == "Zed" and core3.network_name == "Zed", "Esc закрыл окно, имя применено ко всем ядрам сети")
	panel.open(core)
	panel.name_edit.grab_focus()
	panel.name_edit.text = "   "
	panel.name_edit.release_focus()
	check(core.network_name == "Zed" and panel.name_edit.text == "Zed", "пустое имя не принимается")
	panel.close()
	await ticks(3)
	Input.action_press("move_right")
	await ticks(5)
	Input.action_release("move_right")
	check(gm.player.global_position.x > pos.x, "после закрытия окна игрок снова ходит")

	print("== Сохранение")
	var saved: Array = b.get_save_data()
	clear_all()
	b.load_save_data(saved)
	await frames(2)
	check(b.get_building(Vector2i(32, 20)).network_name == "Zed" and b.get_building(Vector2i(30, 26)).network_name == "Network 2", "имена сетей сохранились")
	clear_all()
	b.load_save_data([{Item = "Data Cable", Cell = Vector2i(32, 20), Data = {}}, {Item = "Network Core", Cell = Vector2i(32, 20), Data = {}}])
	await frames(2)
	check(b.get_building(Vector2i(32, 20)).network_name == "Network 1", "ядро из старого сохранения получило имя")

	print("FAILURES: ", failures)
	quit(failures)
