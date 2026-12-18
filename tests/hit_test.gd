extends SceneTree

# Удары по объектам (ЛКМ), добыча на землю, притягивание, Q
var main: Node
var gm
var bus
var db
var world
var inv
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_hit.sav"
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

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func to_window(pos: Vector2) -> Vector2:
	return root.get_final_transform() * pos

func cell_screen(cell: Vector2i) -> Vector2:
	return root.get_canvas_transform() * world.terrain.map_to_local(cell)

func move_mouse(viewport_pos: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		# Виртуальная мышь неподвижна, подводим под неё выбранную клетку.
		var target: Vector2 = root.canvas_transform.affine_inverse() * viewport_pos
		gm.camera.enabled = false
		root.canvas_transform = Transform2D(0.0, root.get_mouse_position() - target)
		await frames(2)
		return
	var pos: Vector2 = to_window(viewport_pos)
	Input.warp_mouse(pos)
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	Input.parse_input_event(motion)
	await frames(2)

func mouse_button(pressed: bool) -> void:
	var pos: Vector2 = to_window(root.get_mouse_position())
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	if pressed:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)
	await frames(2)

func put_object(object: String, cell: Vector2i) -> void:
	world.gather_layer.set_cell(cell, 0, db.objects[object]["Atlas_Coords"][0])

func drops_of(item: String) -> Array:
	return world.drops.get_children().filter(func(d): return d.item == item)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	world = gm.world
	inv = gm.player.inventory
	var player = gm.player
	for x in range(10, 30):
		for y in range(6, 20):
			world.gather_layer.set_cell(Vector2i(x, y), -1)
	var c := Vector2i(18, 12)
	player.global_position = world.terrain.map_to_local(c)
	gm.camera.snap_to_player()
	await frames(3)
	var rock_cell: Vector2i = c + Vector2i(1, 0)
	var far_cell: Vector2i = c + Vector2i(3, 0)
	put_object("Rock", rock_cell)
	put_object("Tree", far_cell)
	var max_health: int = db.objects["Rock"]["Health"]

	print("== Удар по камню")
	await move_mouse(cell_screen(rock_cell))
	await mouse_button(true)
	await mouse_button(false)
	check(player.is_attacking and player.body.animation.begins_with("pickaxe"), "клик ЛКМ: персонаж бьёт киркой по камню")
	await wait(0.25)
	check(is_equal_approx(world.get_object_health(rock_cell), max_health - 1), "урон 1: %s/%d" % [world.get_object_health(rock_cell), max_health])
	check(world.gather_layer.get_children().any(func(n): return n is Sprite2D), "вспышка поверх камня")
	var tooltip = main.get_node("UI/Tooltip")
	await wait(0.4)
	check(not player.is_attacking, "после отпускания ЛКМ удар закончился")
	check(tooltip.text == gm.settings.menu_text("Камень", "Rock") and tooltip.resource_tag.visible and tooltip.resource_tag.health == max_health - 1, "только название и шкала после удара")
	check(not tooltip.keys_box.is_visible_in_tree() and not tooltip.body_label.is_visible_in_tree(), "нет клавиш и числовой подписи")

	print("== F больше не добывает")
	var stone_before: int = inv.get_amount("Stone")
	bus.cell_interaction.emit(world.terrain.map_to_local(rock_cell))
	await frames(2)
	check(inv.get_amount("Stone") == stone_before and world.get_object_at(rock_cell) == "Rock", "F по камню ничего не делает")

	print("== Зажатая ЛКМ ломает камень")
	await mouse_button(true)
	await wait(0.4 * max_health)
	await mouse_button(false)
	check(world.get_object_at(rock_cell) == "", "камень сломан")
	check(not drops_of("Stone").is_empty() or inv.get_amount("Stone") > stone_before, "выпал камень")
	await wait(1.5)
	check(drops_of("Stone").is_empty() and inv.get_amount("Stone") > stone_before, "добыча притянулась в инвентарь: %d" % inv.get_amount("Stone"))

	print("== Дальний объект не бьётся")
	await move_mouse(cell_screen(far_cell))
	await mouse_button(true)
	await mouse_button(false)
	await wait(0.4)
	check(is_equal_approx(world.get_object_health(far_cell), db.objects["Tree"]["Health"]), "дерево в 3 клетках не получило урона")

	print("== В режиме стройки ЛКМ не бьёт")
	put_object("Rock", rock_cell)
	await move_mouse(cell_screen(rock_cell))
	bus.add_item_to_inventory.emit("Storage Crate", 1)
	gm.buildings.set_build_item("Storage Crate")
	await mouse_button(true)
	await mouse_button(false)
	await wait(0.3)
	check(not player.is_attacking and is_equal_approx(world.get_object_health(rock_cell), max_health), "удара нет")
	gm.buildings.set_build_item("")

	print("== Бросок мышью в точку")
	bus.add_item_to_inventory.emit("Wood", 5)
	var target: Vector2 = player.global_position + Vector2(0, -60)
	bus.remove_item_from_inventory.emit("Wood", 2)
	world.throw_item("Wood", 2, target)
	await wait(0.8)
	var thrown: Array = drops_of("Wood")
	check(thrown.size() == 1 and thrown[0].amount == 2 and thrown[0].global_position.distance_to(target) < 3.0, "2 дерева легли в точку")
	await wait(1.0)
	check(drops_of("Wood").size() == 1, "брошенное само не возвращается")
	player.global_position = thrown[0].global_position + Vector2(0, 6)
	await wait(0.6)
	check(drops_of("Wood").is_empty() and inv.get_amount("Wood") == 5, "подошёл — подобрал")

	print("== Полный инвентарь")
	var free: int = inv.get_free_space("Stone")
	bus.add_item_to_inventory.emit("Stone", free)
	world.spawn_world_item("Stone", 3, player.global_position + Vector2(8, 0), 0.0)
	await wait(0.6)
	check(drops_of("Stone").size() == 1, "места нет — предмет лежит на земле")

	print("== Сохранение предметов на земле")
	var saved: Array = world.get_save_data()["Drops"]
	check(saved.size() == 1 and saved[0]["Item"] == "Stone" and saved[0]["Amount"] == 3, "в сохранении: %s" % [saved])
	for d in world.drops.get_children():
		d.free()
	for drop in saved:
		world.spawn_world_item(drop["Item"], drop["Amount"], drop["Position"], 0.0)
	check(drops_of("Stone").size() == 1 and drops_of("Stone")[0].position.distance_to(saved[0]["Position"]) < 0.1, "после загрузки лежит там же")

	print("FAILURES: ", failures)
	quit(failures)
