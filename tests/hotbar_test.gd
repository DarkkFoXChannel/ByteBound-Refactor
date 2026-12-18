extends SceneTree

var failures := 0
var view := SubViewport.new()
var main: Node
var menu
var gm

func check(ok: bool, label: String) -> void:
	print("  OK   " if ok else "  FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://hotbar.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://hotbar_%d.sav" % OS.get_process_id()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	start()
	run.call_deferred()
	create_timer(25).timeout.connect(func() -> void: quit(2))

func start() -> void:
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	view.add_child(main)
	menu = main.get_node("UI/BuildMenu")

func frames() -> void:
	for i in 6:
		await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		view.push_input(event, true)

func move(pos: Vector2, delta := Vector2.ZERO) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = 0 if delta == Vector2.ZERO else MOUSE_BUTTON_MASK_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.relative = delta
	view.push_input(ev, true)

func button(pos: Vector2, down: bool, which := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = which
	ev.position = pos
	ev.global_position = pos
	ev.pressed = down
	view.push_input(ev, true)

func drag(from: Vector2, to: Vector2) -> void:
	move(from)
	button(from, true)
	var offset := Vector2(16, 0)
	move(from + offset, offset)
	check(view.gui_is_dragging() and gm.is_mouse_over_ui(), "начало переноса")
	move(to, to - from - offset)
	check(gm.is_mouse_over_ui(), "мир закрыт от ввода при переносе")
	button(to, false)
	await frames()
	check(not view.gui_is_dragging() and menu.drop_area.mouse_filter == Control.MOUSE_FILTER_IGNORE, "перенос завершён")

func slot(index: int) -> Vector2:
	return menu.slots[index].get_global_rect().get_center()

func run() -> void:
	await frames()
	gm.is_mouse_in_window = true
	var bar = gm.player.hotbar
	var empty: Array = bar.get_save_data()
	check(empty.count("") == 9 and menu.slots[0].get_child_count() == 1, "девять пустых мест, только цифра")
	check(not bar.assign(0, "Robot Arm") and not bar.assign(0, "Stone") and not bar.assign(-1, "Assembler"), "защита от закрытых и неверных назначений")
	var old := ["Stone Furnace", "Conveyor Belt", "Storage Crate", "Burner Generator", "Electric Drill", "Assembler", "Beacon", "Robot Arm", "Underground Belt"]
	bar.load_save_data(old)
	check(bar.get_save_data() == old and bar.get_item(7) == "", "прежняя раскладка с закрытыми позициями")
	old[2] = old[0]
	bar.load_save_data(old)
	check(bar.get_item(0) == "Stone Furnace" and bar.get_item(2) == "" and bar.get_item(5) == "Assembler", "игнорируется только дубликат")
	bar.load_save_data(null)
	check(bar.get_save_data() == empty, "старый мир без раскладки")
	key(KEY_B)
	await frames()
	await drag(menu.cards["Stone Furnace"].get_global_rect().get_center(), slot(0))
	await drag(menu.cards["Conveyor Belt"].get_global_rect().get_center(), slot(6))
	check(menu.is_open() and bar.get_item(0) == "Stone Furnace" and bar.get_item(6) == "Conveyor Belt", "каталог → хотбар")
	await drag(slot(0), slot(6))
	check(bar.get_item(0) == "Conveyor Belt" and bar.get_item(6) == "Stone Furnace", "обмен без потерь")
	move(slot(6))
	button(slot(6), true, MOUSE_BUTTON_RIGHT)
	button(slot(6), false, MOUSE_BUTTON_RIGHT)
	await frames()
	check(menu.is_open() and bar.get_item(6) == "", "ПКМ очищает, каталог остаётся")
	key(KEY_X)
	await frames()
	check(not menu.is_open() and gm.buildings.demolishing, "B → X")
	await drag(slot(0), Vector2(640, 364))
	check(bar.get_save_data() == empty and gm.buildings.demolishing, "сброс за хотбар")
	key(KEY_ESCAPE)
	bar.assign(1, "Conveyor Belt")
	bar.assign(8, "Stone Furnace")
	var layout: Array = bar.get_save_data()
	check(gm.save_manager.save_game(false), "запись мира")
	bar.load_save_data(null)
	check(gm.save_manager.load_game() and bar.get_save_data() == layout, "чтение семи пустых мест с диска")
	var queue: Control = menu.unlocks
	check(queue.pending.is_empty() and queue.get_child_count() == 0, "нет стартовых плашек")
	key(KEY_C)
	await frames()
	root.get_node("EventBus").add_item_to_inventory.emit("Iron Gear", 1)
	await frames()
	var expected: Array = queue.pending.duplicate()
	check(expected.size() > 4 and expected.has("Robot Arm") and queue.get_child_count() == 0, "открытие за книгой %s" % [expected])
	key(KEY_ESCAPE)
	await frames()
	var shown: Array = []
	var peak := 0
	for tick in 160:
		queue._process(0.1)
		peak = maxi(peak, queue.get_child_count())
		for row in queue.get_children():
			var item: String = row.get_meta("item")
			if not shown.has(item):
				shown.append(item)
		await process_frame
	check(peak == 4 and expected == shown and queue.get_child_count() == 0 and queue.pending.is_empty(), "вся очередь по порядку, максимум четыре")
	check(bar.get_save_data() == layout, "этап не заполняет пустые места")
	check(gm.save_manager.save_game(false), "сохранение открытого этапа")
	main.queue_free()
	await frames()
	start()
	await frames()
	check(menu.cards.has("Robot Arm") and menu.unlocks.pending.is_empty() and menu.unlocks.get_child_count() == 0, "загрузка без повторных уведомлений")
	quit(failures)
