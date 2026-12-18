extends SceneTree

const TUNNEL := "Underground Belt"
const BELT := "Conveyor Belt"
const START := Vector2i(32, 27)
const END := Vector2i(38, 27)
const RIGHT := Vector2i.RIGHT
var main: Node
var gm
var b
var bus
var failures := 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_underground_%d.sav" % OS.get_process_id()
	spawn()
	run.call_deferred()
	create_timer(45.0, true, false, true).timeout.connect(func() -> void: quit(1))

func spawn() -> void:
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)

func check(ok: bool, label: String) -> void:
	print("  OK   " if ok else "  FAIL ", label)
	if not ok:
		failures += 1

func put(item: String, tile: Vector2i, forward := RIGHT):
	bus.add_item_to_inventory.emit(item, 1)
	b.build_direction = forward
	b.place(item, tile)
	return b.get_building(tile)

func step(count := 1) -> void:
	var script: Script = load("res://Entities/Buildings/conveyor.gd")
	for i in count:
		script._resolve_step(script.resolved_step + 1)

func run() -> void:
	for i in 6:
		await process_frame
	b = gm.buildings
	gm.player.global_position = b.terrain.map_to_local(Vector2i(35, 29))
	for x in range(25, 46):
		for y in range(21, 34):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	var inv = gm.player.inventory
	var db = root.get_node("Database")
	check(not db.is_item_open(TUNNEL), "до шестерни закрыто")
	bus.add_item_to_inventory.emit("Iron Ingot", 4)
	bus.add_item_to_inventory.emit("Iron Gear", 1)
	check(db.is_item_open(TUNNEL) and db.items[TUNNEL].Category == "Logistics", "открытие в логистике")
	b.set_build_item(TUNNEL)
	b.build_direction = Vector2i.UP
	b._rotate()
	b.place(TUNNEL, START)
	check(b.build_direction == RIGHT and b.get_building(START) == null, "R и бесплатная отметка входа")
	check(not b.can_place(TUNNEL, START + RIGHT) and not b.can_place(TUNNEL, END + RIGHT)
		and not b.can_place(TUNNEL, END + Vector2i.DOWN) and not b.can_place(TUNNEL, START - RIGHT * 2), "только прямо через 1–5 клеток")
	b.set_build_item("")
	check(b.tunnel_start == Vector2i.MAX and inv.get_amount("Iron Gear") == 1, "отмена без списания")
	var feeder = put(BELT, START - RIGHT)
	var side = put(BELT, START + Vector2i.UP, Vector2i.DOWN)
	var cross_belts: Array = []
	for y in range(24, 31):
		cross_belts.append(put(BELT, Vector2i(34, y), Vector2i.DOWN))
	var furnace = put("Electric Furnace", Vector2i(35, 26))
	b.set_build_item(TUNNEL)
	b.place(TUNNEL, START)
	check(not b.can_place(TUNNEL, Vector2i(34, 27)) and b.can_place(TUNNEL, END), "выход свободен, внутри лента и печь")
	b.place(TUNNEL, END)
	var tunnel = b.get_building(START)
	check(tunnel != null and tunnel == b.get_building(END) and inv.get_amount("Iron Gear") == 0, "одна пара за одну цену")
	check(side._get_next_belt() == null and tunnel.insert_item("Coal", 1) == 0, "нет бокового входа или портов")
	var crate = put("Storage Crate", END + RIGHT)
	for i in 9:
		feeder.insert_item("Coal" if i % 2 == 0 else "Stone", 1)
		cross_belts[0].insert_item("Wood", 1)
		step()
		if i == 0:
			check(tunnel.segments[0].items.size() == 1 and tunnel.segments[1].items.is_empty(), "один шаг до входа")
	step(12)
	check(tunnel.get_contents() == {"Coal": 4, "Stone": 3} and feeder.items.size() == 1 and crate.get_stock("Coal") == 0, "затор без прямой выдачи в ящик")
	check(cross_belts.all(func(belt): return belt.get_contents() == {"Wood": 1}) and furnace.input.is_empty(), "пересечение без перехвата")
	b.dismantle(END + RIGHT)
	var output = put(BELT, END + RIGHT)
	step()
	check(output.get_contents() == {"Coal": 1} and feeder.items.is_empty(), "очередь сдвинулась целиком")
	b.dismantle(END + RIGHT)
	step(8)
	check(inv.get_amount("Coal") == 1 and tunnel.get_contents() == {"Coal": 3, "Stone": 4}, "перестройка вернула только снятый груз")
	var saved: Dictionary = tunnel.get_save_data()
	check(gm.save_manager.save_game(false), "сохранение")
	main.queue_free()
	for i in 3:
		await process_frame
	spawn()
	for i in 6:
		await process_frame
	b = gm.buildings
	inv = gm.player.inventory
	tunnel = b.get_building(END)
	check(tunnel == b.get_building(START) and tunnel.get_save_data() == saved, "после загрузки все места очереди сохранились")
	output = put(BELT, END + RIGHT)
	step()
	check(output.get_contents() == {"Stone": 1}, "порядок грузов после загрузки")
	var fill: int = inv.get_free_space("Wood")
	bus.add_item_to_inventory.emit("Wood", fill)
	b.dismantle(START)
	check(b.get_building(END) == tunnel and tunnel.get_contents() == {"Coal": 3, "Stone": 3}, "полный карман — груз и оба конца остались")
	bus.remove_item_from_inventory.emit("Wood", fill)
	b.dismantle(END)
	check(b.get_building(START) == null and b.get_building(END) == null and inv.get_amount("Coal") == 4
		and inv.get_amount("Stone") == 3 and inv.get_amount("Iron Gear") == 1, "разборка за выход вернула пару и оставшийся груз")
	b.place(TUNNEL, START)
	b.place(TUNNEL, END)
	b.dismantle(START)
	check(b.get_building(END) == null and inv.get_amount("Iron Gear") == 1, "повторная постановка и разборка за вход")
	if DisplayServer.get_name() != "headless":
		await shot()
	else:
		check_crossing()
	print("FAILURES: ", failures)
	quit(1 if failures else 0)

func check_crossing() -> void:
	b.place(TUNNEL, START)
	b.place(TUNNEL, END)
	var down = put(BELT, Vector2i(33, 25), Vector2i.DOWN)
	var target = put(BELT, Vector2i(33, 29), Vector2i.DOWN)
	bus.add_item_to_inventory.emit(TUNNEL, 1)
	b.place(TUNNEL, Vector2i(33, 26))
	b.place(TUNNEL, Vector2i(33, 28))
	var across = b.get_building(START - RIGHT)
	for i in 12:
		across.insert_item("Stone", 1)
		down.insert_item("Coal", 1)
		step()
	var vertical = b.get_building(Vector2i(33, 28))
	check(b.get_building(START).get_contents() == {"Stone": 7} and vertical.get_contents() == {"Coal": 3}
		and target.get_contents() == {"Coal": 1}, "два пересекающихся тоннеля не забирают чужие предметы")
	b.dismantle(START)
	step()
	check(vertical.get_contents() == {"Coal": 3}, "соседний маршрут цел после разборки")

func shot() -> void:
	b.dismantle(START + Vector2i.UP)
	b.dismantle(END + RIGHT)
	b.place(TUNNEL, START)
	b.place(TUNNEL, END)
	put(BELT, END + RIGHT)
	var warehouse = put("Warehouse", Vector2i(27, 26))
	warehouse.add("Iron Ingot", 16)
	warehouse.set_filter(Vector2i(3, 1), "Iron Ingot")
	put(BELT, Vector2i(30, 27))
	put("Robot Arm", Vector2i(40, 27))
	put("Assembler", Vector2i(41, 26))
	gm.camera.zoom_level = 4
	gm.camera.zoom = Vector2.ONE * 4
	gm.camera.global_position = gm.player.global_position
	await create_timer(2.4).timeout
	var path := ProjectSettings.globalize_path("res://tests/logs/shots/")
	DirAccess.make_dir_recursive_absolute(path)
	b.set_process(false)
	b.hovered = null
	b.marks_layer.queue_redraw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path + "underground.png") == OK, "снимок пересечения")
	b.hovered = b.get_building(END)
	b.marks_layer.queue_redraw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path + "underground_link.png") == OK, "наведение на выход")
