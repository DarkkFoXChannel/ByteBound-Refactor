extends SceneTree

var main: Node
var gm
var bus
var buildings
var camera
var failures: int = 0
var shots_dir: String

const SAVE_PATH := "user://test_beacon.sav"

func _initialize() -> void:
	shots_dir = OS.get_environment("SHOTS_DIR")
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
	buildings = gm.buildings
	camera = gm.camera

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func shot(name: String) -> void:
	await frames(4)
	root.get_texture().get_image().save_png(shots_dir + "/" + name + ".png")

func cell_pos(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 32.0 + Vector2(16, 16)

func wheel(up: bool, viewport_pos: Vector2) -> void:
	var screen_pos: Vector2 = root.get_final_transform() * viewport_pos
	Input.warp_mouse(screen_pos)
	var motion := InputEventMouseMotion.new()
	motion.position = screen_pos
	motion.global_position = screen_pos
	Input.parse_input_event(motion)
	await frames(1)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = pressed
		event.position = screen_pos
		event.global_position = screen_pos
		Input.parse_input_event(event)
		await frames(1)

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(2)

func place(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	# Клетки теста — по старой карте 32 пикселя: постройка 2x2 из старой клетки c стоит в 2c
	buildings.place(item, cell * 2)
	return buildings.get_building(cell * 2)

func run() -> void:
	await frames(5)
	bind()
	var world_spot := Vector2(900, 200)

	print("== Зум колесом")
	await wait(0.5)
	check(absf(camera.zoom.x - 1.5) < 0.05, "по умолчанию самый дальний зум 1.5: %.2f" % camera.zoom.x)
	await wheel(true, world_spot)
	await wheel(true, world_spot)
	await wait(0.6)
	check(camera.zoom_level == 2 and absf(camera.zoom.x - 2.5) < 0.1, "колесо вверх приблизило: %.2f" % camera.zoom.x)
	await wheel(false, world_spot)
	await wait(0.6)
	check(camera.zoom_level == 1 and absf(camera.zoom.x - 2.0) < 0.1, "колесо вниз отдалило: %.2f" % camera.zoom.x)
	for i in 6:
		await wheel(false, world_spot)
	check(camera.zoom_level == 0, "дальше минимального не уходит")
	bus.add_item_to_inventory.emit("Conveyor Belt", 3)
	bus.build_mode_requested.emit("Conveyor Belt")
	await wheel(true, world_spot)
	check(camera.zoom_level == 1, "в режиме стройки колесо тоже зумит")
	buildings.set_build_item("")
	var book = main.get_node("UI/RecipeBook")
	book.open()
	await frames(2)
	await wheel(true, book.list_panel.get_global_rect().get_center())
	check(camera.zoom_level == 1, "колесо над книгой рецептов не зумит")
	book.close()
	camera.zoom_level = 3

	print("== Маяки")
	var home = place("Beacon", Vector2i(11, 5))
	var second = place("Beacon", Vector2i(16, 10))
	check(home.icon_index == 0 and second.icon_index == 1, "первый — дом, второй — флаг")
	check(home.color_index != second.color_index, "разные цвета")
	gm.player.global_position = cell_pos(Vector2i(16, 12))
	bus.cell_interaction.emit(cell_pos(Vector2i(16, 10)))
	await frames(2)
	var panel = gm.beacon_panel
	check(panel.visible and panel.beacon == second, "F по маяку открыл настройку")
	panel.icon_buttons[2].emit_signal("pressed")
	panel.color_buttons[4].emit_signal("pressed")
	check(second.icon_index == 2 and second.color_index == 4, "иконка и цвет выбраны")
	check(panel.icon_buttons[2].button_pressed and panel.color_buttons[4].button_pressed, "выбранные кнопки подсвечены")
	panel._on_arrow_pressed()
	check(not second.show_arrow and panel.arrow_label.text.ends_with(gm.settings.menu_text("Выкл", "OFF")), "стрелку можно выключить")
	panel._on_arrow_pressed()
	await shot("beacon_panel")
	await key(KEY_ESCAPE)
	check(not panel.visible and not paused, "Esc закрыл настройку, пауза не открылась")

	print("== Стрелки у края")
	gm.player.global_position = cell_pos(Vector2i(22, 16))
	camera.snap_to_player()
	await frames(5)
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var home_screen: Vector2 = root.get_canvas_transform() * home.global_position
	check(not screen.has_point(home_screen), "дом за экраном")
	await shot("edge_arrows")

	print("== Карта")
	await key(KEY_M)
	check(camera.is_map_view, "M открыл карту")
	await wait(1.2)
	var map_rect: Rect2 = gm.world.map_rect
	var expected: float = minf(screen.size.x / map_rect.size.x, screen.size.y / map_rect.size.y) * 0.95
	check(absf(camera.zoom.x - expected) < 0.05, "весь остров влез: зум %.2f, ожидали %.2f" % [camera.zoom.x, expected])
	var top_left: Vector2 = root.get_canvas_transform() * map_rect.position
	var bottom_right: Vector2 = root.get_canvas_transform() * map_rect.end
	check(screen.grow(2).has_point(top_left) and screen.grow(2).has_point(bottom_right), "углы острова на экране")
	await shot("map_view")
	await key(KEY_ESCAPE)
	check(not camera.is_map_view and not paused, "Esc закрыл карту, не открыв паузу")
	await key(KEY_M)
	await key(KEY_M)
	check(not camera.is_map_view, "M второй раз закрыл карту")

	print("== Сохранение")
	camera.zoom_level = 4
	gm.save_manager.save_game()
	main.queue_free()
	await frames(2)
	spawn_main()
	await frames(5)
	bind()
	var loaded = buildings.get_building(Vector2i(32, 20))
	check(loaded != null and loaded.icon_index == 2 and loaded.color_index == 4 and loaded.show_arrow, "маяк сохранил иконку, цвет и стрелку")
	check(buildings.get_building(Vector2i(22, 10)).icon_index == 0, "дом остался домом")
	check(camera.zoom_level == 4 and absf(camera.zoom.x - 4.0) < 0.05, "зум сохранился")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
