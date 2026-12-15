extends SceneTree

var main: Node
var gm
var settings
var failures: int = 0
var settings_path: String

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_options.sav"
	gm.save_manager.is_autosave_enabled = false
	settings = gm.settings
	settings.menu_language = "en"
	settings_path = "user://test_options_%d.cfg" % Time.get_ticks_usec()
	settings.settings_path = settings_path
	settings.apply_on_start = false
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

func to_window(pos: Vector2) -> Vector2:
	return root.get_final_transform() * pos

func move_mouse(viewport_pos: Vector2) -> void:
	var pos: Vector2 = to_window(viewport_pos)
	Input.warp_mouse(pos)
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	Input.parse_input_event(motion)
	await frames(2)

func click(viewport_pos: Vector2) -> void:
	await move_mouse(viewport_pos)
	var pos: Vector2 = to_window(viewport_pos)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		if pressed:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(event)
		await frames(2)

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(2)

func center_of(node_path: String) -> Vector2:
	return (main.get_node(node_path) as Control).get_global_rect().get_center()

func run() -> void:
	await frames(5)
	var window: Window = root
	var pause = main.get_node("UI/PauseMenu")
	var options = pause.options_menu
	var tooltip = main.get_node("UI/Tooltip")
	check(window.content_scale_size == Vector2i(1280, 720), "базовый размер 1280x720: %s" % window.content_scale_size)
	check(window.mode == Window.MODE_WINDOWED, "тест не тронул окно при старте")

	# Подсказка над постройкой прячется на паузе
	var cell: Vector2i = gm.world.terrain.local_to_map(gm.player.global_position) + Vector2i(1, 0)
	gm.get_node("/root/EventBus").add_item_to_inventory.emit("Storage Crate", 1)
	gm.buildings.place("Storage Crate", cell)
	await move_mouse(root.get_canvas_transform() * gm.world.terrain.map_to_local(cell))
	await frames(3)
	check(tooltip.visible, "подсказка над ящиком видна")
	await key(KEY_ESCAPE)
	check(paused, "Esc открыл паузу")
	check(not tooltip.visible, "подсказка спряталась на паузе")

	# Options через настоящий клик
	await click(center_of("UI/PauseMenu/CenterContainer/Panel/Margin/VBox/OptionsBackground"))
	check(options.visible and not pause.panel.visible, "клик по Options открыл настройки")

	# В оконный режим: разрешение по умолчанию 1920x1080 ужмётся под экран
	await click(options.get_node("%DisplayNext").get_global_rect().get_center())
	await frames(5)
	check(not settings.is_fullscreen and window.mode == Window.MODE_WINDOWED, "режим: оконный")
	check(settings.resolution in settings.get_resolutions(), "разрешение из доступных: %s" % settings.resolution)
	check(window.size == settings.resolution, "окно %s = настройка %s" % [window.size, settings.resolution])
	check(options.display_value.text == "Windowed", "надпись режима: %s" % options.display_value.text)
	check(not options.resolution_prev.disabled, "выбор разрешения доступен")

	# Перебор разрешений стрелками
	var available: Array[Vector2i] = settings.get_resolutions()
	print("  доступно: ", available)
	var before: Vector2i = settings.resolution
	await click(options.resolution_prev.get_global_rect().get_center())
	await frames(5)
	var expected: Vector2i = available[wrapi(available.find(before) - 1, 0, available.size())]
	check(settings.resolution == expected and window.size == expected, "стрелка влево: %s -> %s" % [before, window.size])
	check(options.resolution_value.text == "%d x %d" % [expected.x, expected.y], "надпись разрешения: %s" % options.resolution_value.text)
	var visible_rect: Vector2 = root.get_visible_rect().size
	check(is_equal_approx(visible_rect.y, 720.0) or is_equal_approx(visible_rect.x, 1280.0), "холст остаётся в масштабе 1280x720: %s" % visible_rect)
	await click(options.resolution_next.get_global_rect().get_center())
	await frames(5)
	check(settings.resolution == before, "стрелка вправо вернула %s" % before)

	# Настройки записаны в файл и читаются обратно
	var config := ConfigFile.new()
	check(config.load(settings_path) == OK, "файл настроек создан")
	check(config.get_value("graphics", "fullscreen") == false and config.get_value("graphics", "resolution") == before, "в файле: оконный %s" % before)
	settings.is_fullscreen = true
	settings.resolution = Vector2i(1, 1)
	settings.load_settings()
	check(not settings.is_fullscreen and settings.resolution == before, "load_settings вернул значения")

	# Полноэкранный и обратно
	await click(options.get_node("%DisplayPrev").get_global_rect().get_center())
	await frames(10)
	check(window.mode == Window.MODE_FULLSCREEN, "полноэкранный режим включён")
	check(window.size == settings.get_screen_size(), "окно = экран: %s" % window.size)
	check(options.resolution_prev.disabled and options.resolution_value.text == "%d x %d" % [window.size.x, window.size.y], "разрешение = экран и заблокировано")
	print("  холст в полноэкранном: ", root.get_visible_rect().size)
	await click(options.get_node("%DisplayPrev").get_global_rect().get_center())
	await frames(10)
	check(window.mode == Window.MODE_WINDOWED and window.size == before, "снова оконный %s" % window.size)

	# Esc из настроек — назад в меню паузы, второй Esc — в игру
	await key(KEY_ESCAPE)
	check(not options.visible and pause.panel.visible and paused, "Esc: назад к паузе")
	await click(center_of("UI/PauseMenu/CenterContainer/Panel/Margin/VBox/OptionsBackground"))
	await click(options.get_node("%BackButton").get_global_rect().get_center())
	check(not options.visible and pause.panel.visible, "Back вернул меню паузы")
	await key(KEY_ESCAPE)
	check(not pause.visible and not paused, "Esc: игра продолжается")

	print("FAILURES: ", failures)
	quit(failures)
