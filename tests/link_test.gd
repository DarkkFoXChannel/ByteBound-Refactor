extends SceneTree

# Network Link: T открывает склад сети откуда угодно через терминал на базе. Крафт склада сети
# не касается — сырьё только из кармана
var main: Node
var gm
var bus
var inv
var buildings
var menu
var panel
var failures: int = 0

const SAVE_PATH := "user://test_link.sav"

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
	return buildings.get_building(cell)

func move_player(cell: Vector2i) -> void:
	gm.player.global_position = Vector2(cell) * 32.0 + Vector2(16, 16)
	await frames(2)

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

	# Проводов нет: постройки сети где угодно, сеть одна
	var generator = place("Burner Generator", Vector2i(4, 22))
	place("Network Core", Vector2i(6, 22))
	var drive = place("Storage Drive", Vector2i(10, 22))
	drive.add("Data Disk 4K", 2)
	var terminal = place("Network Terminal", Vector2i(16, 22))
	generator.put_input("Coal", 50)
	generator.enqueue("Burn Coal", 50)
	await wait_game(1.0)
	var data_network = buildings.data_network
	for entry in [["Iron Ingot", 30], ["Copper Wire", 10]]:
		data_network.put(entry[0], entry[1])
	check(data_network.is_online and data_network.get_amount("Iron Ingot") == 30, "сеть онлайн, на складе железо")

	print("== Крафт берёт только из кармана")
	await move_player(Vector2i(8, 12))
	menu.open(null)
	await frames(2)
	menu._select_recipe("Iron Gear")
	check(menu.craft_hint.text == "Not enough resources" and menu.craft_button.disabled, "у терминала шестерню не скрафтить: железо только в сети")
	menu.close()
	check(not "network" in menu.logic, "у логики крафта нет сети")

	print("== Без Link")
	await move_player(Vector2i(40, 10))
	await press_t()
	check(not panel.visible, "без Link T склад не открывает")
	check(buildings.get_link_terminal() == null, "связи нет")
	bus.add_item_to_inventory.emit("Network Link", 1)
	main.get_node("UI/ItemTransfer").equip_from_pocket("Network Link")
	check(gm.player.equipment.is_equipped("Network Link"), "Network Link надет щелчком из кармана")

	print("== T откуда угодно")
	check(buildings.get_link_terminal() == terminal, "Link видит терминал издалека")
	await press_t()
	check(panel.is_open() and panel.storage == terminal and panel.is_remote, "T открыл склад сети")
	panel.withdraw("Iron Ingot")
	check(inv.get_amount("Iron Ingot") == 30 and data_network.get_amount("Iron Ingot") == 0, "железо забрано издалека")
	panel.deposit("Iron Ingot")
	check(data_network.get_amount("Iron Ingot") == 30, "и положено обратно")
	await move_player(Vector2i(60, 40))
	await frames(2)
	check(panel.visible, "ушёл ещё дальше — окно не закрылось")
	await press_t()
	check(not panel.visible, "T закрыл склад")

	print("== Терминал рядом без Link-режима")
	await move_player(Vector2i(8, 12))
	terminal.interact()
	await frames(2)
	check(panel.is_open() and not panel.is_remote, "F по терминалу — обычное окно")
	await move_player(Vector2i(40, 10))
	await frames(2)
	check(not panel.visible, "ушёл от терминала — окно закрылось")

	print("== Без терминала или ядра")
	generator.queue.clear()
	await wait_game(1.0)
	check(not data_network.is_online and buildings.get_link_terminal() == null, "сеть без энергии — связи нет")
	await press_t()
	check(not panel.visible, "T при офлайн-сети склад не открывает")
	generator.put_input("Coal", 50)
	generator.enqueue("Burn Coal", 50)
	await wait_game(1.0)
	check(buildings.get_link_terminal() == terminal, "энергия вернулась — связь есть")

	print("== Сохранение с Link")
	gm.save_manager.save_game()
	main.queue_free()
	await frames(2)
	spawn_main()
	await frames(5)
	bind()
	check(gm.player.equipment.is_equipped("Network Link"), "Link надет после загрузки")
	await wait_game(1.0)
	check(buildings.get_link_terminal() != null, "после загрузки связь есть")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
