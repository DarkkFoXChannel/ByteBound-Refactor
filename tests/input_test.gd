extends SceneTree

var main: Node
var gm
var bus
var inv
var buildings
var failures: int = 0

func _initialize() -> void:
	var save_manager = root.get_node("GameManager").save_manager
	save_manager.save_path = "user://test_playtest.sav"
	save_manager.is_autosave_enabled = false
	root.get_node("GameManager").settings.settings_path = "user://test_settings.cfg"
	root.get_node("GameManager").settings.apply_on_start = false
	if FileAccess.file_exists(save_manager.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_manager.save_path))
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame


# Клетка 16: постройка 2x2 из старой клетки c (32) стоит в 2c, объект карты — в 2c+1
func c16(old: Vector2i) -> Vector2i:
	return old * 2

func o16(old: Vector2i) -> Vector2i:
	return old * 2 + Vector2i.ONE

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func cell_screen(cell: Vector2i) -> Vector2:
	return root.get_canvas_transform() * (Vector2(cell) * 32.0 + Vector2(16, 16))

# Середина клетки объекта карты (клетка 16): середина старой клетки — ровно на границе новых
func object_screen(old: Vector2i) -> Vector2:
	return root.get_canvas_transform() * (Vector2(o16(old)) * 16.0 + Vector2(8, 8))

# Координаты в тесте — внутренние (холст игры); окно может быть другого размера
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

func click(viewport_pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await move_mouse(viewport_pos)
	var pos: Vector2 = to_window(viewport_pos)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		if pressed:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		Input.parse_input_event(event)
		await frames(2)

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(2)

func rect_center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()

func inventory_slot(item: String) -> Control:
	for slot in gm.player_inventory_ui.slots:
		if slot.item_name == item:
			return slot
	return null

func run() -> void:
	await frames(5)
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	inv = gm.player.inventory
	buildings = gm.buildings
	gm.player.global_position = Vector2(11, 5) * 32.0 + Vector2(16, 16)
	await frames(30)

	print("== C открывает и закрывает книгу рецептов")
	var book = main.get_node("UI/RecipeBook")
	await key(KEY_C)
	check(book.is_open, "C открыл книгу")
	await key(KEY_C)
	check(not book.is_open, "C закрыл книгу")

	print("== Снаряжение надевается щелчком в кармане")
	bus.add_item_to_inventory.emit("Wood", 30)
	bus.add_item_to_inventory.emit("Backpack", 1)
	await key(KEY_TAB)
	await frames(2)
	await click(rect_center(inventory_slot("Backpack")))
	check(gm.player.equipment.is_equipped("Backpack") and inv.get_amount("Backpack") == 0, "щелчок по рюкзаку в кармане надел его")
	await key(KEY_TAB)
	# F по интерфейсу не должен собирать ресурсы за книгой
	await key(KEY_C)
	await frames(2)
	var tree_cell := Vector2i(4, 2)
	await move_mouse(rect_center(book.page_panel))
	await key(KEY_F)
	check(gm.buildings.get_parent().get_object_at(o16(tree_cell)) != "", "F над книгой ничего не собрал")
	await key(KEY_ESCAPE)
	check(not book.is_open, "Esc закрыл книгу")

	print("== Строительство мышью")
	bus.add_item_to_inventory.emit("Stone Furnace", 2)
	await key(KEY_TAB)
	await frames(2)
	var slot = inventory_slot("Stone Furnace")
	await click(rect_center(slot))
	check(buildings.build_item == "Stone Furnace", "клик по печи в инвентаре включил стройку")
	await click(cell_screen(Vector2i(13, 5)))
	check(buildings.get_building(c16(Vector2i(13, 5))) != null, "ЛКМ поставил печь")
	check(buildings.build_item == "Stone Furnace", "стройка продолжается (осталась 1)")
	await click(cell_screen(Vector2i(14, 5)), MOUSE_BUTTON_RIGHT)
	check(buildings.build_item == "", "ПКМ отменил стройку")
	check(buildings.get_building(c16(Vector2i(14, 5))) == null, "ПКМ ничего не поставил")

	print("== F и X по постройке")
	await move_mouse(cell_screen(Vector2i(13, 5)))
	await key(KEY_F)
	check(gm.station_window.machine == buildings.get_building(c16(Vector2i(13, 5))), "F открыл окно печи")
	await key(KEY_ESCAPE)
	await move_mouse(cell_screen(Vector2i(13, 5)))
	var tooltip = main.get_node("UI/Tooltip")
	await create_timer(2.1).timeout
	check(tooltip.visible and tooltip.text == gm.settings.menu_text("Каменная печь\nНет сырья", "Stone Furnace\nNo input"), "подсказка над печью: " + tooltip.text.replace("\n", " | "))
	var stone_before_x: int = inv.get_amount("Stone")
	await key(KEY_X)
	check(buildings.get_building(c16(Vector2i(13, 5))) != null, "X только включает режим")
	await click(cell_screen(Vector2i(13, 5)))
	await key(KEY_ESCAPE)
	check(buildings.get_building(c16(Vector2i(13, 5))) == null, "X разобрал печь")
	check(inv.get_amount("Stone Furnace") == 1 and inv.get_amount("Stone") == stone_before_x + 12, "разборка вернула цену печи — 12 камня, а не печь")

	print("== Дальность")
	var far_tree := Vector2i(5, 3)
	await move_mouse(object_screen(far_tree))
	await frames(2)
	check(not tooltip.visible, "дальнее дерево на экране: подсказки нет")
	bus.add_item_to_inventory.emit("Storage Crate", 1)
	buildings.place("Storage Crate", c16(Vector2i(15, 5)))
	gm.player.global_position = Vector2(9, 5) * 32.0 + Vector2(16, 16)
	await frames(30)
	await move_mouse(cell_screen(Vector2i(15, 5)))
	await create_timer(2.1).timeout
	check(not tooltip.visible, "за пределами досягаемости подсказка ящика скрыта")
	bus.cell_dismantle.emit(Vector2(15, 5) * 32.0 + Vector2(16, 16))
	check(buildings.get_building(c16(Vector2i(15, 5))) != null, "X издалека не разбирает")
	gm.player.global_position = Vector2(11, 5) * 32.0 + Vector2(16, 16)
	await frames(30)
	buildings.dismantle(c16(Vector2i(15, 5)))
	bus.remove_item_from_inventory.emit("Storage Crate", 1)
	await move_mouse(object_screen(far_tree))
	await frames(2)
	var wood_far: int = inv.get_amount("Wood")
	await key(KEY_F)
	check(inv.get_amount("Wood") == wood_far and gm.world.get_object_at(o16(far_tree)) == "Tree", "F по дальнему дереву ничего не собрал")
	bus.add_item_to_inventory.emit("Stone Furnace", 1)
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(18, 5))), "за 9x9 строить нельзя")
	check(buildings.can_place("Stone Furnace", c16(Vector2i(15, 5))), "в 4 клетках строить можно")

	print("== Курсор за окном")
	await move_mouse(object_screen(Vector2i(13, 3)))
	Input.warp_mouse(Vector2(-300, -300))
	await frames(10)
	print("  окно само заметило уход курсора: ", not gm.is_mouse_in_window)
	if gm.is_mouse_in_window:
		root.mouse_exited.emit()
	await frames(2)
	check(not tooltip.visible, "курсор за окном — подсказки нет")
	var stone_before: int = inv.get_amount("Stone")
	await key(KEY_F)
	check(inv.get_amount("Stone") == stone_before, "F с курсором за окном ничего не делает")
	root.mouse_entered.emit()
	await move_mouse(object_screen(Vector2i(13, 3)))
	await create_timer(0.2).timeout
	check(tooltip.visible, "курсор вернулся — подсказка снова есть")

	print("== Добыча ЛКМ")
	gm.buildings.set_build_item("")
	gm.player.global_position = Vector2(5, 2) * 32.0 + Vector2(16, 16)
	gm.camera.snap_to_player()
	await frames(5)
	await move_mouse(object_screen(tree_cell))
	await create_timer(0.2).timeout
	check(tooltip.visible and tooltip.text == gm.settings.menu_text("Дерево", "Tree") and tooltip.resource_tag.health == 5, "над деревом название и полная шкала")
	var wood_before: int = inv.get_amount("Wood")
	await key(KEY_F)
	check(inv.get_amount("Wood") == wood_before and gm.world.get_object_at(o16(tree_cell)) == "Tree", "F дерево не собирает")
	# зажатая ЛКМ рубит дерево, добыча притягивается
	await move_mouse(object_screen(tree_cell))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = to_window(object_screen(tree_cell))
	press.global_position = press.position
	Input.parse_input_event(press)
	await frames(3)
	await create_timer(2.5).timeout
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	release.button_mask = 0
	Input.parse_input_event(release)
	await create_timer(1.5).timeout
	check(gm.world.get_object_at(o16(tree_cell)) == "" and inv.get_amount("Wood") > wood_before, "ЛКМ срубила дерево, дерево в инвентаре: %d" % inv.get_amount("Wood"))

	print("== Ящик: положить и взять кликом")
	gm.player.global_position = Vector2(11, 5) * 32.0 + Vector2(16, 16)
	await frames(30)
	bus.add_item_to_inventory.emit("Storage Crate", 1)
	await key(KEY_TAB)
	await frames(2)
	await click(rect_center(inventory_slot("Storage Crate")))
	await click(cell_screen(Vector2i(11, 7)))
	check(buildings.get_building(c16(Vector2i(11, 7))) != null and "storage_cell" in buildings.get_building(c16(Vector2i(11, 7))), "ящик поставлен")
	# Дерева хватает на следующий ящик — стройка продолжается, ПКМ её отменяет
	check(buildings.build_item == "Storage Crate", "стройка продолжается: ящик оплачивается деревом")
	await click(cell_screen(Vector2i(13, 7)), MOUSE_BUTTON_RIGHT)
	check(buildings.build_item == "", "ПКМ отменил стройку")
	await move_mouse(cell_screen(Vector2i(11, 7)))
	await key(KEY_F)
	check(gm.storage_panel.is_open(), "F открыл ящик")
	await frames(2)
	await click(rect_center(inventory_slot("Wood")))
	var crate = buildings.get_building(c16(Vector2i(11, 7)))
	check(crate.get_items().has("Wood") and inv.get_amount("Wood") == 0, "клик положил дерево в ящик")
	check(buildings.build_item == "", "клик по предмету при открытом ящике не включил стройку")
	await frames(2)
	var crate_slot = gm.storage_panel.slots_grid.get_child(0)
	await click(rect_center(crate_slot))
	check(inv.get_amount("Wood") > 0 and not crate.get_items().has("Wood"), "клик забрал дерево из ящика")
	await key(KEY_ESCAPE)
	check(not gm.storage_panel.visible, "Esc закрыл ящик")

	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
