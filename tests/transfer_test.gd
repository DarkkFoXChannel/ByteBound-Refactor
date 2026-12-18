extends SceneTree

# Перенос стопок мышью: щелчки, колесо, перетаскивание, бросок в мир, Q
var view := SubViewport.new()
var main: Node
var gm
var bus
var world
var inv
var panel
var transfer
var crate
var control_down := false
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_transfer.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	view.size = Vector2i(1280, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.add_child(main)
	create_timer(40).timeout.connect(func() -> void: quit(1))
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

func move_mouse(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	view.push_input(motion, true)
	await frames(2)

func button(index: MouseButton, pressed: bool, ctrl: bool = false, shift: bool = false) -> void:
	var pos := view.get_mouse_position()
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	if pressed and index == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	elif pressed and index == MOUSE_BUTTON_RIGHT:
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	view.push_input(event, true)
	await frames(2)

func click(at: Vector2, index: MouseButton = MOUSE_BUTTON_LEFT, ctrl: bool = false) -> void:
	await move_mouse(at)
	await button(index, true, ctrl)
	await button(index, false, ctrl)

func wheel(at: Vector2, up: bool, shift: bool = false) -> void:
	await move_mouse(at)
	var index: MouseButton = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	await button(index, true, false, shift)
	await button(index, false, false, shift)

# Зажать, протащить в несколько шагов, отпустить
func drag(from: Vector2, to: Vector2, index: MouseButton = MOUSE_BUTTON_LEFT, before_release: Callable = Callable()) -> void:
	await move_mouse(from)
	await button(index, true)
	for step in range(1, 6):
		await move_mouse(from.lerp(to, step / 5.0))
	if before_release.is_valid():
		await before_release.call()
	await button(index, false)

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.ctrl_pressed = code == KEY_Q and control_down
	if code == KEY_CTRL:
		control_down = pressed
	event.pressed = pressed
	view.push_input(event, true)
	await frames(2)

func inv_slot(item: String) -> Vector2:
	for slot in gm.player_inventory_ui.slots:
		if slot.item_name == item:
			return slot.get_global_rect().get_center()
	check(false, "предмет отсутствует: " + item)
	return Vector2.ZERO

func crate_slot(item: String) -> Vector2:
	for slot in panel.slots_grid.get_children():
		if slot.item == item:
			return slot.get_global_rect().get_center()
	return Vector2.ZERO

func clear_inventory() -> void:
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])

func drops_of(item: String) -> Array:
	return world.drops.get_children().filter(func(d): return d.item == item)

func run() -> void:
	await frames(5)
	gm.is_mouse_in_window = true
	bus = root.get_node("EventBus")
	world = gm.world
	inv = gm.player.inventory
	panel = gm.storage_panel
	transfer = gm.item_transfer
	check(transfer != null and transfer.get_parent() == main.get_node("UI") and transfer.get_index() == main.get_node("UI").get_child_count() - 1, "слой переноса поверх интерфейса")
	for x in range(10, 30):
		for y in range(6, 20):
			world.gather_layer.set_cell(Vector2i(x, y), -1)
	var c := Vector2i(18, 12)
	gm.player.global_position = world.terrain.map_to_local(c)
	gm.camera.snap_to_player()
	clear_inventory()
	bus.add_item_to_inventory.emit("Storage Crate", 1)
	gm.buildings.place("Storage Crate", c + Vector2i(1, 1))
	crate = gm.buildings.get_building(c + Vector2i(1, 1))
	crate.add("Coal", 30)
	bus.add_item_to_inventory.emit("Wood", 20)
	bus.add_item_to_inventory.emit("Stone", 10)
	bus.storage_opened.emit(crate)
	await frames(5)
	check(panel.is_open(), "ящик открыт")

	print("== Щелчки")
	await click(inv_slot("Wood"))
	check(crate.get_items().get("Wood", 0) == 20 and inv.get_amount("Wood") == 0, "ЛКМ: всё дерево в ящик")
	await frames(3)
	await click(crate_slot("Wood"), MOUSE_BUTTON_RIGHT)
	check(inv.get_amount("Wood") == 10 and crate.get_items().get("Wood", 0) == 10, "ПКМ по ящику: половина (10)")
	await click(crate_slot("Wood"), MOUSE_BUTTON_LEFT, true)
	check(inv.get_amount("Wood") == 11, "Ctrl+ЛКМ: одна штука")

	print("== Колесо")
	await wheel(inv_slot("Wood"), true)
	check(inv.get_amount("Wood") == 10 and crate.get_items().get("Wood", 0) == 10, "колесо вверх над инвентарём: одна в ящик")
	await wheel(inv_slot("Wood"), true, true)
	check(inv.get_amount("Wood") == 0 and crate.get_items().get("Wood", 0) == 20, "Shift+колесо: десять")
	await frames(3)
	await wheel(crate_slot("Wood"), false)
	check(inv.get_amount("Wood") == 0 and crate.get_items().get("Wood", 0) == 20, "колесо вниз над ящиком: обратно из инвентаря (дерева там нет)")
	await wheel(crate_slot("Wood"), true)
	check(inv.get_amount("Wood") == 1, "колесо вверх над ящиком: одна в инвентарь")
	await wheel(inv_slot("Wood"), false)
	check(inv.get_amount("Wood") == 2, "колесо вниз над инвентарём: ещё одна из ящика")

	print("== Перетаскивание")
	var destination: Control = gm.player_inventory_ui.slots[17]
	var check_green := func() -> void:
		check(transfer.drag.size() > 0 and transfer.highlight_rect == destination.get_global_rect() and transfer.highlight_color == transfer.FITS_COLOR, "над инвентарём зелёная рамка")
		check(not main.get_node("UI/Tooltip").visible, "подсказка спрятана, пока стопка на курсоре")
	await drag(crate_slot("Coal"), destination.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, check_green)
	check(inv.get_amount("Coal") == 30 and crate.get_items().get("Coal", 0) == 0, "уголь перетащен в инвентарь целиком")
	check(not transfer.highlight_rect.has_area() and not transfer.held_icon.visible, "рамка и стопка на курсоре сняты")
	await frames(3)
	var wheel_down_twice := func() -> void:
		check(transfer.drag.get("Amount", 0) == 15, "ПКМ-перетаскивание взяло половину: %s" % transfer.drag.get("Amount", 0))
		await button(MOUSE_BUTTON_WHEEL_DOWN, true)
		await button(MOUSE_BUTTON_WHEEL_DOWN, true)
		check(transfer.drag.get("Amount", 0) == 13, "колесо во время переноса: 13")
	await drag(inv_slot("Coal"), panel.get_drop_rect().get_center(), MOUSE_BUTTON_RIGHT, wheel_down_twice)
	check(crate.get_items().get("Coal", 0) == 13 and inv.get_amount("Coal") == 17, "в ящик ушло 13 угля")

	print("== Отмена")
	var press_esc := func() -> void:
		await key(KEY_ESCAPE, true)
		await key(KEY_ESCAPE, false)
	await drag(inv_slot("Coal"), panel.get_drop_rect().get_center(), MOUSE_BUTTON_LEFT, press_esc)
	check(inv.get_amount("Coal") == 17 and not transfer.is_busy() and not main.get_node("UI/PauseMenu").visible, "Esc отменил перенос, меню паузы не открылось")
	await drag(inv_slot("Coal"), inv_slot("Coal") + Vector2(26, 0))
	check(inv.get_amount("Coal") == 17, "отпустил над тем же окном — ничего")

	print("== Бросок в мир")
	panel.close()
	gm.player_inventory_ui.set_expanded(true)
	await frames(3)
	var player_pos: Vector2 = gm.player.global_position
	var near_target: Vector2 = view.get_canvas_transform() * (player_pos + Vector2(-64, -132))
	await drag(inv_slot("Stone"), near_target)
	check(inv.get_amount("Stone") == 0, "камень брошен")
	await wait(0.8)
	var stones: Array = drops_of("Stone")
	check(stones.size() == 1 and stones[0].global_position.distance_to(player_pos + Vector2(-64, -132)) < 3.0, "лёг в точку под курсором")
	var far_target: Vector2 = view.get_canvas_transform() * (player_pos + Vector2(280, 0))
	await drag(inv_slot("Coal"), far_target)
	await wait(0.8)
	var coal_drop: Array = drops_of("Coal")
	var center: Vector2 = world.terrain.map_to_local(c)
	check(coal_drop.size() == 1 and absf(coal_drop[0].global_position.x - center.x) <= 4.5 * 32.0 and coal_drop[0].global_position.x > center.x + 100.0, "далёкая точка — не дальше рабочего квадрата: %s" % (coal_drop[0].global_position - center if coal_drop.size() == 1 else "-"))

	bus.storage_opened.emit(crate)
	await frames(3)
	print("== Q рядом с игроком")
	bus.add_item_to_inventory.emit("Wood", 18)
	var wood_before: int = inv.get_amount("Wood")
	await move_mouse(inv_slot("Wood"))
	await key(KEY_Q, true)
	await key(KEY_Q, false)
	check(inv.get_amount("Wood") == wood_before - 1, "Q: одна штука")
	await key(KEY_CTRL, true)
	await key(KEY_Q, true)
	await key(KEY_Q, false)
	await key(KEY_CTRL, false)
	check(inv.get_amount("Wood") == 0, "Ctrl+Q: вся стопка")
	await wait(0.6)
	var wood_drops: Array = drops_of("Wood")
	var all_near: bool = wood_drops.size() == 2
	for d in wood_drops:
		all_near = all_near and d.global_position.distance_to(gm.player.global_position) <= 23.0
	check(all_near, "упало рядом с игроком")
	await move_mouse(crate_slot("Coal"))
	await key(KEY_Q, true)
	await key(KEY_Q, false)
	check(crate.get_items().get("Coal", 0) == 12, "Q над ящиком роняет из ящика")
	await wait(1.5)
	check(drops_of("Wood").size() == 2 and inv.get_amount("Wood") == 0, "стоя на месте, своё выброшенное не подбирается")
	gm.player.global_position += Vector2(0, 80)
	await wait(0.3)
	gm.player.global_position -= Vector2(0, 80)
	await wait(1.0)
	check(drops_of("Wood").is_empty() and inv.get_amount("Wood") == wood_before, "отошёл и вернулся — подобрал: %d" % inv.get_amount("Wood"))

	print("== Без хранилища")
	panel.close()
	await frames(2)
	bus.add_item_to_inventory.emit("Stone Furnace", 1)
	await frames(2)
	await click(inv_slot("Stone Furnace"))
	check(gm.buildings.build_item == "Stone Furnace", "ЛКМ по постройке — режим стройки")
	gm.buildings.set_build_item("")
	gm.player_inventory_ui.set_expanded(true)
	await frames(2)
	await wheel(inv_slot("Wood"), true)
	check(inv.get_amount("Wood") == wood_before, "колесо без открытого хранилища ничего не делает")

	print("== Пауза посреди переноса")
	bus.storage_opened.emit(crate)
	await frames(3)
	await move_mouse(inv_slot("Wood"))
	await button(MOUSE_BUTTON_LEFT, true)
	await move_mouse(inv_slot("Wood") + Vector2(40, -40))
	check(transfer.drag.size() > 0, "стопка на курсоре")
	main.get_node("UI/PauseMenu").open()
	await frames(2)
	main.get_node("UI/PauseMenu").close()
	await button(MOUSE_BUTTON_LEFT, false)
	check(not transfer.is_busy() and inv.get_amount("Wood") == wood_before, "пауза отменила перенос, ничего не пропало")

	print("FAILURES: ", failures)
	quit(failures)
