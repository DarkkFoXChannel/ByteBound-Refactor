extends SceneTree

# Весь путь от стартовой сцены до повторного входа. У теста собственная временная папка.
var gm: Node
var saves: Node
var prefs: Node
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	saves = gm.save_manager
	prefs = gm.settings
	saves.is_autosave_enabled = false
	saves.save_directory = "user://test_title_%d/" % Time.get_ticks_usec()
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(saves.save_directory)) != OK:
		quit(1)
		return
	prefs.apply_on_start = false
	prefs.menu_animation = false
	prefs.settings_path = saves.save_directory.path_join("settings.cfg")
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	print("  OK   " if ok else "  FAIL ", description)
	if not ok:
		failures += 1

func frames(count: int = 3) -> void:
	for i in count:
		await process_frame

func item(id: String) -> Control:
	return current_scene.find_child(id, true, false) as Control

func click(id: String) -> void:
	await frames()
	var button: Control = item(id)
	if not button or not button.is_visible_in_tree():
		check(false, "нет кнопки " + id)
		quit(1)
		await process_frame
		return
	var position: Vector2 = button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.relative = Vector2(1, 1)
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.pressed = down
		root.push_input(event, true)

func press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func escape() -> void:
	press(KEY_ESCAPE)

func wait_switch(path: String) -> void:
	for i in 200:
		await process_frame
		if not gm.switching_scene and current_scene and current_scene.scene_file_path == path:
			await frames()
			return
	check(false, "не дождались " + path)
	quit(1)

func edit(id: String, text: String) -> void:
	var field: LineEdit = item(id) as LineEdit
	field.text = text
	field.text_changed.emit(text)

func return_to_title() -> void:
	escape()
	check(paused, "Esc открыл паузу")
	await click("MainMenuButton")
	if prefs.confirm_exit:
		await click("Confirm")
	await wait_switch(gm.TITLE_SCENE)
	check(not paused and not is_instance_valid(gm.world), "в меню остановлен и выгружен мир")

func run() -> void:
	var start: String = ProjectSettings.get_setting("application/run/main_scene")
	check(start == gm.TITLE_SCENE, "F5 открывает заглавный экран")
	change_scene_to_file(start)
	await wait_switch(start)
	await click("Settings")
	await click("Language")
	await click("Tab1")
	await click("Scale")
	var slider: HSlider = item("Brightness") as HSlider
	slider.value = 83
	await click("Tab2")
	check(item("BindingList") != null and not item("Bindings"), "клавиши сразу во вкладке управления")
	await click("Key_interact")
	escape()
	check(item("Key_interact").text == "F" and item("Tab2").is_visible_in_tree(), "Esc отменяет назначение, не закрывая настройки")
	await click("Key_interact")
	press(KEY_D)
	check(prefs.get_binding_key("interact") == KEY_D and item("Key_move_right").text == "-", "D назначается действию, конфликт снят")
	await click("ResetAll")
	check(item("Key_interact").text == "F" and item("Key_move_right").text == "D", "сброс всех клавиш во вкладке")
	await click("Done")
	await frames()
	check(not current_scene.has_node("Screens/Hints"), "главное меню без панели подсказок")
	prefs.menu_language = "ru"
	prefs.load_settings()
	check(prefs.menu_language == "en" and prefs.menu_scale == 110 and prefs.menu_brightness == 83, "настройки меню записаны на диск")
	await click("Play")
	check(not current_scene.has_node("Screens/Hints"), "раздел «Играть» без панели подсказок")
	check(not item("Continue") and not item("Load"), "на чистом запуске нет пустых слотов")
	await click("New")
	edit("Seed", "4294967296")
	check(item("Create").disabled, "слишком большой сид отклонён")
	edit("Seed", "4294967295")
	check(not item("Create").disabled, "максимальный сид допустим")
	edit("WorldName", "   ")
	check(item("Create").disabled, "имя из пробелов отклонено")
	edit("WorldName", "  Первая бухта  ")
	edit("Seed", "0")
	await click("Create")
	await wait_switch(gm.WORLD_SCENE)
	var first: String = saves.save_path
	check(gm.world.map_seed == 0 and saves.world_name == "Первая бухта" and FileAccess.file_exists(first), "создан и сохранён мир с нулевым сидом")
	saves.play_seconds = 3810
	var position: Vector2 = gm.player.global_position
	escape()
	check(not item("QuitButton") and item("MainMenuButton").text == "Main Menu" and item("SaveButton").visible, "в паузе есть сохранение и один выход в меню")
	await click("MainMenuButton")
	check(item("Cancel").has_focus(), "в паузе безопасный выбор по умолчанию")
	press(KEY_D)
	check(item("Confirm").has_focus(), "D в подтверждении выхода из паузы")
	press(KEY_A)
	check(item("Cancel").has_focus(), "A в подтверждении выхода из паузы")
	escape()
	check(paused and item("MainMenuButton").has_focus(), "Esc вернул фокус кнопке главного меню")
	await click("OptionsBackground")
	check(item("OptionsMenu").visible, "настройки экрана доступны из паузы")
	escape()
	saves.save_path = saves.save_directory.path_join("missing/nofile.sav")
	await click("MainMenuButton")
	await click("Confirm")
	check(paused and not gm.switching_scene and item("MainMenuButton").has_focus() and item("SeedLabel").text == "Failed to save world", "при сбое записи мир остаётся открытым и видна ошибка")
	saves.save_path = first
	await click("MainMenuButton")
	await click("Confirm")
	await wait_switch(start)
	check(item("Quit").is_visible_in_tree(), "полный выход доступен в главном меню")
	await click("Play")
	check(item("Continue").subtitle == "Первая бухта", "на кнопке продолжения видно имя мира")
	await click("Continue")
	await wait_switch(gm.WORLD_SCENE)
	check(gm.world.map_seed == 0 and gm.player.global_position.distance_to(position) < 1 and saves.play_seconds >= 3810, "продолжение вернуло персонажа, остров и игровое время")
	prefs.confirm_exit = false
	await return_to_title()
	prefs.confirm_exit = true

	var original: String = FileAccess.get_sha256(first)
	var data: Dictionary = str_to_var(FileAccess.get_file_as_string(first))
	for key: String in ["Name", "PlaySeconds", "SavedAt"]:
		data.erase(key)
	var legacy: String = saves.save_directory.path_join("savegame.sav")
	var file := FileAccess.open(legacy, FileAccess.WRITE)
	file.store_string(var_to_str(data))
	file.close()
	var broken: String = saves.get_slot_path(2)
	file = FileAccess.open(broken, FileAccess.WRITE)
	file.store_string("incomplete")
	file.close()
	check(not saves.prepare_load(broken), "повреждённое сохранение нельзя загрузить")
	DirAccess.copy_absolute(first, saves.get_slot_path(3))
	await click("Play")
	await click("New")
	edit("WorldName", "Второй остров")
	edit("Seed", "4294967295")
	await click("Create")
	await wait_switch(gm.WORLD_SCENE)
	check(saves.save_path == saves.get_slot_path(4) and gm.world.map_seed == 4294967295, "автоматически выделен четвёртый слот")
	await return_to_title()
	check(FileAccess.get_sha256(first) == original and FileAccess.get_file_as_string(broken) == "incomplete", "первый и недоступный миры не перезаписаны")
	await click("Play")
	await click("Load")
	await click("Next")
	check(item("World3") != null and item("World0") == null, "переход на вторую страницу")
	await click("Prev")
	await click("More0")
	await click("Delete")
	await click("Cancel")
	check(FileAccess.file_exists(saves.get_slot_path(4)), "отмена удаления сохранила файл")
	await click("Delete")
	await click("Confirm")
	check(not FileAccess.file_exists(saves.get_slot_path(4)) and saves.list_worlds().size() == 4, "удалён только выбранный мир")
	var index: int = 0
	for entry: Dictionary in saves.list_worlds():
		if entry.path == legacy:
			break
		index += 1
	if index >= 3:
		await click("Next")
	await click("World%d" % index)
	await wait_switch(gm.WORLD_SCENE)
	check(saves.save_path == legacy and gm.world.map_seed == 0, "старый savegame.sav открывается по карточке")
	await return_to_title()
	check(FileAccess.get_sha256(first) == original, "старый одиночный мир не заменяет первый слот")
	for name: String in DirAccess.get_files_at(saves.save_directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saves.save_directory.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saves.save_directory))
	print("FAILURES: ", failures)
	quit(failures)
