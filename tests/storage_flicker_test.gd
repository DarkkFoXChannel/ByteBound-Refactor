extends SceneTree

# Склад сети меняется каждый кадр (как при работе машин) — ячейки не пересоздаются, клики доходят
var main: Node
var gm
var bus
var failures: int = 0
var network
var churn_enabled: bool = false
var churn_frame: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_flicker.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	process_frame.connect(_churn)
	run.call_deferred()

# Дробилка забирает всё, бур приносит снова: предмет то есть, то нет
func _churn() -> void:
	if not churn_enabled:
		return
	churn_frame += 1
	if churn_frame % 2 == 0:
		network.put("Crushed Copper", 3)
	else:
		network.take("Crushed Copper", network.get_amount("Crushed Copper"))
	network.put("Coal", 1)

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

func mouse_button(viewport_pos: Vector2, pressed: bool) -> void:
	var pos: Vector2 = to_window(viewport_pos)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	if pressed:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)

func find_slot(item: String) -> Control:
	for slot in gm.storage_panel.slots_grid.get_children():
		if slot.item == item:
			return slot
	return null

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	var buildings = gm.buildings
	# Клетка 16: линия кабеля, машины 2x2 под ней, терминал над ней; кабель под каждой машиной
	var cells := {
		Vector2i(34, 22): "Burner Generator", Vector2i(36, 22): "Network Core", Vector2i(38, 22): "Storage Drive", Vector2i(42, 18): "Network Terminal",
	}
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 16)
	for cable_cell in [Vector2i(42, 20)] + range(34, 44).map(func(x: int) -> Vector2i: return Vector2i(x, 21)):
		bus.add_item_to_inventory.emit("Data Cable", 1)
		buildings.place("Data Cable", cable_cell)
	for cell in cells:
		bus.add_item_to_inventory.emit(cells[cell], 1)
		buildings.place(cells[cell], cell)
		for area_cell in buildings.get_building(cell).get_cells():
			if buildings.get_cable(area_cell) == null:
				bus.add_item_to_inventory.emit("Data Cable", 1)
				buildings.place("Data Cable", area_cell)
	buildings.get_building(Vector2i(34, 22)).enqueue("Burn Coal", 50)
	var drive = buildings.get_building(Vector2i(38, 22))
	drive.add("Data Disk 4K", 4)
	for item in ["Iron Ingot", "Copper Wire", "Coal", "Crushed Copper", "Glass"]:
		drive.insert_item(item, 40)
	await frames(10)
	var terminal = buildings.get_building(Vector2i(42, 18))
	network = terminal.data_network
	check(terminal.is_data_online(), "сеть онлайн")
	bus.storage_opened.emit(terminal)
	await frames(3)
	var panel = gm.storage_panel
	check(panel.is_open(), "терминал открыт")

	var iron_slot: Control = find_slot("Iron Ingot")
	var copper_slot: Control = find_slot("Crushed Copper")
	var iron_rect: Rect2 = iron_slot.get_global_rect()
	var iron_id: int = iron_slot.get_instance_id()
	var slot_count: int = panel.slots_grid.get_child_count()
	await move_mouse(iron_rect.get_center())
	churn_enabled = true
	await frames(30)
	check(is_instance_valid(iron_slot) and iron_slot.get_instance_id() == find_slot("Iron Ingot").get_instance_id() and iron_slot.get_instance_id() == iron_id, "ячейка железа та же после 30 кадров изменений")
	check(iron_slot.get_global_rect() == iron_rect, "ячейка не сдвинулась")
	check(panel.slots_grid.get_child_count() == slot_count, "число ячеек не скачет: %d" % panel.slots_grid.get_child_count())
	check(root.gui_get_hovered_control() == iron_slot.get_node("Button"), "наведение держится на ячейке")
	check(is_instance_valid(copper_slot) and find_slot("Crushed Copper") == copper_slot, "пропадающий предмет держит свою ячейку")

	# Нажатие и отпускание с изменениями сети между ними — раньше клик терялся
	var before: int = gm.player.inventory.get_amount("Iron Ingot")
	for attempt in 5:
		var stored: int = network.get_amount("Iron Ingot")
		if stored == 0:
			drive.insert_item("Iron Ingot", 10)
			await frames(2)
			stored = network.get_amount("Iron Ingot")
		var had: int = gm.player.inventory.get_amount("Iron Ingot")
		mouse_button(iron_rect.get_center(), true)
		await frames(3)
		mouse_button(iron_rect.get_center(), false)
		await frames(2)
		check(gm.player.inventory.get_amount("Iron Ingot") > had, "клик %d взял железо (%d -> %d)" % [attempt + 1, had, gm.player.inventory.get_amount("Iron Ingot")])
		# возвращаем, чтобы влезало в инвентарь
		panel.deposit("Iron Ingot")
		await frames(2)
	check(gm.player.inventory.get_amount("Iron Ingot") == before, "железо вернулось на склад")

	# Ноль: бледная ячейка, клик по ней ничего не делает
	churn_enabled = false
	network.take("Crushed Copper", network.get_amount("Crushed Copper"))
	await frames(3)
	check(find_slot("Crushed Copper") == copper_slot and copper_slot.amount_label.text == "0" and copper_slot.modulate.a < 1.0, "закончившийся предмет — бледный 0")
	var texts_before: int = main.get_node("UI/FloatingTexts").get_child_count()
	panel.withdraw("Crushed Copper")
	await frames(2)
	check(main.get_node("UI/FloatingTexts").get_child_count() == texts_before, "клик по нулю без сообщения")
	network.put("Crushed Copper", 5)
	await frames(3)
	check(copper_slot.amount_label.text == "5" and is_equal_approx(copper_slot.modulate.a, 1.0), "предмет вернулся в ту же ячейку")

	# Переоткрытие: нулевые ячейки убираются
	network.take("Crushed Copper", 5)
	panel.close()
	bus.storage_opened.emit(terminal)
	await frames(3)
	check(find_slot("Crushed Copper") == null, "после переоткрытия нуля нет")
	check(not panel.empty_label.visible, "надпись Empty скрыта")

	print("FAILURES: ", failures)
	quit(failures)
