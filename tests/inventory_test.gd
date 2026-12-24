extends SceneTree

# Ввод в отдельный игровой viewport, системный курсор не участвует.
var view := SubViewport.new()
var gm
var inv
var ui
var bus
var failed := 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.save_manager.save_path = "user://test_inventory.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_inventory.cfg"
	gm.settings.apply_on_start = false
	view.size = Vector2i(1280, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	view.add_child(main)
	run.call_deferred()
	create_timer(30).timeout.connect(func() -> void: quit(1))

func frames(n: int = 4) -> void:
	for i in n:
		await process_frame

func check(ok: bool, label: String) -> void:
	print("  ok " if ok else "  FAIL ", label)
	if not ok:
		failed += 1

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		view.push_input(event, true)

func at(index: int) -> Vector2:
	return ui.slots[index].get_global_rect().get_center()

func motion(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	view.push_input(event, true)

func gesture(start: Vector2, end: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = start if down else end
		event.global_position = event.position
		motion(event.position)
		event.pressed = down
		event.button_index = button
		event.shift_pressed = shift
		view.push_input(event, true)

func shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames(16)
	var path := ProjectSettings.globalize_path("res://tests/logs/shots/")
	DirAccess.make_dir_recursive_absolute(path)
	check(view.get_texture().get_image().save_png(path + file + ".png") == OK, file)

func check_layout() -> void:
	var menu: Node = ui.get_node("../BuildMenu")
	var panel: Rect2 = ui.get_drop_rect()
	var quests: Rect2 = ui.get_node("../QuestHud")._button.get_global_rect()
	var engineer: Rect2 = ui.get_node("../TopBar/EngineerBook").get_global_rect()
	check(engineer.position == Vector2(16, 6) and engineer.size == quests.size and engineer.position.y == quests.position.y and engineer.end.x < quests.position.x and not ui.has_node("../TopBar/Statistics"), "слева только книга и задания")
	check(ui.grid.columns == 6 and ui.slots.size() == 18 and ui.grid.get_child_count() == 18, "6 × 3")
	var bounds: Rect2 = ui.panel.get_global_rect()
	check(ui.panel.get_parent() is CenterContainer and ui.panel.get_child(0) is VBoxContainer and ui.panel.get_child(0).get_theme_constant("separation") == 0, "общая рамка и секции без зазора")
	var compact: bool = ui.exchange != null and ui.exchange == gm.station_window
	var side := 38 if compact else 48
	var gap := 4 if compact else 6
	if compact:
		var right: Rect2 = ui.exchange.window.find_child("Production", true, false).get_global_rect()
		check(right.encloses(panel) and panel.size == Vector2(248, 134) and ui.grid.size == Vector2(248, 122), "компактная сетка справа")
		check(not ui.divider.visible and not ui.header.is_visible_in_tree() and panel.get_center().x == right.get_center().x, "без разделителя и заголовка")
	else:
		check(bounds.size.x == 352 and ui.MODULE_WIDTH == 352 and panel.size.x == 348, "рамка с двумя краями по 2 пикселя")
	check(ui.CELL == 48 and ui.GAP in [4, 5, 6], "размер ячеек и зазора")
	if ui.exchange and not compact:
		check(not ui.header.visible and not ui.status.is_visible_in_tree() and not ui.merge_button.is_visible_in_tree() and not ui.dismiss.is_visible_in_tree(), "под механизмом только сетка")
		check(panel.size.y == 172 and ui.grid.get_global_rect().position.y == panel.position.y + 6, "нет пустой строки вместо заголовка")
		var other: Rect2 = ui.exchange.get_drop_rect()
		var line: Rect2 = ui.divider.get_global_rect()
		check(ui.divider.visible and line == Rect2(panel.position.x, other.end.y, panel.size.x, 2) and line.end.y == panel.position.y, "разделитель ровно 2 px")
		check(other.position.x == panel.position.x and other.size.x == panel.size.x and bounds == panel.merge(other).grow(2), "единая рамка %s %s" % [other, panel])
	elif not compact:
		check(ui.header.is_visible_in_tree() and panel.size.y == 204 and panel.encloses(ui.status.get_global_rect()), "у отдельного окна свой заголовок и счётчик")
		check(not ui.divider.visible and bounds == panel.grow(2), "отдельная сетка без разделителя")
		check(panel.encloses(ui.dismiss.get_global_rect()), "крестик внутри")
	check(bounds.get_center().distance_to(Vector2(view.size) / 2.0) < 1 and Rect2(Vector2.ZERO, view.size).encloses(bounds), "центр и границы")
	check(not menu.visible, "нет наложения стройки")
	for i in 18:
		var slot: Control = ui.slots[i]
		var offset: Vector2 = Vector2(i % 6, floori(i / 6.0)) * (side + gap)
		check(slot.is_visible_in_tree() and panel.encloses(slot.get_global_rect()) and slot.get_global_rect().size == Vector2.ONE * side and slot.icon.size == Vector2.ONE * (24 if compact else 32) and at(i) == at(0) + offset and slot.slot_index == i, "место %d" % i)
		var assembler_pocket: bool = ui.exchange == gm.station_window and gm.station_window.machine != null and gm.station_window.machine.item_name == "Assembler"
		var centered_amount: bool = ui.exchange == null or assembler_pocket
		var alignment := HORIZONTAL_ALIGNMENT_CENTER if centered_amount else HORIZONTAL_ALIGNMENT_RIGHT
		check(slot.amount_label.horizontal_alignment == alignment, "выравнивание количества " + str(slot.amount_label.horizontal_alignment) + " / " + str(alignment))

func check_amounts(settings: LabelSettings, filter: int, context: String) -> void:
	check(ui.slots.all(func(slot: Control) -> bool:
		return slot.amount_label.label_settings == settings and slot.amount_label.texture_filter == filter and slot.amount_label.material == null
	), context)

func run() -> void:
	await frames()
	gm.is_mouse_in_window = true
	inv = gm.player.inventory
	ui = gm.player_inventory_ui
	var cell := Vector2i(18, 12)
	for x in range(10, 30):
		for y in range(6, 20):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	gm.player.global_position = gm.world.terrain.map_to_local(cell)
	gm.camera.snap_to_player()
	var old := [{}, {}, {}, {}, {}, {}, {}, {Item = "Iron Gear", Amount = 90}]
	inv.load_slot_save_data(old)
	check(inv.get_slots().size() == 18 and inv.get_capacity() == 1800 and ui.slots[7].amount == 90 and ui.slots[8].amount == 0, "8 → 18")
	var menu: Node = ui.get_node("../BuildMenu")
	check(not ui.visible and not ui.get_drop_rect().has_area() and menu.visible, "при ходьбе нет окна или скрытой цели")
	await frames()
	var bar_rect: Rect2 = menu.bar.get_global_rect()
	check(absf(bar_rect.get_center().x - view.size.x / 2.0) < 1 and bar_rect.size.y == 48, "хотбар в центре при ходьбе %s" % bar_rect)
	var sixteen: Array = inv.get_slots().slice(0, 16)
	sixteen[15] = {Item = "Stone", Amount = 2}
	inv.load_slot_save_data(sixteen)
	check(inv.get_slots().slice(0, 16) == sixteen and ui.slots[16].amount == 0 and ui.slots[17].amount == 0, "16 → 18 без перестановки")
	inv.load_slot_save_data(old)
	var arm := cell + Vector2i(1, 1)
	bus.add_item_to_inventory.emit("Robot Arm", 1)
	gm.buildings.place("Robot Arm", arm)
	await frames()
	var target: Vector2 = gm.world.terrain.get_global_transform_with_canvas() * gm.world.terrain.map_to_local(arm)
	motion(target)
	key(KEY_X)
	check(gm.buildings.demolishing and gm.buildings.get_building(arm) != null, "X не сносит на входе")
	var hud: Vector2 = menu.modes.dismantle.get_global_rect().get_center()
	gesture(hud, hud)
	check(not gm.buildings.demolishing and gm.buildings.get_building(arm) != null, "HUD перехватывает нажатие")
	key(KEY_X)
	gesture(target, target)
	key(KEY_ESCAPE)
	check(ui.slots[7].amount == 92 and inv.get_amount("Iron Gear") == 92 and not gm.buildings.get_building(arm), "разборка 90 + 2")
	var original_amount: LabelSettings = ui.slots[0].amount_label.label_settings
	var original_filter: int = ui.slots[0].amount_label.texture_filter
	key(KEY_TAB)
	await frames()
	check_layout()
	var tab_amount: LabelSettings = ui.slots[0].amount_label.label_settings
	var palette := load("res://UI/Theme/ui_style.gd")
	var font := UiText.face(&"Quantity")
	for label: Label in [ui.heading, ui.status, ui.slots[7].amount_label]:
		var role := &"Heading" if label == ui.heading else (&"Label" if label == ui.status else &"Quantity")
		check(label.label_settings.font == UiText.face(role) and label.label_settings.font_size == UiText.pixels(role) and label.texture_filter == UiText.FILTER, "Tab, стиль " + role)
	check(tab_amount == original_amount and tab_amount.font_color == original_amount.font_color and ui.heading.label_settings.font_color == palette.WHITE and ui.status.label_settings.font_color == palette.LIGHT, "цвета отдельного инвентаря")
	check_amounts(tab_amount, UiText.FILTER, "один локальный ресурс на 18 ячеек")
	var base := at(0)
	var original: Array = ui.slots.duplicate()
	check(ui.heading.text == "Инвентарь", "локализованный заголовок")
	var button: Vector2 = ui.dismiss.get_global_rect().get_center()
	gesture(button, button)
	await frames()
	check(not ui.visible and not ui.expanded and menu.visible, "крестик возвращает к ходьбе")
	view.size = Vector2i(1920, 1080)
	key(KEY_E)
	check(not ui.visible, "E свободна")
	key(KEY_TAB)
	await frames()
	check_layout()
	view.size = Vector2i(1280, 720)
	await frames()
	check(at(0) == base and ui.expanded, "Tab открывает ту же сетку")
	inv.load_slot_save_data([])
	check(ui.slots[0].item_name == "", "первое место свободно для новой стопки")
	inv.load_slot_save_data([{Item = "Iron Gear", Amount = 90}, {Item = "Iron Gear", Amount = 23}, {Item = "Stone", Amount = 8}])
	check(ui.slots[0].icon.scale.x < 1 and at(0) == base, "появление предмета анимирует иконку, сетка неподвижна")
	await create_timer(0.22).timeout
	check(ui.slots[0].icon.scale == Vector2.ONE and at(0) == base, "размер иконки восстановлен")
	var tooltip: Control = ui.get_node("../Tooltip")
	motion(at(2))
	await frames()
	check(tooltip.visible and tooltip.text.contains("разделить") and not tooltip.get_global_rect().intersects(ui.get_drop_rect()), "подсказка про ПКМ вне сетки")
	gesture(at(1), at(0))
	check(ui.slots[0].amount == 100 and ui.slots[1].amount == 13, "слияние и остаток")
	check(ui.slots[0].amount_label.scale.x < 1 and at(0) == base, "при слиянии анимируется только счётчик")
	await create_timer(0.22).timeout
	check(ui.slots[0].amount_label.scale == Vector2.ONE, "счётчик восстановился")
	gesture(at(1), at(2))
	check(ui.slots[1].item_name == "Stone" and ui.slots[2].amount == 13, "обмен")
	gesture(at(2), at(2), MOUSE_BUTTON_RIGHT)
	check(ui.slots[2].amount == 6 and ui.slots[3].amount == 7, "ПКМ")
	gesture(at(3), at(17), MOUSE_BUTTON_RIGHT)
	check(ui.slots[3].amount == 3 and ui.slots[17].amount == 4, "ПКМ в выбранный слот")
	var layout: Array = inv.get_slot_save_data()
	inv.load_slot_save_data(layout)
	check(inv.get_slots() == layout, "сохранение раскладки")
	key(KEY_TAB)
	await frames()
	check(not ui.slots[17].is_visible_in_tree() and ui.slots[17].amount == 4, "Tab прячет содержимое без потери")
	gm.settings.set_binding("inventory", KEY_I)
	key(KEY_TAB)
	key(KEY_E)
	check(not ui.expanded, "старые клавиши свободны")
	key(KEY_I)
	check(ui.expanded, "переназначение на I")
	key(KEY_I)
	check(not ui.expanded, "повторное нажатие закрывает")
	gm.settings.set_binding("inventory", 0)
	await frames()
	var backpack: Vector2 = menu.modes.inventory.get_global_rect().get_center()
	gesture(backpack, backpack)
	await frames()
	check(ui.expanded and ui.merge_button.visible and at(0) == base, "доступ через кнопку при снятии основной клавиши")
	key(KEY_ESCAPE)
	gm.settings.reset_binding("inventory")
	for item in ["Wood", "Coal", "Raw Copper", "Copper Wire", "Iron Ingot", "Gold Ingot"]:
		bus.add_item_to_inventory.emit(item, 12)
	await shot("inventory_world")
	check(menu.visible and not ui.visible, "хотбар в мире")
	bus.add_item_to_inventory.emit("Storage Crate", 1)
	gm.buildings.place("Storage Crate", arm)
	var crate = gm.buildings.get_building(arm)
	bus.storage_opened.emit(crate)
	await frames()
	check_layout()
	check(ui.exchange == gm.storage_panel and ui.slots == original, "те же узлы под ящиком")
	motion(at(17))
	await frames()
	check(tooltip.visible and tooltip.text.contains("1/2") and tooltip.text.contains("Shift") and not tooltip.get_global_rect().intersects(ui.get_drop_rect()), "подсказка о переносе сбоку")
	key(KEY_TAB)
	await frames()
	check(not ui.visible and not gm.storage_panel.is_open() and menu.visible, "Tab закрывает пару")
	bus.storage_opened.emit(crate)
	await frames()
	gesture(at(3), at(3), MOUSE_BUTTON_WHEEL_UP, true)
	check(crate.get_items().get("Iron Gear") == 3 and inv.get_amount("Iron Gear") == 110, "колесо ограничено выбранным стаком")
	gesture(at(17), at(17), MOUSE_BUTTON_LEFT, true)
	await frames()
	check(crate.get_items().get("Iron Gear") == 7 and ui.slots[17].amount == 0, "Shift в ящик")
	await shot("inventory_crate")
	var pos: Vector2 = gm.storage_panel.slots_grid.get_child(0).get_global_rect().get_center()
	gesture(pos, pos, MOUSE_BUTTON_LEFT, true)
	check(inv.get_amount("Iron Gear") == 113 and ui.slots[2].amount == 13, "Shift обратно")
	await frames()
	gesture(at(2), gm.storage_panel.get_drop_rect().get_center())
	await frames()
	check(crate.get_items().get("Iron Gear") == 13 and inv.get_amount("Iron Gear") == 100, "перетащили выбранную стопку в ящик")
	pos = gm.storage_panel.slots_grid.get_child(0).get_global_rect().get_center()
	gesture(pos, at(16))
	check(ui.slots[16].amount == 13 and inv.get_amount("Iron Gear") == 113, "перетащили обратно в заданное место")
	var gap: Vector2 = ui.divider.get_global_rect().get_center()
	gesture(at(16), gap)
	check(ui.slots[16].amount == 13 and crate.get_items().get("Iron Gear", 0) == 0, "промах в рамку отменяет перенос")
	var cross: Rect2 = gm.storage_panel.header.get_node("Close").get_global_rect()
	check(gm.storage_panel.get_drop_rect().encloses(cross), "крестик внутри ящика")
	gesture(cross.get_center(), cross.get_center())
	check(not gm.storage_panel.is_open(), "закрытие ящика мышью")
	var furnace_cell := cell + Vector2i(-3, -2)
	bus.add_item_to_inventory.emit("Stone Furnace", 1)
	gm.buildings.place("Stone Furnace", furnace_cell)
	var furnace = gm.buildings.get_building(furnace_cell)
	bus.station_opened.emit(furnace)
	await frames()
	check_layout()
	check(ui.exchange == gm.station_window and ui.slots == original, "те же узлы под печью")
	key(KEY_TAB)
	await frames()
	check(not ui.visible and not gm.station_window.is_open(), "Tab закрывает печь")
	bus.station_opened.emit(furnace)
	await frames()
	check(ui.slots[5].accepted and not ui.slots[0].accepted, "печь принимает уголь, шестерни не подходят")
	for index in [0, 5]:
		motion(at(index))
		await frames()
		var expected := "Железная шестерня" if index == 0 else "Уголь"
		check(tooltip.visible and tooltip.text == expected and not tooltip.icon_rect.visible and not tooltip.keys_box.visible, "у печи только имя предмета " + str(index))
		check(tooltip.position.x >= 4 and tooltip.get_global_rect().end.x <= view.size.x - 4, "подсказка в пределах экрана")
	var coal_style: StyleBoxFlat = ui.slots[5].get_theme_stylebox("panel")
	var gear_style: StyleBoxFlat = ui.slots[0].get_theme_stylebox("panel")
	check(coal_style.border_color == gear_style.border_color and coal_style.bg_color != gear_style.bg_color, "подходящее сырьё отличается только тоном")
	gesture(at(5), at(5), MOUSE_BUTTON_LEFT, true)
	check(inv.get_amount("Coal") < 12 and furnace.fuel_count > 0, "Shift в печь")
	await shot("inventory_station")
	await frames()
	for part in gm.station_window.transfer_cells:
		if part.Kind == "fuel":
			var fuel: Vector2 = part.Control.get_global_rect().get_center()
			gesture(fuel, fuel, MOUSE_BUTTON_LEFT, true)
			break
	check(inv.get_amount("Coal") == 11 and furnace.fuel_count == 0 and furnace.burning_item == "Coal", "Shift обратно из печи, один уголь уже горит")
	await frames()
	var returned: int = ui.slots.find_custom(func(slot: Control) -> bool: return slot.item_name == "Coal")
	gesture(at(returned), at(17))
	motion(at(17))
	await frames()
	check(ui.get_hovered_inv_slot() == original[17] and ui.slots[17].amount == 11, "наведение и перенос в 18-й слот станка")
	check(tooltip.visible and not tooltip.text.contains("Shift") and not tooltip.get_global_rect().intersects(ui.panel.get_global_rect()), "подсказка не закрывает каталог и не дублирует управление")
	gesture(at(17), at(17), MOUSE_BUTTON_RIGHT)
	await frames()
	check(furnace.fuel_count == 6 and ui.slots[17].amount == 5, "ПКМ из последней ячейки переносит половину")
	gesture(at(17), gm.station_window.get_drop_rect().get_center())
	await frames()
	check(furnace.fuel_count == 11 and ui.slots[17].amount == 0, "перетащили из 18-й ячейки в рабочую линию")
	for part in gm.station_window.transfer_cells:
		if part.Kind == "fuel":
			gesture(part.Control.get_global_rect().get_center(), at(17))
			break
	await frames()
	check(furnace.fuel_count == 0 and ui.slots[17].amount == 11, "перенос из топки в 18-ю ячейку")
	gesture(at(17), at(returned))
	var snapshot: Array = inv.get_slots()
	bus.storage_opened.emit(crate)
	await frames()
	check_layout()
	check(ui.slots == original and inv.get_slots() == snapshot and ui.exchange == gm.storage_panel, "печь → ящик, места сохранены")
	gm.storage_panel.close()
	ui.set_expanded(true)
	bus.station_opened.emit(furnace)
	await frames()
	check_amounts(original_amount, original_filter, "Tab → печь, исходные подписи")
	key(KEY_ESCAPE)
	await frames()
	check_layout()
	check(ui.expanded and ui.slots == original and inv.get_slots() == snapshot and not ui.exchange, "Esc возвращает отдельный инвентарь")
	var assembler = gm.buildings.create_building("Assembler", furnace_cell)
	gm.buildings.add_child(assembler)
	bus.station_opened.emit(assembler)
	await frames()
	var amount: Label = ui.slots[0].amount_label
	check(ui.exchange == gm.station_window and amount.material == UiText.digit_snap and amount.label_settings != tab_amount and amount.label_settings.font == font and amount.label_settings.font_size == 14 and tab_amount.font_size == 16, "сборщик 14 px без изменения Tab")
	key(KEY_ESCAPE)
	await frames()
	check_amounts(tab_amount, UiText.FILTER, "сборщик → Tab после восстановления сетки")
	assembler.queue_free()
	ui.set_expanded(false)
	gm.station_window.close()
	await frames()
	gm.player.hotbar.assign(1, "Conveyor Belt")
	key(KEY_2)
	await frames()

	check(gm.buildings.build_item == "Conveyor Belt" and not ui.visible and menu.can_afford("Conveyor Belt") and inv.get_amount("Iron Ingot") == 12, "12 секций при скрытом инвентаре")
	gm.buildings.place("Conveyor Belt", cell + Vector2i(2, 0))
	check(inv.get_amount("Iron Ingot") == 11 and not ui.visible, "расход обновляется при укладке")
	key(KEY_ESCAPE)
	check(not menu.is_open() and gm.buildings.build_item == "", "Esc снимает стройку")

	check(inv.move_stack(16, 17, 2), "17 → 18")
	check(gm.save_manager.save_game(false), "запись отдельного тестового мира")
	var saved: Array = inv.get_slots()
	inv.load_slot_save_data([])
	check(gm.save_manager.load_game() and inv.get_slots() == saved and ui.slots[16].amount == 11 and ui.slots[17].amount == 2, "точные места и числа после чтения с диска")
	var full: Array = []
	for i in 18:
		full.append({Item = "Stone", Amount = 2 if i == 17 else 1})
	inv.load_slot_save_data(full)
	await frames()
	key(KEY_TAB)
	await frames()
	check(ui.status.text == "18/18" and ui.is_full() and ui.merge_button.visible and inv.split_slot(17) < 0, "полная сетка, можно объединить")
	check(ui.status.label_settings.font_color == palette.ORANGE, "18/18 оранжевым")
	check(not inv.can_exchange({}, {"Wood": 1}) and inv.can_exchange({"Stone": 1}, {"Wood": 1}), "вместимость разделённых стаков")
	crate = gm.buildings.get_building(arm)
	crate.add("Wood", 5)
	bus.storage_opened.emit(crate)
	await frames()
	check_amounts(original_amount, original_filter, "Tab → ящик, исходные подписи")
	pos = gm.storage_panel.slots_grid.get_child(0).get_global_rect().get_center()
	gesture(pos, pos, MOUSE_BUTTON_LEFT, true)
	check(inv.get_amount("Wood") == 0 and crate.get_items().get("Wood") == 5, "полный инвентарь сохраняет груз в ящике")
	key(KEY_ESCAPE)
	await frames()
	check(ui.expanded and ui.visible and not ui.exchange and ui.slots == original, "возврат в ранее открытый инвентарь")
	check_amounts(tab_amount, UiText.FILTER, "ящик → Tab, тот же ресурс")
	button = ui.merge_button.get_global_rect().get_center()
	gesture(button, button)
	await frames()
	check(inv.get_amount("Stone") == 19 and ui.slots[0].amount == 19 and not ui.merge_button.visible, "одной командой объединили без потери")
	key(KEY_ESCAPE)
	var disk_cell := cell + Vector2i(1, -3)
	bus.add_item_to_inventory.emit("Disk Workbench", 1)
	gm.buildings.place("Disk Workbench", disk_cell)
	var bench = gm.buildings.get_building(disk_cell)
	bus.disk_workbench_opened.emit(bench)
	await frames()
	check_layout()
	bus.add_item_to_inventory.emit("Data Disk 1K", 1)
	bench.insert("Data Disk 1K")
	gm.disk_workbench_panel._refresh()
	await frames()
	check(gm.disk_workbench_panel.has_disk(), "вставлен диск")
	check_layout()
	key(KEY_ESCAPE)
	quit(1 if failed else 0)
