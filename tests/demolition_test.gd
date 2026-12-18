extends SceneTree

const BELT := "Conveyor Belt"
const ORIGIN := Vector2i(35, 29)
var view := SubViewport.new()
var gm
var b
var tool
var inv
var menu
var failures := 0
var removed := 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_demolition.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_demolition.sav"
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	view.add_child(main)
	menu = main.get_node("UI/BuildMenu")
	root.get_node("EventBus").building_removed.connect(func(_item, _at, _size): removed += 1)
	run.call_deferred()
	create_timer(50).timeout.connect(func(): quit(1))

func check(ok: bool, label: String) -> void:
	print("  ok " if ok else "  FAIL ", label)
	if not ok:
		failures += 1

func frames() -> void:
	for i in 5:
		await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		view.push_input(ev, true)

func screen(x: int, y: int) -> Vector2:
	return b.terrain.get_global_transform_with_canvas() * b.terrain.map_to_local(ORIGIN + Vector2i(x, y))

func mouse(pos: Vector2, kind := "move", shift := false, ctrl := false) -> void:
	var ev: InputEventMouse
	if kind in ["move", "drag"]:
		ev = InputEventMouseMotion.new()
		ev.button_mask = 1 if kind == "drag" else 0
	else:
		ev = InputEventMouseButton.new()
		ev.button_index = 2 if kind == "right" else 1
		ev.pressed = kind != "up"
	ev.position = pos
	ev.global_position = pos
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	view.push_input(ev, true)

func put(x: int, y: int, item := BELT, direction := Vector2i.RIGHT, distance := 0):
	var obj = b.create_building(item, ORIGIN + Vector2i(x, y))
	if item == BELT:
		obj.direction = direction
	elif distance:
		obj.setup(direction, distance)
	b._add_building(obj)
	return obj

func at(x: int, y: int):
	return b.get_building(ORIGIN + Vector2i(x, y))

func click_at(pos: Vector2, shift := false) -> void:
	mouse(pos, "move", shift)
	mouse(pos, "down", shift)
	mouse(pos, "up", shift)

func box(a: Vector2, z: Vector2) -> void:
	mouse(a)
	mouse(a, "down", false, true)
	mouse(z, "drag", false, true)

func run() -> void:
	await frames()
	b = gm.buildings
	tool = b.demolition
	inv = gm.player.inventory
	gm.player.global_position = b.terrain.map_to_local(ORIGIN)
	gm.camera.snap_to_player()
	await frames()
	gm.is_mouse_in_window = true
	inv.load_slot_save_data([])
	await frames()
	var bar: Rect2 = menu.bar.get_global_rect()
	check(menu.modes.inventory.position.x == 16 and menu.modes.inventory.position.y == bar.position.y
		and menu.modes.build_catalog.size == menu.modes.dismantle.size
		and menu.modes.build_catalog.get_index() < menu.slots[0].get_index()
		and absf(bar.get_center().x - view.size.x / 2.0) < 1 and bar.size.y == 48, "центр и порядок B 1–9 X %s %s" % [bar, view.size])
	for x in range(-5, 6):
		put(x, -5)
	mouse(screen(-5, -5))
	mouse(screen(-5, -5), "down")
	mouse(screen(5, -5), "drag")
	mouse(screen(5, -5), "up")
	check(removed == 0, "до X протяжка выключена")
	key(KEY_X)
	mouse(screen(-5, -5))
	check(tool.targets.size() == 1, "наведение")
	mouse(screen(-5, -5), "down")
	mouse(screen(5, -5), "drag")
	mouse(screen(-5, -5), "drag")
	mouse(screen(-5, -5), "up")
	check(removed == 11 and inv.get_amount("Iron Ingot") == 11, "быстрый проход туда и обратно")

	put(-5, -3)
	put(-4, -3, BELT, Vector2i.DOWN)
	put(-4, -2)
	put(-3, -2)
	put(-3, -3, BELT, Vector2i.DOWN)
	put(-2, -2, "Storage Crate")
	put(-5, -1)
	put(-4, -1)
	put(-3, -1)
	put(-6, -3, BELT, Vector2i.LEFT)
	put(-4, -4, BELT, Vector2i.UP)
	var middle := screen(-4, -2)
	mouse(middle, "move", true)
	await frames()
	check(tool.targets.size() == 5 and tool.targets.has(at(-5, -3)) and tool.targets.has(at(-3, -3)), "обе стороны, поворот и боковой вход")
	at(-4, -2).insert_item("Coal", 1)
	click_at(middle, true)
	check(removed == 16 and inv.get_amount("Coal") == 1 and at(-2, -2) and at(-4, -1) and at(-6, -3) and at(-4, -4), "возврат груза, машина и соседние ленты целы")

	put(1, -3)
	put(2, -3, BELT, Vector2i.DOWN)
	put(2, -2, BELT, Vector2i.LEFT)
	put(1, -2, BELT, Vector2i.UP)
	var full: Array = []
	for i in 18:
		full.append({Item = "Stone", Amount = 999})
	full[0] = {Item = "Iron Ingot", Amount = inv._get_stacksize("Iron Ingot") - 2}
	inv.load_slot_save_data(full)
	click_at(screen(2, -2), true)
	check(removed == 16 and at(1, -3) and at(2, -2), "не хватает места на всю петлю — ничего не снято")
	inv.load_slot_save_data([])
	click_at(screen(1, -3), true)
	check(removed == 20 and inv.get_amount("Iron Ingot") == 4, "кольцо ровно один раз")
	for x in range(6, 10):
		put(x, 0)
	mouse(screen(7, 0), "move", true)
	check(tool.blocked and tool.targets.size() == 4, "дальний конец блокирует всю цепь")
	click_at(screen(7, 0), true)
	check(removed == 20 and at(6, 0) and at(9, 0), "нет частичного сноса")

	put(-5, 2)
	var tunnel = put(-4, 2, "Underground Belt", Vector2i.RIGHT, 4)
	tunnel.segments[2].insert_item("Wood", 1)
	put(1, 2)
	put(-2, 2, BELT, Vector2i.UP)
	put(-4, 1, BELT, Vector2i.DOWN)
	click_at(screen(0, 2), true)
	check(removed == 23 and not at(-5, 2) and not at(1, 2) and at(-2, 2) and at(-4, 1)
		and inv.get_amount("Wood") == 1, "тоннель с выхода, груз и пересечение")

	put(2, 3, "Pipe")
	put(2, 3, "Stone Furnace")
	put(4, 3, "Warehouse").add("Coal", 7)
	put(7, 3, "Planetary Terminal")
	var a := screen(3, 4)
	var z := screen(7, 3)
	var hud: Vector2 = menu.slots[0].get_global_rect().get_center()
	for cancel in ["Esc", "right", "hud", "outside", "map", "inventory", "book"]:
		if not b.demolishing:
			key(KEY_X)
		a = screen(3, 4)
		z = screen(7, 3)
		box(a, z)
		check(tool.targets.size() == 2 and removed == 23, "рамка без сноса до %s (%s)" % [cancel, tool.targets.size()])
		match cancel:
			"Esc": key(KEY_ESCAPE)
			"right": mouse(z, "right")
			"hud": mouse(hud, "drag")
			"outside": mouse(Vector2(-2, 8), "drag")
			"map": key(KEY_M)
			"inventory": key(KEY_TAB)
			"book": key(KEY_P)
		mouse(z, "up")
		await frames()
		check(removed == 23 and tool.gesture == 0, "отмена " + cancel)
		if cancel in ["map", "inventory", "book"]:
			key(KEY_ESCAPE)
			await frames()
	if not b.demolishing:
		key(KEY_X)
	a = screen(3, 4)
	z = screen(7, 3)
	box(hud, z)
	mouse(z, "up")
	check(removed == 23, "нажатие сквозь HUD исключено")
	box(z, a)
	mouse(a, "up")
	check(removed == 25 and inv.get_amount("Coal") == 7 and at(7, 3) and at(2, 3) == b.get_pipe(ORIGIN + Vector2i(2, 3)), "обратная рамка, габариты, склад, терминал и труба под печью")
	click_at(screen(2, 3))
	check(removed == 26 and not at(2, 3), "отдельная труба")
	key(KEY_ESCAPE)
	print("FAILURES: ", failures)
	quit(failures)
