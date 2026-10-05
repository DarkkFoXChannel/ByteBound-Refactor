extends SceneTree

var main: Node
var gm
var bus
var inv
var buildings
var menu
var panel
var failures: int = 0

const SAVE_PATH := "user://test_wireless.sav"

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
	buildings = gm.buildings
	menu = gm.crafting_menu
	panel = gm.storage_panel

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

func place(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	buildings.place(item, cell)
	# Машина подключается проводом на своей клетке
	if buildings.get_cable(cell) == null:
		bus.add_item_to_inventory.emit("Data Cable", 1)
		buildings.place("Data Cable", cell)
	return buildings.get_building(cell)

func move_player(cell: Vector2i) -> void:
	gm.player.global_position = Vector2(cell) * 32.0 + Vector2(16, 16)
	await frames(2)

func craft(recipe: String, amount: int = 1) -> void:
	menu._select_recipe(recipe)
	menu.amount_field.value = amount
	menu._on_craftbutton_pressed()

func press_t() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_T
		event.keycode = KEY_T
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(2)

func run() -> void:
	await frames(5)
	bind()

	# Кабель над рядом машин 2x2 (клетка 16), к каждой — кабель под её левой верхней клеткой
	for x in range(4, 18):
		place("Data Cable", Vector2i(x, 21))
	var generator = place("Burner Generator", Vector2i(4, 22))
	place("Network Core", Vector2i(6, 22))
	var crate = place("Storage Crate", Vector2i(8, 22))
	place("Storage Drive", Vector2i(10, 22))
	var access_point = place("Wireless Access Point", Vector2i(12, 22))
	place("Network Terminal", Vector2i(16, 22))
	crate.add("Coal", 50)
	crate.add("Iron Ingot", 30)
	crate.add("Processor", 4)
	crate.add("Glass", 6)
	crate.add("Steel Ingot", 4)
	crate.add("Copper Wire", 10)
	generator.auto_recipe = "Burn Coal"
	generator.enqueue("Burn Wood", 1)
	await wait_game(1.0)
	var data_network = buildings.data_networks[0]
	check(data_network.is_online, "сеть онлайн")
	check(access_point.data_network == data_network, "точка доступа в сети")

	print("== Далеко от терминала, без Link")
	await move_player(Vector2i(20, 5))
	menu.open(null)
	await frames(2)
	check(menu.network == null and not menu.link_label.visible, "сети нет")
	menu._select_recipe("Iron Gear")
	check(menu.craft_hint.text == "Not enough resources", "шестерню не скрафтить: железо в сети")
	menu.close()

	print("== У терминала")
	await move_player(Vector2i(8, 12))
	menu.open(null)
	await frames(2)
	check(menu.network == data_network and menu.link_label.visible, "у терминала крафт видит сеть: " + menu.link_label.text)
	craft("Iron Gear", 3)
	check(inv.get_amount("Iron Gear") == 3, "3 шестерни в инвентаре")
	check(data_network.get_amount("Iron Ingot") == 24, "железо взято из сети: %d" % data_network.get_amount("Iron Ingot"))
	check(menu.entries.has("Network Link"), "рецепт Network Link виден")
	craft("Network Link")
	check(gm.player.equipment.is_equipped("Network Link"), "Network Link надет")
	check(data_network.get_amount("Processor") == 2, "процессоры взяты из сети")
	menu.close()

	print("== Беспроводной крафт в радиусе антенны")
	await move_player(Vector2i(20, 5))
	check(buildings.get_linked_access_point() == access_point, "Link видит точку доступа")
	menu.open(null)
	await frames(2)
	check(menu.network == data_network, "крафт по воздуху видит сеть")
	bus.add_item_to_inventory.emit("Copper Wire", 1)
	var cables_before: int = inv.get_amount("Data Cable")
	craft("Data Cable", 1)
	check(inv.get_amount("Data Cable") == cables_before + 4, "4 кабеля")
	check(inv.get_amount("Copper Wire") == 1 and data_network.get_amount("Copper Wire") == 8, "провод сначала взят из сети, свой остался")
	menu.close()

	print("== T — склад сети")
	await press_t()
	check(panel.is_open() and panel.storage == access_point, "T открыл склад через антенну")
	panel.withdraw("Iron Ingot")
	check(inv.get_amount("Iron Ingot") == 24, "железо забрано по воздуху")
	panel.deposit("Iron Ingot")
	await press_t()
	check(not panel.visible, "T закрыл склад")

	print("== Полный инвентарь — результат в сеть")
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])
	for item in ["Wood", "Stone", "Sand", "Coal"]:
		bus.add_item_to_inventory.emit(item, 1)
	check(inv.inventory_list.size() == inv.max_item_types, "типы в инвентаре заняты: %d/%d" % [inv.inventory_list.size(), inv.max_item_types])
	menu.open(null)
	await frames(2)
	var gears_before: int = data_network.get_amount("Iron Gear")
	craft("Iron Gear", 2)
	check(data_network.get_amount("Iron Gear") == gears_before + 2 and inv.get_amount("Iron Gear") == 0, "шестерни ушли в сеть")
	check(inv.inventory_list.size() == inv.max_item_types, "инвентарь не переполнен")
	menu.close()

	print("== Вне радиуса")
	await press_t()
	check(panel.is_open(), "склад открыт")
	await move_player(Vector2i(40, 10))
	await frames(2)
	check(not panel.visible, "ушёл из радиуса — окно закрылось")
	check(buildings.get_linked_access_point() == null, "связи нет")
	await press_t()
	check(not panel.visible, "T вне радиуса не открывает склад")
	menu.open(null)
	await frames(2)
	check(menu.network == null, "крафт вне радиуса без сети")
	menu.close()

	print("== Сохранение с Link")
	await move_player(Vector2i(20, 5))
	gm.save_manager.save_game()
	main.queue_free()
	await frames(2)
	spawn_main()
	await frames(5)
	bind()
	check(gm.player.equipment.is_equipped("Network Link"), "Link надет после загрузки")
	await wait_game(1.0)
	check(buildings.get_linked_access_point() != null, "после загрузки связь есть")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
