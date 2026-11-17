extends SceneTree

# Отражение: обычный и отражённый бур с лентами под жёлобом, котёл, призрак бура и метка жёлоба
var gm
var b
var bus

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_mirror.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func put(item: String, cell: Vector2i, direction: Vector2i = Vector2i.RIGHT):
	bus.add_item_to_inventory.emit(item, 1)
	b.build_direction = direction
	b.place(item, cell)
	return b.get_building(cell)

# Заказ на крафты вместе с сырьём во входе: промежуточного буфера нет, сырьё тратится в конце крафта
func load_machine(machine, recipe: String, crafts: int) -> void:
	var ingredients: Dictionary = root.get_node("Database").craftings[recipe]["Ingredients"]
	for item in ingredients:
		machine.put_input(item, ingredients[item] * crafts)
	machine.enqueue(recipe, crafts)

func hover(world_pos: Vector2) -> void:
	var at: Vector2 = root.get_final_transform() * (root.get_canvas_transform() * world_pos)
	Input.warp_mouse(at)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	for i in 4:
		await process_frame

func crop(name: String, from_cell: Vector2i, to_cell: Vector2i) -> void:
	var image: Image = root.get_texture().get_image()
	var transform: Transform2D = root.get_final_transform() * root.get_canvas_transform()
	var from: Vector2 = transform * (Vector2(from_cell) * 16.0)
	var to: Vector2 = transform * (Vector2(to_cell) * 16.0)
	var region: Image = image.get_region(Rect2i(Rect2(from, to - from)))
	region.resize(region.get_width() * 2, region.get_height() * 2, Image.INTERPOLATE_NEAREST)
	region.save_png(OS.get_environment("SHOTS_DIR") + "/" + name)

func ore(cell: Vector2i) -> void:
	gm.world.deposits.set_deposit(cell, "Copper Deposit", 1000)

func run() -> void:
	for i in 5:
		await process_frame
	b = gm.buildings
	bus = root.get_node("EventBus")
	gm.player.global_position = Vector2(36, 30) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 38):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	load_machine(put("Burner Generator", Vector2i(44, 20)), "Burn Coal", 20)
	ore(Vector2i(30, 24))
	put("Electric Drill", Vector2i(30, 24))
	for x in range(31, 34):
		put("Conveyor Belt", Vector2i(x, 26))
	ore(Vector2i(38, 24))
	b.build_mirrored = true
	put("Electric Drill", Vector2i(38, 24))
	for x in range(35, 39):
		put("Conveyor Belt", Vector2i(x, 26), Vector2i.LEFT)
	b.build_mirrored = false
	put("Boiler", Vector2i(28, 30))
	b.build_mirrored = true
	put("Boiler", Vector2i(34, 30))
	b.build_mirrored = false
	gm.camera.snap_to_player()
	Engine.time_scale = 4.0
	await create_timer(10.0).timeout
	Engine.time_scale = 1.0
	await hover(Vector2(38, 24) * 16.0 + Vector2(8, 8))
	crop("mirror_placed.png", Vector2i(26, 21), Vector2i(46, 35))
	bus.add_item_to_inventory.emit("Electric Drill", 3)
	b.build_mirrored = true
	b.set_build_item("Electric Drill")
	await hover(Vector2(42, 29) * 16.0)
	crop("mirror_ghost.png", Vector2i(26, 21), Vector2i(46, 35))
	b.set_build_item("")
	quit()
