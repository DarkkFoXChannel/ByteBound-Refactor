extends SceneTree

var gm
var main: Node
var failures := 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_planet.sav"
	gm.save_manager.pending_seed = 42
	run.call_deferred()
	create_timer(45.0, true, false, true).timeout.connect(func() -> void: quit(1))

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("  OK   " if ok else "  FAIL ", message)

func spawn() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 6:
		await process_frame

func shot(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("res://tests/logs/shots/")
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + filename + ".png")

func run() -> void:
	await spawn()
	var t = get_first_node_in_group("planet")
	check(t != null and gm.player.inventory.inventory_list.is_empty(), "Новый остров")
	if not t:
		quit(1)
		return
	var site: Vector2i = t.cell
	gm.buildings.dismantle(site)
	check(gm.buildings.get_building(site) == t, "Терминал остаётся")
	t.interact()
	root.get_node("EventBus").add_item_to_inventory.emit("Motor", 3)
	t.deposit("Motor")
	check(t.get_stock("Motor") == 3 and gm.player.inventory.get_amount("Motor") == 0, "Частичная сдача")
	t.choose(1)
	t.insert_item("Glass", 6)
	await process_frame
	await shot("planet")
	get_first_node_in_group("planet_panel").close()
	t.choose(0)
	var wh = gm.buildings.create_building("Warehouse", site + Vector2i(0,4))
	gm.buildings._add_building(wh)
	var belt = gm.buildings.create_building("Conveyor Belt", site + Vector2i(0,3))
	belt.direction = Vector2i.UP
	gm.buildings._add_building(belt)
	wh.set_filter(Vector2i(0,-1), "Circuit")
	wh.add("Circuit", 12)
	Engine.time_scale = 4.0
	await create_timer(9.0).timeout
	Engine.time_scale = 1.0
	check(t.get_stock("Circuit") == 12 and t.delivered == 18, "Поставка по ленте со склада")
	check(t.insert_item("Gold Ingot", 2) == 0 and not t.accepts_items_from(Vector2i.UP), "Лишнее отклоняется")
	for i in 3:
		t.choose(i)
		for part in t.COSTS[i]:
			t.insert_item(part, 100)
	check(t.online() and t.remaining == 24.0, "Отсеки и отправка")
	t._physics_process(10.0)
	check(gm.save_manager.save_game(false), "Сохранение")
	main.queue_free()
	for i in 3:
		await process_frame
	await spawn()
	t = get_first_node_in_group("planet")
	check(get_nodes_in_group("planet").size() == 1 and t.online() and t.remaining > 0 and t.remaining <= 14, "Загрузка в полёте")
	t._physics_process(15.0)
	check(t.output == 8 and t.get_insert_space("Circuit") == 0, "Возврат и остановка при полном выходе")
	gm.settings.menu_language = "en"
	t.interact()
	await process_frame
	await shot("orbit")
	get_first_node_in_group("planet_panel").close()
	await shot("planet_world")
	t.collect()
	check(gm.player.inventory.get_amount("Processor") == 8 and t.get_insert_space("Circuit") == 4, "Повторный рейс доступен")
	check(gm.tutorial._requirement_progress({Kind = "Flights"}) == 1, "Квест")
	check(t.best_streak == 0, "Ручной сбор прерывает серию")
	t.choose(2)
	root.get_node("EventBus").add_item_to_inventory.emit("Gold Ingot", 1)
	t.deposit("Gold Ingot")
	for part in t.COSTS[2]:
		t.insert_item(part, 100)
	t._physics_process(25.0)
	t.extract_item("Processor", 8)
	check(t.best_streak == 0, "Ручная догрузка одного слитка исключает рейс из серии")
	for trip in [1, 2]:
		for part in t.COSTS[2]:
			t.insert_item(part, 100)
		t._physics_process(25.0)
		t.extract_item("Processor", 7)
		check(t.automatic_streak == trip - 1, "Серия ждёт последнего процессора")
		t.load_save_data(t.get_save_data().duplicate(true))
		t.extract_item("Processor", 1)
		check(t.automatic_streak == trip and t.best_streak == trip, "Рейс с автоматической выгрузкой после загрузки")
		t.extract_item("Processor", 1)
		check(t.best_streak == trip, "Пустая выдача не увеличивает серию")
	check(gm.tutorial._requirement_progress({Kind = "AutoFlights"}) == 2, "Квест на регулярные рейсы")
	var old: Dictionary = t.get_save_data().duplicate(true)
	for key in ["AutomaticTrip", "AutomaticStreak", "BestStreak"]:
		old.erase(key)
	old.Output = 8
	t.load_save_data(old)
	t.extract_item("Processor", 8)
	check(t.best_streak == 0 and t.flights == 4, "Груз старого мира сохраняется без выдуманной серии")
	print("FAILURES: ", failures)
	quit(failures)
