extends SceneTree

# Эры (модуль Progression): на старте открыта ручная эра, индустриальная — с первой шестерёнкой,
# цифровая — с первым процессором или с уже стоящей постройкой этой эры. Меню построек, верстак
# и книга рецептов прячут закрытое; без модуля открыто всё
var main: Node
var gm
var bus
var db
var progression
var menu
var failures: int = 0
var opened: Array = []

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_progression.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	if FileAccess.file_exists(gm.save_manager.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gm.save_manager.save_path))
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

func category_names() -> Array:
	var names: Array = []
	for index in menu.get_visible_categories():
		names.append(db.build_categories[index][0])
	return names

func run() -> void:
	await frames(10)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	progression = main.get_node("Progression")
	menu = main.get_node("UI/BuildMenu")
	bus.stage_opened.connect(func(stage: String) -> void: opened.append(stage))
	var inv = gm.player.inventory
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])
	inv.discovered_items.clear()
	await frames(2)

	print("== Старт без верстака, бронзы и пара")
	check(progression.is_stage_open("manual") and not progression.is_stage_open("industrial") and not progression.is_stage_open("digital"), "машины второго этапа ещё закрыты")
	check(not db.is_item_open("Workbench") and db.is_item_open("Stone Furnace") and db.is_item_open("Assembler"), "печь и сборщик открыты, верстак скрыт")
	check(db.is_item_open("Burner Generator") and db.is_item_open("Electric Drill") and db.is_item_open("Conveyor Belt"), "для первой линии шестерня не нужна")
	check(not db.is_item_open("Robot Arm") and not db.is_item_open("Network Core") and not db.is_item_open("Boiler"), "рука, ядро сети и котёл закрыты")
	check(category_names() == ["Mining", "Logistics", "Production", "Power", "Base"], "видны вкладки для первой линии: %s" % [category_names()])
	check(menu.get_category_items(2) == ["Stone Furnace", "Assembler"], "в производстве две стартовые машины")

	print("== Первая шестерня открывает индустриальную эру")
	bus.add_item_to_inventory.emit("Iron Gear", 1)
	await frames(3)
	check(progression.is_stage_open("industrial") and opened.has("industrial"), "индустриальная эра открылась, сигнал пришёл")
	check(db.is_item_open("Robot Arm") and db.is_item_open("Crusher") and not db.is_item_open("Steam Turbine"), "рука и дробилка открыты независимо от пара")
	check(category_names().has("Power") and category_names().has("Logistics") and not category_names().has("Network"), "появились Power и Logistics, Network ещё нет: %s" % [category_names()])
	menu.toggle(menu.get_visible_categories()[0])
	check(menu.is_open(), "первая видимая вкладка открывается")
	menu.toggle(menu.active)

	print("== Сборщик не предлагает цифровое до цифровой эры")
	var b = gm.buildings
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(30, 44):
		for y in range(22, 36):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	bus.add_item_to_inventory.emit("Copper Ingot", 1)
	bus.add_item_to_inventory.emit("Iron Ingot", 2)
	b.place("Assembler", Vector2i(34, 26))
	var bench = b.get_building(Vector2i(34, 26))
	bench.interact()
	await frames(2)
	var station = gm.station_window
	check(station.machine == bench and not station.get_recipes().has("Assemble Network Link"), "в сборщике нет Network Link: %s" % [station.get_recipes()])

	print("== Процессор открывает цифровую эру")
	bus.add_item_to_inventory.emit("Processor", 1)
	await frames(3)
	check(progression.is_stage_open("digital") and opened.has("digital"), "цифровая эра открылась")
	check(category_names().has("Network"), "появилась вкладка Network")
	check(station.get_recipes().has("Assemble Network Link"), "в сборщике появился Network Link")
	station.close()

	print("== Стоящая постройка открывает эру (старые сохранения)")
	inv.discovered_items.clear()
	check(not progression.is_stage_open("digital"), "без процессора и построек цифровая эра закрыта")
	var core = b.create_building("Network Core", Vector2i(38, 30))
	b._add_building(core)
	check(progression.is_stage_open("digital"), "ядро сети стоит — цифровая эра открыта")

	print("== Всё открыто")
	progression.open_all = true
	check(db.is_item_open("Scanner") and db.is_item_open("Battery"), "open_all открывает всё")

	print("FAILURES: ", failures)
	quit(failures)
