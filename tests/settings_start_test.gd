extends SceneTree

func _initialize() -> void:
	var gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_options.sav"
	gm.save_manager.is_autosave_enabled = false
	var path: String = "user://test_start_%d.cfg" % Time.get_ticks_usec()
	var config := ConfigFile.new()
	config.set_value("graphics", "fullscreen", false)
	config.set_value("graphics", "resolution", Vector2i(1366, 768))
	config.save(path)
	gm.settings.settings_path = path
	var main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func run() -> void:
	for i in 10:
		await process_frame
	var ok: bool = root.size == Vector2i(1366, 768) and root.mode == Window.MODE_WINDOWED
	print("start apply: ", root.size, " mode ", root.mode, " -> ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)
