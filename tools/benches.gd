extends SceneTree

# Тестовые стенды в сохранении игрока: открывает user://savegame.sav, находит рядом с игроком свободные
# участки суши (деревья и камни на них убираются), строит стенды обычным кодом игры и сохраняет.
# Резервная копия сохранения делается заранее (savegame_before_benches.sav)
var gm
var b
var bus
var db
var world
var player_cell: Vector2i
var used: Array[Rect2i] = []
var report: PackedStringArray = []

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.is_autosave_enabled = false
	# Проба — на копии сохранения (SAVE_PATH), потом проверенная копия заменяет настоящее
	if OS.get_environment("SAVE_PATH") != "":
		gm.save_manager.save_path = OS.get_environment("SAVE_PATH")
	gm.settings.apply_on_start = false
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func put(item: String, cell: Vector2i, direction: Vector2i = Vector2i.RIGHT):
	# place() сам спишет этот предмет из инвентаря
	bus.add_item_to_inventory.emit(item, 1)
	b.build_direction = direction
	b.place(item, cell)
	return b.get_building(cell)

# Машина с кабелем под всеми клетками
func put_on_cable(item: String, cell: Vector2i):
	var building = put(item, cell)
	for area_cell in building.get_cells():
		if b.get_cable(area_cell) == null:
			put("Data Cable", area_cell)
	return building

func line(from: Vector2i, direction: Vector2i, count: int) -> Array:
	var belts: Array = []
	for n in count:
		belts.append(put("Conveyor Belt", from + direction * n, direction))
	return belts

func is_free(cell: Vector2i) -> bool:
	return world.is_land(cell) and b.get_building(cell) == null

# Прямоугольник суши без построек, ближайший к игроку; с запасом в margin клеток вокруг
func find_area(size: Vector2i, need: Callable = Callable(), margin: int = 1) -> Vector2i:
	var best: Vector2i = Vector2i.MAX
	var best_distance: float = INF
	var map: Rect2i = world.terrain.get_used_rect()
	for y in range(map.position.y, map.end.y - size.y):
		for x in range(map.position.x, map.end.x - size.x):
			var at: Vector2i = Vector2i(x, y)
			var distance: float = Vector2(at + size / 2).distance_to(Vector2(player_cell))
			if distance >= best_distance or distance < 14.0:
				continue
			var rect: Rect2i = Rect2i(at, size).grow(margin)
			if used.any(func(r: Rect2i) -> bool: return r.grow(2).intersects(rect)):
				continue
			if need.is_valid() and not need.call(at):
				continue
			var ok: bool = true
			for cy in range(rect.position.y, rect.end.y):
				for cx in range(rect.position.x, rect.end.x):
					if not is_free(Vector2i(cx, cy)):
						ok = false
						break
				if not ok:
					break
			if ok:
				best = at
				best_distance = distance
	return best

func claim(at: Vector2i, size: Vector2i, title: String, beacon_color: int) -> void:
	used.append(Rect2i(at, size))
	clear_objects(at, size)
	# Маяк в левом верхнем углу участка: на карте (M) видно, где стенд
	var beacon = put("Beacon", at)
	beacon.icon_index = 1
	beacon.color_index = beacon_color
	beacon.show_arrow = false
	report.append("%s — клетки %s..%s" % [title, at, at + size - Vector2i.ONE])

# Снимок каждого стенда после того, как он поработал
func shots() -> void:
	var camera: Camera2D = gm.camera
	camera.set_process(false)
	camera.set_physics_process(false)
	Engine.time_scale = 4.0
	await create_timer(8.0).timeout
	Engine.time_scale = 1.0
	for n in used.size():
		var rect: Rect2i = used[n]
		camera.global_position = Vector2(rect.get_center()) * 16.0
		camera.zoom = Vector2(2, 2)
		camera.reset_physics_interpolation()
		await frames(6)
		var image: Image = root.get_texture().get_image()
		var transform: Transform2D = root.get_final_transform() * root.get_canvas_transform()
		var from: Vector2 = transform * (Vector2(rect.position - Vector2i(2, 4)) * 16.0)
		var to: Vector2 = transform * (Vector2(rect.end + Vector2i(2, 2)) * 16.0)
		var area: Rect2i = Rect2i(Rect2(from, to - from)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		image.get_region(area).save_png(OS.get_environment("SHOTS_DIR") + "/bench_%d.png" % n)

# Деревья и камни на участке и вокруг: дерево на 2 клетки выше своей клетки и чуть шире её,
# поэтому снизу и с боков расчищается с запасом
func clear_objects(at: Vector2i, size: Vector2i) -> void:
	for y in range(at.y - 1, at.y + size.y + 3):
		for x in range(at.x - 2, at.x + size.x + 2):
			world.gather_layer.set_cell(Vector2i(x, y), -1)

# Залежь 2x2 под бур (глыбы той же руды бур не пустили бы)
func ore(cell: Vector2i, object: String) -> void:
	var deposit: String = db.get_boulder_deposit(object)
	for offset in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		world.deposits.set_deposit(cell + offset, deposit, db.deposits[deposit]["Amount"])

func run() -> void:
	await frames(10)
	b = gm.buildings
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	world = gm.world
	player_cell = world.terrain.local_to_map(gm.player.global_position)
	print("player ", player_cell, " buildings before ", b.get_placed_buildings().size())
	for item in db.items:
		gm.discover(item)

	# --- Склад: 7 ящиков с постройками, сырьём и деталями ---
	var stock: Array = [
		{"Conveyor Belt": 300, "Robot Arm": 50, "Storage Crate": 30, "Pipe": 100, "Data Cable": 150, "Beacon": 10},
		{"Stone Furnace": 10, "Electric Furnace": 10, "Crusher": 10, "Electric Drill": 10, "Assembler": 10, "Burner Generator": 10, "Solar Panel": 20, "Battery": 10},
		{"Water Pump": 5, "Boiler": 5, "Steam Turbine": 5, "Network Core": 3, "Storage Drive": 5, "Disk Workbench": 2, "Pattern Provider": 3, "Crafting CPU": 3},
		{"Network Terminal": 3, "Wireless Access Point": 2, "Network Link": 1, "Data Disk 4K": 10, "Data Disk 1K": 10, "Data Tape 16K": 5, "Blank Pattern": 20, "Sapling": 20},
		{"Coal": 300, "Raw Copper": 150, "Raw Iron": 150, "Raw Tin": 100, "Stone": 100},
		{"Copper Ingot": 100, "Iron Ingot": 100, "Tin Ingot": 50, "Bronze Ingot": 50, "Steel Ingot": 50, "Copper Wire": 100, "Iron Gear": 100, "Circuit": 50},
		{"Motor": 10, "Heating Coil": 10, "Bellows": 10, "Processor": 20, "Glass": 50, "Sand": 50, "Gold Ingot": 30, "Raw Gold": 30},
	]
	var at: Vector2i = find_area(Vector2i(24, 2))
	claim(at, Vector2i(24, 2), "Склад: 7 ящиков (постройки, сырьё, слитки, детали, диски)", 2)
	for n in stock.size():
		var crate = put("Storage Crate", at + Vector2i(3 + n * 3, 0))
		for item in stock[n]:
			crate.add(item, stock[n][item])

	# --- Энергия: солнце, батареи, генераторы на угле ---
	at = find_area(Vector2i(19, 4))
	claim(at, Vector2i(19, 4), "Энергия: 10 солнечных панелей, 2 батареи, 3 генератора на угле", 3)
	for n in 7:
		put("Solar Panel", at + Vector2i(3 + n * 2, 0))
	for n in 3:
		put("Solar Panel", at + Vector2i(3 + n * 2, 2))
	for n in 2:
		put("Battery", at + Vector2i(9 + n * 2, 2))
	for n in 3:
		var generator = put("Burner Generator", at + Vector2i(13 + n * 2, 2))
		generator.enqueue("Burn Coal", 300)

	# --- Производство: медь -> каменная печь (уголь рукой) -> ящик; железо -> электропечь -> ящик ---
	at = find_area(Vector2i(26, 5))
	claim(at, Vector2i(26, 5), "Производство: бур -> лента -> каменная печь (уголь рукой) / электропечь -> ящик", 4)
	var o: Vector2i = at + Vector2i(3, 0)
	ore(o, "Copper Ore")
	put("Electric Drill", o)
	line(o + Vector2i(2, 0), Vector2i.RIGHT, 4)
	put("Stone Furnace", o + Vector2i(6, 0))
	var coal_crate = put("Storage Crate", o + Vector2i(6, 3))
	coal_crate.add("Coal", 300)
	put("Robot Arm", o + Vector2i(6, 2), Vector2i.UP)
	line(o + Vector2i(8, 0), Vector2i.RIGHT, 3)
	put("Storage Crate", o + Vector2i(11, 0))
	ore(o + Vector2i(14, 0), "Iron Ore")
	put("Electric Drill", o + Vector2i(14, 0))
	line(o + Vector2i(16, 0), Vector2i.RIGHT, 2)
	put("Electric Furnace", o + Vector2i(18, 0))
	put("Conveyor Belt", o + Vector2i(20, 0))
	put("Storage Crate", o + Vector2i(21, 0))

	# --- Ленты: кольцо с подачей рукой, кольцо 2x2 с подачей сзади в угол, подача сбоку в линию ---
	at = find_area(Vector2i(15, 10))
	claim(at, Vector2i(15, 10), "Ленты: кольца, подача рукой, сзади в угол и сбоку в линию", 5)
	o = at + Vector2i(3, 0)
	var ring: Array = [[Vector2i(0, 0), Vector2i.RIGHT], [Vector2i(1, 0), Vector2i.RIGHT], [Vector2i(2, 0), Vector2i.DOWN], [Vector2i(2, 1), Vector2i.DOWN],
		[Vector2i(2, 2), Vector2i.LEFT], [Vector2i(1, 2), Vector2i.LEFT], [Vector2i(0, 2), Vector2i.UP], [Vector2i(0, 1), Vector2i.UP]]
	for entry in ring:
		var belt = put("Conveyor Belt", o + entry[0], entry[1])
		if entry[0] != Vector2i(2, 1) and entry[0] != Vector2i(1, 2):
			belt.insert_item("Stone", 1)
	var ring_crate = put("Storage Crate", o + Vector2i(4, 0))
	ring_crate.add("Coal", 300)
	put("Robot Arm", o + Vector2i(3, 1), Vector2i.LEFT)
	for entry in [[Vector2i(7, 1), Vector2i.RIGHT], [Vector2i(8, 1), Vector2i.DOWN], [Vector2i(8, 2), Vector2i.LEFT], [Vector2i(7, 2), Vector2i.UP]]:
		put("Conveyor Belt", o + entry[0], entry[1])
	# Лента сзади в угол ставится позже кольца: угол остаётся поворотом
	await frames(3)
	put("Conveyor Belt", o + Vector2i(8, 0), Vector2i.DOWN)
	var back_crate = put("Storage Crate", o + Vector2i(10, 0))
	back_crate.add("Raw Copper", 300)
	put("Robot Arm", o + Vector2i(9, 0), Vector2i.LEFT)
	var main_crate = put("Storage Crate", o + Vector2i(0, 5))
	main_crate.add("Raw Copper", 300)
	put("Robot Arm", o + Vector2i(2, 5))
	line(o + Vector2i(3, 5), Vector2i.RIGHT, 7)
	put("Storage Crate", o + Vector2i(10, 5))
	var side_crate = put("Storage Crate", o + Vector2i(5, 8))
	side_crate.add("Raw Iron", 300)
	put("Robot Arm", o + Vector2i(5, 7), Vector2i.UP)
	put("Conveyor Belt", o + Vector2i(5, 6), Vector2i.UP)

	# --- Сеть данных: ядро, накопитель, шаблоны, процессоры крафта, ассемблеры, печь, дробилка ---
	at = find_area(Vector2i(21, 5))
	claim(at, Vector2i(21, 5), "Сеть данных: склад сети, терминал (T рядом), автокрафт плат, проводов и шестерён", 6)
	o = at + Vector2i(3, 0)
	for x in 18:
		put("Data Cable", o + Vector2i(x, 2))
	put_on_cable("Network Core", o)
	var drive = put_on_cable("Storage Drive", o + Vector2i(2, 0))
	drive.add("Data Disk 4K", 4)
	var provider = put_on_cable("Pattern Provider", o + Vector2i(4, 0))
	provider.patterns.assign(["Copper Wire", "Iron Gear", "Circuit"])
	put_on_cable("Crafting CPU", o + Vector2i(6, 0))
	put_on_cable("Crafting CPU", o + Vector2i(8, 0))
	put_on_cable("Network Terminal", o + Vector2i(10, 0))
	put_on_cable("Disk Workbench", o + Vector2i(12, 0))
	put_on_cable("Wireless Access Point", o + Vector2i(14, 0))
	var net_crate = put_on_cable("Storage Crate", o + Vector2i(16, 0))
	put_on_cable("Assembler", o + Vector2i(0, 3))
	put_on_cable("Assembler", o + Vector2i(2, 3))
	put_on_cable("Electric Furnace", o + Vector2i(4, 3))
	put_on_cable("Crusher", o + Vector2i(6, 3))
	var net_generator = put_on_cable("Burner Generator", o + Vector2i(8, 3))
	net_generator.auto_recipe = "Burn Coal"
	var net_stock: Dictionary = {"Coal": 400, "Raw Copper": 200, "Raw Iron": 200, "Raw Tin": 100, "Gold Ingot": 40, "Glass": 40, "Blank Pattern": 10}
	for item in net_stock:
		drive.insert_item(item, net_stock[item])
	net_crate.add("Raw Gold", 20)

	# --- Пар: насос на берегу -> котёл -> паровой двигатель ---
	var steam_size: Vector2i = Vector2i(19, 4)
	var water_left: Callable = func(cell: Vector2i) -> bool: return not world.is_land(cell + Vector2i(-1, 3)) and not world.is_land(cell + Vector2i(-1, 2))
	# Вода слева от насоса — поэтому без запаса вокруг участка
	at = find_area(steam_size, water_left, 0)
	if at == Vector2i.MAX:
		report.append("Пар: берега с водой слева рядом не нашлось — стенд не построен")
	else:
		used.append(Rect2i(at, steam_size))
		clear_objects(at, steam_size)
		for x in range(0, 8):
			put("Pipe", at + Vector2i(x, 3))
		put("Water Pump", at + Vector2i(0, 3))
		var boiler = put("Boiler", at + Vector2i(3, 2))
		boiler.enqueue("Boiler Coal", 100)
		put("Steam Turbine", at + Vector2i(7, 0))
		var load_furnace = put("Electric Furnace", at + Vector2i(14, 0))
		var smelt: String = db.craftings.keys().filter(func(r): return db.craftings[r]["Station"] == "Electric Furnace")[0]
		load_furnace.enqueue(smelt, 100)
		var beacon = put("Beacon", at + Vector2i(17, 0))
		beacon.icon_index = 1
		beacon.color_index = 7
		beacon.show_arrow = false
		report.append("Пар: насос на берегу -> котёл (уголь) -> паровой двигатель — клетки %s..%s" % [at, at + steam_size - Vector2i.ONE])

	await frames(10)
	print("buildings after ", b.get_placed_buildings().size())
	gm.save_manager.save_game()
	if OS.get_environment("SHOTS_DIR") != "":
		await shots()
	print("\n".join(report))
	print("saved")
	quit()
