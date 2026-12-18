extends SceneTree

# Два склада, смешанный груз, отводы по нескольким сторонам и сохранение мира.
# Если запустить с графикой, оставляет снимки в tests/logs/shots.
const AT := Vector2i(36, 26)
const EAST := Vector2i(3, 0)
const SOUTH := Vector2i(1, 3)
const WEST := Vector2i(-1, 2)
const NORTH := Vector2i(0, -1)
var main: Node
var gm
var db
var bus
var b
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	db = root.get_node("Database")
	bus = root.get_node("EventBus")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_warehouse.sav"
	gm.save_manager.pending_seed = 42
	spawn()
	run.call_deferred()
	create_timer(60.0, true, false, true).timeout.connect(func() -> void: quit(1))

func spawn() -> void:
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func put(item: String, cell: Vector2i, direction: Vector2i = Vector2i.RIGHT):
	bus.add_item_to_inventory.emit(item, 1)
	b.build_direction = direction
	b.place(item, cell)
	return b.get_building(cell)

func buy(item: String, cell: Vector2i):
	var cost: Dictionary = db.get_build_cost(item)
	for part in cost:
		bus.add_item_to_inventory.emit(part, cost[part])
	check(db.is_item_open(item) and b.can_place(item, cell), "доступен за детали из кармана — " + item)
	b.place(item, cell)
	check(gm.player.inventory.inventory_list.is_empty(), "цена списана полностью")
	return b.get_building(cell)

func click(button: Button, key: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = key
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
	await frames(2)

func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path: String = ProjectSettings.globalize_path("res://tests/logs/shots/")
	DirAccess.make_dir_recursive_absolute(path)
	check(root.get_texture().get_image().save_png(path + name + ".png") == OK, "снимок " + name)

func run() -> void:
	await frames(6)
	b = gm.buildings
	gm.player.global_position = b.terrain.map_to_local(AT + Vector2i(-2, 1))
	gm.camera.zoom_level = 3
	gm.camera.snap_to_player()
	gm.world.deposits.clear_deposits()
	for x in range(28, 46):
		for y in range(21, 36):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	check(db.get_build_cost("Storage Crate") == {"Wood": 10} and not db.is_item_open("Warehouse"), "дешёвый ящик доступен первым")
	var wh = buy("Warehouse", AT)
	check(wh.size == Vector2i(3, 3) and b.get_building(AT + Vector2i(2, 2)) == wh, "единый склад на девять клеток")
	var advanced = buy("Advanced Warehouse", Vector2i(30, 22))
	check(wh.get_free_space("Coal") == 3200 and advanced.get_free_space("Coal") == 12800, "ёмкости двух уровней")
	check(wh.max_types == 16 and advanced.max_types == 32, "лимиты разновидностей")
	check(advanced.insert_item("Coal", 13000) == 12800 and advanced.insert_item("Wood", 1) == 0, "переполнение без потерь")
	b.dismantle(advanced.cell)
	check(b.get_building(advanced.cell) == advanced and advanced.get_stock("Coal") == 12800, "заполненный склад не теряется при разборке")
	advanced.remove("Coal", 6800)
	var feed = put("Conveyor Belt", AT + NORTH, Vector2i.DOWN)
	var east = put("Conveyor Belt", AT + EAST)
	var south = put("Conveyor Belt", AT + SOUTH, Vector2i.DOWN)
	feed.insert_item("Raw Iron", 1)
	await create_timer(0.6).timeout
	check(wh.get_stock("Raw Iron") == 1 and east.items.is_empty() and south.items.is_empty(), "склад принимает груз, пустой фильтр не засоряет ленты")

	gm.world._on_cell_interaction(wh.global_position)
	await frames(6)
	var panel = gm.storage_panel
	var routes = panel.routes
	check(panel.is_open() and routes.ports.size() == 12 and routes.ports[NORTH].disabled, "F открывает схему, вход отмечен отдельно")
	check(not routes.goods.has("Data Disk 1K") and routes.goods.has("Circuit"), "без архивных товаров")
	panel.search_field.grab_focus()
	panel.search_field.text = "zzz"
	panel.search_field.text_changed.emit("zzz")
	var typed := InputEventKey.new()
	typed.keycode = KEY_E
	typed.physical_keycode = KEY_E
	typed.pressed = true
	root.push_input(typed, true)
	await frames(2)
	check(panel.is_open() and panel.search_field.has_focus() and panel.empty_label.visible and not panel.slots_grid.get_child(0).visible, "поиск скрывает груз, E не закрывает склад")
	panel.search_field.release_focus()
	panel.search_field.text = "raw iron"
	panel.search_field.text_changed.emit("raw iron")
	await frames(2)
	check(panel.slots_grid.get_child(0).visible and not panel.empty_label.visible, "поиск возвращает ячейку")
	panel.search_field.text = ""
	panel.search_field.text_changed.emit("")
	await click(routes.ports[EAST])
	await click(routes.goods["Raw Iron"])
	await click(routes.ports[SOUTH])
	await click(routes.goods["Raw Iron"])
	check(wh.filters.get(EAST) == "Raw Iron" and wh.filters.get(SOUTH) == "Raw Iron", "мышью назначили два независимых выхода")
	await create_timer(0.5).timeout
	feed.insert_item("Raw Iron", 1)
	await create_timer(0.6).timeout
	check(east.get_stock("Raw Iron") == 1 and south.get_stock("Raw Iron") == 1, "два выхода получили руду")
	east.extract_item("Raw Iron", 1)
	south.extract_item("Raw Iron", 1)
	for belt in [east, south]:
		feed.insert_item("Raw Iron", 1)
		await create_timer(0.6).timeout
		check(belt.extract_item("Raw Iron", 1) == 1, "редкий груз чередуется между свободными выходами")
	await click(routes.ports[SOUTH], MOUSE_BUTTON_RIGHT)
	check(not wh.filters.has(SOUTH), "сброс только выбранного выхода")
	await click(routes.goods["Raw Copper"])
	wh.insert_item("Raw Iron", 1200)
	wh.insert_item("Raw Copper", 520)
	wh.insert_item("Coal", 140)
	await create_timer(0.75).timeout
	check(wh.get_stock("Raw Iron") == 1199 and wh.get_stock("Raw Copper") == 519, "забитые ленты не расходуют груз")
	check(east.get_stock("Raw Iron") == 1 and south.get_stock("Raw Copper") == 1, "разные товары на независимых лентах")
	panel.close()

	var generator = put("Burner Generator", Vector2i(33, 28))
	generator.put_input("Coal", 1)
	var arm = put("Robot Arm", AT + WEST, Vector2i.LEFT)
	wh.set_filter(WEST, "Raw Copper")
	put("Conveyor Belt", Vector2i(40, 26))
	put("Robot Arm", Vector2i(41, 26))
	var iron = put("Stone Furnace", Vector2i(42, 26))
	iron.put_fuel("Coal", 4)
	put("Conveyor Belt", Vector2i(37, 30), Vector2i.DOWN)
	put("Robot Arm", Vector2i(37, 31), Vector2i.DOWN)
	var copper = put("Stone Furnace", Vector2i(37, 32))
	copper.put_fuel("Coal", 4)
	for point in [Vector2i(36, 22), Vector2i(35, 21), Vector2i(38, 21), Vector2i(39, 22), Vector2i(38, 23)]:
		gm.world.deposits.set_deposit(point, "Gold Deposit")
	put("Electric Drill", Vector2i(36, 21))
	for y in range(23, 26):
		put("Conveyor Belt", Vector2i(37, y), Vector2i.DOWN)
	await create_timer(1.3).timeout
	check(arm.held == "" and wh.get_stock("Coal") == 140, "рука соблюдает фильтр и требования потребителя")
	wh.set_filter(WEST, "")
	Engine.time_scale = 4.0
	await create_timer(7.5).timeout
	Engine.time_scale = 1.0
	check(generator.get_stock("Coal") == 2, "без фильтра рука сама выбирает уголь")
	check(wh.get_stock("Raw Gold") >= 2, "бур загружает склад по второй входящей ленте")
	check(iron.output.get("Iron Ingot", 0) > 0 and copper.output.get("Copper Ingot", 0) > 0, "две печи плавят разные металлы")
	check(not iron.input.has("Raw Copper") and not copper.input.has("Raw Iron"), "руда не смешивается")
	await shot("warehouse")
	wh.interact()
	await frames(20)
	await shot("warehouse_routes")
	panel.close()
	# Один предмет на входе за раз. Рядом с лентой рука тоже должна получить груз.
	var side_arm = put("Robot Arm", AT + Vector2i(3, 2))
	var crate = put("Storage Crate", AT + Vector2i(4, 2))
	var spare = put("Conveyor Belt", AT + Vector2i(2, -1), Vector2i.UP)
	wh.set_filter(Vector2i(3, 2), "Stone")
	wh.set_filter(Vector2i(2, -1), "Stone")
	feed.insert_item("Stone", 1)
	await create_timer(0.7).timeout
	check(spare.extract_item("Stone", 1) == 1, "первый камень ушёл на ленту")
	feed.insert_item("Stone", 1)
	await create_timer(1.3).timeout
	check(crate.get_stock("Stone") == 1 and side_arm.held == "" and spare.items.is_empty(), "второй камень забрала рука при свободной ленте")
	spare.rotate_clockwise()
	feed.insert_item("Stone", 1)
	await create_timer(0.4).timeout
	check(spare.items.is_empty(), "проходящую мимо ленту склад не загружает")
	var saved: Dictionary = wh.get_save_data().duplicate(true)
	check(gm.save_manager.save_game(false), "сохранение")
	main.queue_free()
	await frames(3)
	spawn()
	# Сравниваем снимок до возобновления перевозок.
	main.get_node("Game/World").process_mode = Node.PROCESS_MODE_DISABLED
	await frames(6)
	wh = gm.buildings.get_building(AT)
	if wh.get_save_data() != saved:
		print("Сохранено ", saved, " загружено ", wh.get_save_data())
	check(wh.get_save_data() == saved, "после загрузки восстановлены груз, фильтры и очередь выдачи")
	check(gm.buildings.get_building(Vector2i(30, 22)).get_stock("Coal") == 6000, "склады независимы")
	print("FAILURES: ", failures)
	quit(failures)
