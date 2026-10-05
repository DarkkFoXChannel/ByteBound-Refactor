extends SceneTree

# Кольца лент на клетке 16: место на ленте одно, поэтому в кольце столько предметов, сколько лент.
# Полное кольцо крутится, подача сбоку и сзади в угол заполняет только пробелы, Т-стык в кольце
var gm
var b
var bus
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_belt_loop.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func put(cell: Vector2i, direction: Vector2i):
	bus.add_item_to_inventory.emit("Conveyor Belt", 1)
	b.build_direction = direction
	b.place("Conveyor Belt", cell)
	return b.get_building(cell)

func count(belts: Array, item: String = "") -> int:
	var total: int = 0
	for belt in belts:
		for entry in belt.items:
			if item == "" or entry["Item"] == item:
				total += 1
	return total

func ids(belt) -> Array:
	return belt.items.map(func(entry): return entry["Id"])

func run() -> void:
	for i in 5:
		await process_frame
	b = gm.buildings
	bus = root.get_node("EventBus")
	gm.player.global_position = Vector2(35, 31) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	print("== Кольцо из 8 лент с подачей сбоку")
	var ring_cells: Array = [[Vector2i(30, 26), Vector2i.RIGHT], [Vector2i(31, 26), Vector2i.RIGHT], [Vector2i(32, 26), Vector2i.DOWN], [Vector2i(32, 27), Vector2i.DOWN],
		[Vector2i(32, 28), Vector2i.LEFT], [Vector2i(31, 28), Vector2i.LEFT], [Vector2i(30, 28), Vector2i.UP], [Vector2i(30, 27), Vector2i.UP]]
	var ring: Array = []
	for entry in ring_cells:
		ring.append(put(entry[0], entry[1]))
	var feeder_start = put(Vector2i(31, 24), Vector2i.DOWN)
	var feeder_end = put(Vector2i(31, 25), Vector2i.DOWN)
	for i in 5:
		await process_frame
	check(ring[1].bend == 0 and ring[0].bend != 0, "лента кольца с подачей сзади и сбоку — прямая, угол — поворот")
	Engine.time_scale = 4.0
	for n in 60:
		feeder_start.insert_item("Coal", 1)
		await create_timer(0.25).timeout
	Engine.time_scale = 1.0
	check(count(ring) == 8, "кольцо заполнилось целиком: %d из 8" % count(ring))
	check(count([feeder_start, feeder_end]) == 2, "подача ждёт: %d" % count([feeder_start, feeder_end]))
	var before: Array = ids(ring[0])
	for i in 40:
		await physics_frame
	check(before != ids(ring[0]), "полное кольцо продолжает крутиться: %s -> %s" % [before, ids(ring[0])])

	print("== Кольцо 2x2, замкнутое уже полной линией")
	var small: Array = [put(Vector2i(35, 26), Vector2i.RIGHT), put(Vector2i(36, 26), Vector2i.DOWN), put(Vector2i(36, 27), Vector2i.LEFT)]
	Engine.time_scale = 4.0
	for n in 20:
		small[0].insert_item("Stone", 1)
		await create_timer(0.25).timeout
	check(count(small) == 3, "линия из трёх лент забита: %d" % count(small))
	small.append(put(Vector2i(35, 27), Vector2i.UP))
	for n in 20:
		for belt in small:
			belt.insert_item("Stone", 1)
		await create_timer(0.25).timeout
	Engine.time_scale = 1.0
	check(count(small) == 4, "в замкнутом кольце 2x2 четыре предмета: %d" % count(small))

	print("== Прямая лента сзади в угол кольца")
	var behind = put(Vector2i(36, 25), Vector2i.DOWN)
	for i in 5:
		await process_frame
	check(small[1].bend != 0, "угол кольца остался поворотом")
	check(small[1].get_save_data().get("Bend", 0) == small[1].bend, "форма ленты попадает в сохранение")
	Engine.time_scale = 4.0
	for n in 10:
		behind.insert_item("Coal", 1)
		await create_timer(0.25).timeout
	check(count(small) == 4 and behind.items.size() == 1, "полное кольцо не пускает ленту сзади: в кольце %d, ждёт %d" % [count(small), behind.items.size()])
	# Пробелы в кольце лента сзади заполняет, но больше четырёх не кладёт
	small[2].items.clear()
	small[0].items.clear()
	for n in 10:
		behind.insert_item("Coal", 1)
		await create_timer(0.25).timeout
	Engine.time_scale = 1.0
	check(count(small) == 4 and count(small, "Coal") == 2, "лента сзади вливается в пробелы: в кольце %d, угля %d" % [count(small), count(small, "Coal")])
	var small_before: Array = ids(small[0])
	for i in 40:
		await physics_frame
	check(small_before != ids(small[0]), "кольцо с лентой сзади крутится")

	print("== Кольцо 2x2 и лента сзади поставлены в один кадр: Т-стык в кольце")
	var tee: Array = [put(Vector2i(39, 26), Vector2i.RIGHT), put(Vector2i(40, 26), Vector2i.DOWN), put(Vector2i(40, 27), Vector2i.LEFT), put(Vector2i(39, 27), Vector2i.UP)]
	var tee_feeder = put(Vector2i(40, 25), Vector2i.DOWN)
	for i in 3:
		await process_frame
	check(tee[1].bend == 0, "лента с подачей сзади и сбоку — прямая")
	Engine.time_scale = 4.0
	for n in 20:
		for belt in tee:
			belt.insert_item("Stone", 1)
		tee_feeder.insert_item("Coal", 1)
		await create_timer(0.25).timeout
	Engine.time_scale = 1.0
	check(count(tee) == 4, "в кольце с Т-стыком по предмету на ленте: %d" % count(tee))
	var tee_before: Array = ids(tee[2])
	for i in 40:
		await physics_frame
	check(tee_before != ids(tee[2]) and tee_feeder.items.size() == 1, "полное кольцо крутится, лента сзади ждёт")
	print("FAILURES: ", failures)
	quit(failures)
