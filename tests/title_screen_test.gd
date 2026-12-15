extends SceneTree

# F6 на заглавной сцене. События передаются прямо во viewport, без движения мыши ОС.
var menu: Control
var requests: Array[String] = []
var failures: int = 0

func _initialize() -> void:
	var manager = root.get_node("GameManager")
	manager.settings.apply_on_start = false
	manager.save_manager.save_directory = "user://title_screen_test/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(manager.save_manager.save_directory))
	manager.save_manager.is_autosave_enabled = false
	menu = load("res://UI/MainMenu/TitleScreen/title_screen.tscn").instantiate()
	menu.play_requested.connect(func() -> void: requests.append("play"))
	menu.settings_requested.connect(func() -> void: requests.append("settings"))
	menu.quit_requested.connect(func() -> void: requests.append("quit"))
	root.add_child(menu)
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	print("  OK   " if ok else "  FAIL ", description)
	if not ok:
		failures += 1

func press(code: Key, physical: Key = KEY_NONE) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = physical
		event.pressed = down
		root.push_input(event, true)

func click_at(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)

func run() -> void:
	await create_timer(0.15).timeout
	var play: BaseButton = menu.get_node("Actions/Play")
	var options: BaseButton = menu.get_node("Actions/Settings")
	var leave: BaseButton = menu.get_node("Actions/Quit")
	check(play.has_focus() and play.get("_lift") == -1.0, "первая кнопка подсвечена и приподнята")
	press(KEY_ENTER)
	check(menu.has_node("Screens/PlayActions/New"), "новая игра доступна без сохранений")
	press(KEY_ESCAPE)
	press(KEY_UP)
	check(leave.has_focus(), "навигация вверх замыкается на последней кнопке")
	press(KEY_SPACE)
	await create_timer(0.2).timeout
	var cancel: Button = menu.find_child("Cancel", true, false)
	var confirm: Button = menu.find_child("Confirm", true, false)
	check(cancel.has_focus(), "для выхода нужно подтверждение")
	press(KEY_RIGHT)
	check(confirm.has_focus() and confirm.get_theme_stylebox("focus").bg_color != confirm.get_theme_stylebox("normal").bg_color, "стрелка вправо подсвечивает выход")
	press(KEY_LEFT)
	check(cancel.has_focus(), "стрелка влево возвращает отмену")
	press(KEY_D)
	check(confirm.has_focus(), "D выбирает выход")
	press(KEY_A)
	check(cancel.has_focus(), "A выбирает отмену")
	press(KEY_NONE, KEY_D)
	check(confirm.has_focus(), "физическая D работает при другой раскладке")
	press(KEY_NONE, KEY_A)
	check(cancel.has_focus(), "физическая A работает при другой раскладке")
	var hover := InputEventMouseMotion.new()
	hover.relative = Vector2.RIGHT
	hover.position = confirm.get_global_rect().get_center()
	root.push_input(hover, true)
	check(confirm.has_focus(), "курсор выбирает выход")
	press(KEY_A)
	check(cancel.has_focus(), "неподвижный курсор не мешает вернуться на отмену")
	hover.position = cancel.get_global_rect().get_center()
	root.push_input(hover, true)
	press(KEY_RIGHT)
	check(confirm.has_focus() and cancel.get_theme_color("font_hover_color") == cancel.get_theme_color("font_color"), "курсор на отмене не оставляет двойную подсветку")
	press(KEY_ESCAPE)
	press(KEY_S)
	check(play.has_focus(), "S переходит к первой кнопке")
	var pos: Vector2 = options.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0, 3)
	motion.position = pos
	root.push_input(motion, true)
	check(options.has_focus(), "курсор переносит подсветку")
	click_at(pos, true)
	await create_timer(0.15).timeout
	check(options.get("_lift") == 2.0 and options.get_global_rect().get_center() == pos, "нажатие не сдвигает область клика")
	click_at(pos, false)
	check(menu.find_child("Language", true, false) != null, "открыты настройки")
	press(KEY_ESCAPE)
	await create_timer(0.15).timeout
	check(options.get("_lift") == -1.0, "после отпускания кнопка возвращается наверх")
	click_at(Vector2(50, 50), true)
	click_at(Vector2(50, 50), false)
	press(KEY_W)
	check(play.has_focus(), "клавиатура работает и после клика по фону")
	check(requests == ["play", "quit", "settings"], "кнопки выдают по одному соответствующему сигналу")
	check(root.get_node("GameManager").world == null and not paused, "игровой мир не загружен, дерево не остановлено")
	print("FAILURES: ", failures)
	quit(failures)
