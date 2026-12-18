extends "res://tests/first_line_test.gd"

# Повторяем обычный путь через печь и сборщик без деревьев и запасов Wood.
const SITE := Vector2i(36, 26)
var main: Node
var bus

func _initialize() -> void:
	gm = root.get_node("GameManager")
	db = root.get_node("Database")
	bus = root.get_node("EventBus")
	gm.save_manager.save_path = "user://test_forestry.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	if gm.save_manager.has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gm.save_manager.save_path))
	spawn()
	run.call_deferred()

func spawn() -> void:
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)

func frames() -> void:
	for i in 6:
		await process_frame

func run() -> void:
	await frames()
	world = gm.world
	buildings = gm.buildings
	inv = gm.player.inventory
	station = gm.station_window
	world.gather_layer.clear()
	world.respawn_interval = 9999.0
	world.deposits.clear_deposits()
	var menu = main.get_node("UI/BuildMenu")
	check(not menu.get_category_items(4).has("Forestry"), "лесное хозяйство закрыто до шестерни")
	Engine.time_scale = 6.0
	bus.add_item_to_inventory.emit("Stone", 30)
	bus.add_item_to_inventory.emit("Raw Iron", 8)
	bus.add_item_to_inventory.emit("Raw Copper", 3)
	bus.add_item_to_inventory.emit("Coal", 6)
	var furnace := build("Stone Furnace", SITE + Vector2i(-7, 0))
	open_at(furnace)
	station.deposit("Coal", 3)
	station.close()
	await produce(furnace, "Copper Ingot", 3)
	await produce(furnace, "Iron Ingot", 8)
	var generator := build("Burner Generator", SITE + Vector2i(-7, -3))
	open_at(generator)
	station.deposit("Coal", 3)
	station.close()
	var assembler := build("Assembler", SITE + Vector2i(-4, -3))
	await produce(assembler, "Iron Gear", 1)
	check(menu.get_category_items(4).has("Forestry") and not inv.discovered_items.has("Wood"), "первая шестерня открыла Forestry в Base без дерева")
	var farm = build("Forestry", SITE)
	check(inv.inventory_list.is_empty() and farm.size == Vector2i(5, 3) and buildings.get_building(SITE + Vector2i(4, 2)) == farm, "цена списана, занято 5×3")
	farm.set_physics_process(false)
	check(not farm.can_interact() and farm.get_takeable_items().is_empty(), "новая посадка ничего не выдаёт")
	farm._physics_process(farm.INTERVAL * 2.5)
	check(farm.get_extractable("Wood") == 2 and farm.extract_item("Stone", 1) == 0, "две рубки без топлива и саженцев")
	world._on_cell_interaction(farm.global_position)
	check(inv.get_amount("Wood") == 2 and farm.wood == 0, "F забирает весь запас")
	farm._physics_process(farm.INTERVAL * 12.455)
	if DisplayServer.get_name() != "headless":
		await create_timer(3.0).timeout
		stand(SITE + Vector2i(6, 1))
		gm.camera.offset = Vector2(-60, -8)
		gm.camera.zoom_level = 5
		gm.camera.snap_to_player()
		await frames()
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://tests/logs/shots/")
		DirAccess.make_dir_recursive_absolute(path)
		check(root.get_texture().get_image().save_png(path + "forestry.png") == OK, "снимок фермы")
	var saved: Dictionary = farm.get_save_data()
	bus.add_item_to_inventory.emit("Sapling", 2)
	build("Sapling", SITE + Vector2i(6, 0))
	check(gm.save_manager.save_game(false), "сохранение")
	main.queue_free()
	await frames()
	spawn()
	main.get_node("Game/World").process_mode = Node.PROCESS_MODE_DISABLED
	await frames()
	world = gm.world
	buildings = gm.buildings
	inv = gm.player.inventory
	farm = buildings.get_building(SITE)
	check(farm.get_save_data() == saved and farm.wood == 12, "рост всех деревьев и запас восстановлены")
	check(inv.get_amount("Sapling") == 1 and buildings.get_building(SITE + Vector2i(6, 0)) != null, "сохранились старые саженцы в мире и кармане")
	farm._physics_process(1000.0)
	var full: Dictionary = farm.get_save_data()
	farm._physics_process(1000.0)
	check(farm.wood == farm.CAPACITY and full == farm.get_save_data(), "полный запас останавливает цикл")
	var space: int = inv.get_free_space("Wood")
	bus.add_item_to_inventory.emit("Wood", space)
	farm.interact()
	buildings.dismantle(SITE)
	check(farm.wood == farm.CAPACITY and buildings.get_building(SITE) == farm, "нет места для сбора и разборки — ничего не пропало")
	bus.remove_item_from_inventory.emit("Wood", space)
	farm.set_physics_process(false)
	world.process_mode = Node.PROCESS_MODE_INHERIT
	bus.add_item_to_inventory.emit("Robot Arm", 1)
	bus.add_item_to_inventory.emit("Conveyor Belt", 1)
	var arm := build("Robot Arm", SITE + Vector2i(2, 3), Vector2i.DOWN)
	var belt := build("Conveyor Belt", SITE + Vector2i(2, 4), Vector2i.DOWN)
	await create_timer(0.9).timeout
	check(belt.get_stock("Wood") == 1 and farm.wood == farm.CAPACITY - 1, "рука выложила бревно на ленту")
	arm.set_physics_process(false)
	farm._physics_process(farm.INTERVAL)
	check(farm.wood == farm.CAPACITY, "после выгрузки рубка продолжилась")
	buildings.dismantle(SITE + Vector2i(4, 2))
	check(buildings.get_building(SITE) == null and inv.has_items(db.get_build_cost("Forestry")) and inv.get_amount("Wood") == 2 + farm.CAPACITY, "возврат материалов и всего запаса")
	print("FAILURES: ", failures)
	quit(failures)
