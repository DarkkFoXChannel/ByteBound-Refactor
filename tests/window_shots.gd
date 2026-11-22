extends SceneTree

# Снимки окна машины (UI/StationWindow) для проверки глазами: печь в работе, печь без выбора,
# верстак, ассемблер без шестерни, генератор, дробилка с улучшением. Не тест — запускается в окне
# (tests/run.sh window_shots), снимки — в tests/logs/shots/
var gm
var b
var bus
var station
var shots_dir: String = ""

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_window_shots.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()
	# Ошибка в снимках не должна держать окно до таймаута run.sh
	create_timer(90.0, true, false, true).timeout.connect(func() -> void: quit(1))

func frames(n: int) -> void:
	for i in n:
		await process_frame

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func shot(file_name: String, machine) -> void:
	bus.station_opened.emit(machine)
	await frames(30)
	var image: Image = root.get_texture().get_image()
	var area: Rect2 = root.get_final_transform() * station.window.get_global_rect()
	image.get_region(Rect2i(area.grow(16.0)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))).save_png(shots_dir + file_name)
	print("  shot ", file_name, " ", area)

func run() -> void:
	await frames(5)
	b = gm.buildings
	bus = root.get_node("EventBus")
	station = gm.station_window
	shots_dir = ProjectSettings.globalize_path("res://tests/logs/shots/")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	var progression: Node = root.get_tree().get_first_node_in_group("progression")
	if progression:
		progression.open_all = true
	gm.player.global_position = Vector2(36, 30) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))

	var furnace = put("Stone Furnace", Vector2i(34, 26))
	furnace.select_recipe("Copper Ingot")
	furnace.put_fuel("Coal", 9)
	furnace.put_input("Raw Copper", 6)
	furnace.output["Copper Ingot"] = 3
	Engine.time_scale = 4.0
	await create_timer(4.0).timeout
	Engine.time_scale = 1.0
	await shot("furnace.png", furnace)

	var idle = put("Stone Furnace", Vector2i(38, 26))
	idle.put_fuel("Coal", 8)
	idle.stop()
	station.viewed_product = ""
	await shot("furnace_idle.png", idle)
	station._view("Iron Ingot")
	station._rebuild()
	await shot("furnace_idle_iron.png", idle)

	var bench = put("Workbench", Vector2i(30, 26))
	bench.select_recipe("Workbench Circuit")
	bench.put_input("Copper Wire", 6)
	bench.put_input("Gold Ingot", 2)
	await frames(30)
	await shot("workbench.png", bench)

	var assembler = put("Assembler", Vector2i(38, 30))
	assembler.select_recipe("Motor")
	assembler.put_input("Copper Wire", 8)
	assembler.put_input("Iron Ingot", 2)
	await shot("assembler.png", assembler)

	var generator = put("Burner Generator", Vector2i(34, 30))
	generator.put_input("Wood", 12)
	await shot("generator.png", generator)

	var crusher = put("Crusher", Vector2i(30, 30))
	crusher.select_recipe("Crushed Copper")
	crusher.install_upgrade("Motor")
	crusher.put_input("Raw Copper", 5)
	await shot("crusher.png", crusher)

	for cell in [Vector2i(30, 34), Vector2i(31, 34), Vector2i(30, 35), Vector2i(31, 35)]:
		gm.world.deposits.set_deposit(cell, "Copper Deposit", 1000)
	var drill = put("Electric Drill", Vector2i(30, 34))
	await shot("drill.png", drill)
	quit(0)
