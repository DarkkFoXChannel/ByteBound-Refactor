extends SceneTree

# Экран управления: раскладка по умолчанию, переназначение, конфликт клавиш, сброс,
# сохранение в settings.cfg, экран в меню паузы и перехват следующего нажатия

var failures: int = 0
var gm
var main: Node
var settings
var db
var path: String = "user://test_controls.cfg"

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_controls.sav"
	gm.save_manager.is_autosave_enabled = false
	settings = gm.settings
	settings.menu_language = "en"
	db = root.get_node("Database")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	settings.settings_path = path
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func check(cond: bool, what: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + what)
	if not cond:
		failures += 1

func key_event(code: int) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	event.keycode = code
	return event

func has_key(action: String, key: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == key:
			return true
	return false

func run() -> void:
	for i in 6:
		await process_frame

	print("== Раскладка")
	settings.reset_all_bindings()
	check(InputMap.has_action("rotate"), "действие поворота заведено")
	check(settings.get_binding_key("build_tab_9") == KEY_9, "девятая ячейка")
	check(settings.get_binding_key("build_catalog") == KEY_B, "B — каталог")
	var legacy := ConfigFile.new()
	legacy.set_value("controls", "inventory_alt", KEY_E)
	legacy.set_value("controls", "build_tab_2", KEY_B)
	legacy.save(path)
	settings.load_settings()
	check(settings.get_binding_key("build_catalog") == 0 and settings.get_binding_key("build_tab_2") == KEY_B, "B осталась у игрока")
	settings.reset_all_bindings()
	check(settings.get_binding_key("interact") == KEY_F, "F — использовать")
	check(settings.get_binding_text("map_view") == "M", "M — карта")
	check(settings.get_binding_key("rotate") == KEY_R, "R — поворот")

	print("== Переназначение и конфликт")
	settings.set_binding("interact", KEY_G)
	check(settings.get_binding_key("interact") == KEY_G, "F заменена на G")
	check(has_key("interact", KEY_G), "InputMap знает новую клавишу")
	check(not has_key("interact", KEY_F), "старая клавиша снята")
	settings.set_binding("map_view", KEY_G)
	check(settings.get_binding_key("map_view") == KEY_G, "конфликт: карта заняла G")
	check(settings.get_binding_key("interact") == 0, "у использования клавиша снята")
	check(settings.get_binding_text("interact") == "-", "снятая клавиша — прочерк")

	print("== Сохранение и загрузка")
	var config: ConfigFile = ConfigFile.new()
	check(config.load(path) == OK and int(config.get_value("controls", "map_view", 0)) == KEY_G, "клавиша записана в settings.cfg")
	settings.reset_all_bindings()
	check(settings.get_binding_key("map_view") == KEY_M, "сброс вернул M")
	settings.set_binding("map_view", KEY_J)
	settings.load_settings()
	check(settings.get_binding_key("map_view") == KEY_J, "load_settings вернул сохранённую клавишу")

	print("== Экран управления")
	var pause: Control = main.get_node("UI/PauseMenu")
	var controls: Control = main.get_node("UI/PauseMenu/ControlsMenu")
	pause.open()
	pause.open_controls()
	check(controls.visible, "Controls открылся из паузы")
	check(not pause.get_node("CenterContainer/Panel").visible, "кнопки паузы спрятаны")
	var bindings: ScrollContainer = controls.bindings
	check(not bindings._key_buttons.has("open_network") and bindings._key_buttons.size() == settings.BINDINGS.size() - 1, "строка на каждое видимое действие")
	check(bindings._key_buttons.has("inventory") and settings.get_binding_key("inventory") == KEY_TAB, "Tab — инвентарь")
	check(not bindings._key_buttons.has("inventory_alt") and not InputMap.has_action("inventory_alt"), "старая привязка E игнорируется")

	print("== Перехват клавиши")
	bindings._key_buttons["interact"].pressed.emit()
	check(bindings._key_buttons["interact"].text == "Press a key...", "ждём нажатие")
	root.push_input(key_event(KEY_G), true)
	check(settings.get_binding_key("interact") == KEY_G, "нажатие назначило G")
	check(bindings._key_buttons["interact"].text == "G", "кнопка показывает G")
	bindings._key_buttons["map_view"].pressed.emit()
	var before: int = settings.get_binding_key("map_view")
	root.push_input(key_event(KEY_ESCAPE), true)
	check(settings.get_binding_key("map_view") == before, "Esc отменил выбор")
	check(bindings._key_buttons["map_view"].text == settings.get_binding_text("map_view"), "кнопка вернула прежнюю клавишу")

	print("== Сброс и закрытие")
	bindings.reset_all()
	check(settings.get_binding_key("interact") == KEY_F, "Reset All вернул F")
	check(settings.get_binding_key("map_view") == KEY_M, "Reset All вернул M")
	controls.close()
	check(not controls.visible and pause.get_node("CenterContainer/Panel").visible, "Done вернул кнопки паузы")
	pause.close()

	print("== Строка подсказок")
	check(main.get_node_or_null("UI/Hints") == null, "строка подсказок убрана с экрана")

	print("FAILURES: ", failures)
	quit(failures)
