extends SceneTree

# Верхняя панель: одна панель, разделы энергии, процессов и склада появляются по ступеням, числа и цвета, подсказка;
# колокольчик тревог (Building.get_alert): счёт, список, слежка за постройкой, Esc
var main: Node
var gm
var bus
var b
var bar
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_top_bar.sav"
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

func refresh() -> void:
	await ticks(3)
	bar._refresh()
	await frames(1)

func text(id: String) -> String:
	return bar.sections[id]["Label"].text if bar.sections.has(id) else ""

func color(id: String) -> Color:
	return bar.sections[id]["Label"].label_settings.font_color

func key(code: int) -> void:
	for is_pressed in [true, false]:
		var event := InputEventKey.new()
		event.pressed = is_pressed
		event.keycode = code
		event.physical_keycode = code
		Input.parse_input_event(event)
		await frames(2)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	b = gm.buildings
	bar = main.get_node("UI/TopBar")
	gm.player.global_position = Vector2(30, 28) * 16.0 + Vector2(8, 8)
	for x in range(14, 50):
		for y in range(14, 44):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	await refresh()

	print("== Пустой мир")
	check(bar.sections.is_empty() and bar.bell.visible and bar.bell_count.text == "", "построек нет — только колокольчик без числа")
	var indicators = main.get_node("MachineBadges")
	check(not indicators.show_all, "Мир по умолчанию без постоянных значков")
	await key(KEY_ALT)
	check(indicators.show_all, "Alt включает все значки")
	await key(KEY_ALT)
	check(not indicators.show_all, "Alt скрывает общий слой")
	var overview = main.get_node("UI/RecipeBook")
	await key(KEY_P)
	check(overview.visible and not overview.energy, "P открывает производство")
	await key(KEY_ESCAPE)
	check(not overview.visible and not paused, "Esc закрывает статистику без паузы")

	print("== Энергия")
	var generator = put("Burner Generator", Vector2i(16, 22))
	await refresh()
	check(bar.order == ["energy"] and text("energy") == "0/0 W", "первая постройка на энергии — раздел энергии: " + text("energy"))
	generator.put_input("Coal", 20)
	generator.enqueue("Burn Coal", 20)
	var furnace = put("Electric Furnace", Vector2i(20, 22))
	load_machine(furnace, "Electric Iron Ingot", 50)
	await refresh()
	check(text("energy") == "%d/%d W" % [roundi(b.networks[0].demand), roundi(b.networks[0].supply)] and color("energy") == Color("eef1f7"), "нужно / есть: " + text("energy"))
	for x in [24, 28, 32]:
		load_machine(put("Electric Furnace", Vector2i(x, 22)), "Electric Iron Ingot", 50)
	await refresh()
	check(color("energy") == Color("ef6a4c") and bar.sections["energy"]["Tip"].contains(gm.settings.menu_text("замедляет", "slow down")), "не хватает — красным, в подсказке почему: " + text("energy"))
	await ticks(65)
	await refresh()
	var stats: Dictionary = b.history.report("power", 30)
	check(stats.peak == 160.0 and stats.rates["Electric Furnace"].y > 0.0, "Спрос печей виден в статистике")
	check(not bar.sections["energy"]["Tip"].contains("Electric Furnace"), "Нет перечня машин при наведении")
	bus.statistics_requested.emit(true)
	await frames(2)
	check(overview.energy and overview.names.has("Electric Furnace"), "Раздел энергетики показывает потребителей")
	check(overview.grid_now == Vector2(40, 40) and overview.installed_watts == 40 and text("energy") == "160/40 W", "сеть показывает фактические ватты, верхняя панель сохраняет потребность и мощность")
	overview.close()
	bar._on_section_hovered("energy", true)
	check(bar.tip != null and bar.hovered_section == "energy", "наведение — подсказка под разделом")
	bar._on_section_hovered("energy", false)
	check(bar.tip == null, "ушёл — подсказка пропала")
	for x in [24, 28, 32]:
		b.get_building(Vector2i(x, 22)).queue.clear()

	print("== Сеть: процессы и склад")
	put("Network Core", Vector2i(16, 26))
	await refresh()
	check(bar.order == ["energy"], "ядро без CPU и накопителя — новых разделов нет")
	put("CPU", Vector2i(20, 26))
	await refresh()
	check(bar.order == ["energy", "processes"] and text("processes") == "0/8", "первый CPU — раздел процессов: " + text("processes"))
	var drive = put("Storage Drive", Vector2i(24, 26))
	await refresh()
	check(bar.order == ["energy", "processes", "storage"] and text("storage") == "0%" and bar.sections["storage"]["Tip"].contains("No disks"), "первый накопитель — раздел склада, дисков нет")
	drive.add("Data Disk 1K", 1)
	b.data_network.put("Iron Ingot", 512)
	await refresh()
	check(text("storage") == "50%", "склад заполнен наполовину: " + text("storage"))
	var xs: Array = []
	var in_panel: bool = bar.bell.get_parent() == bar.summary
	for id in bar.order:
		xs.append(bar.sections[id]["Section"].position.x)
		in_panel = in_panel and bar.sections[id]["Section"].get_parent() == bar.summary
	xs.append(bar.bell.position.x)
	check(in_panel and xs[0] == 0.0 and xs[1] < xs[2] and xs[2] < xs[3], "одна панель: разделы в ряд слева направо, колокольчик последним")
	check(is_equal_approx(bar.bell.position.x + bar.bell.size.x, bar.panel.size.x) and absf(bar.panel.position.x + bar.panel.size.x / 2.0 - bar.size.x / 2.0) < 1.0, "панель по разделам, по центру сверху")
	check(bar.sections["energy"]["Icon"].texture == load("res://UI/Theme/Phosphor/lightning-bold.svg") and bar.bell_icon.texture == load("res://UI/Theme/Phosphor/bell-bold.svg"), "молния и колокольчик Phosphor")

	print("== Тревоги")
	var printer = put("Printer", Vector2i(28, 30))
	printer.set_print_item("Copper Ingot")
	await refresh()
	check(printer.get_alert() == "No Copper Ingot in network" and bar.bell_count.text == "1", "принтер без меди — тревога, на колокольчике 1")
	printer.set_print_item("Iron Ingot")
	await ticks(30)
	await refresh()
	check(printer.get_alert() == "" and bar.bell_count.text == "", "полный лоток или печать — не тревога: " + printer.get_problem())
	printer.set_print_item("Copper Ingot")
	var scanner = put("Scanner", Vector2i(32, 30))
	await ticks(2)
	check(scanner.insert_item("Coal", 3) == 3, "рука положила уголь в сканер")
	# Диск забит доверху: сканеру некуда класть
	b.data_network.put("Coal", 1000)
	await refresh()
	check(scanner.get_alert() == "Network storage full" and bar.alerts.size() == 2, "сканеру некуда класть — вторая тревога: %d" % bar.alerts.size())
	bar.toggle_list()
	await frames(2)
	check(bar.is_list_open() and bar.list_panel.get_child_count() >= 2, "щелчок по колокольчику — список")
	bar.track(printer)
	await frames(2)
	check(bar.tracked == printer, "щелчок по строке — слежка за принтером")
	b.data_network.take("Coal", 500)
	b.data_network.put("Copper Ingot", 5)
	await refresh()
	check(bar.tracked == null and bar.alerts.size() <= 1, "медь появилась — тревога ушла, слежка снята")
	await key(KEY_ESCAPE)
	check(not bar.is_list_open() and not main.get_node("UI/PauseMenu").visible, "Esc закрыл список, а не открыл меню")

	print("== Карта прячет панель")
	gm.camera.set_map_view(true)
	await frames(2)
	check(not bar.visible, "на карте панели нет")
	gm.camera.set_map_view(false)
	await frames(2)
	check(bar.visible, "вернулся — панель снова видна")

	print("FAILURES: ", failures)
	quit(failures)
