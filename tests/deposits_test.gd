extends SceneTree

# Залежи руды (World/Deposits), как в Factorio: бур ставится на залежь, глыбы сверху мешают, руда
# на клетке конечна, руками залежь не добывается. Плитки по соседям, генератор, сохранение,
# старые миры (залежь под глыбами и под старым буром)
var main: Node
var gm
var bus
var b
var db
var deposits
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_deposits.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_game(seconds: float) -> void:
	Engine.time_scale = 4.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

# Заказ на крафты вместе с сырьём во входе: промежуточного буфера нет, сырьё тратится в конце крафта
func load_machine(machine, recipe: String, crafts: int) -> void:
	var ingredients: Dictionary = root.get_node("Database").craftings[recipe]["Ingredients"]
	for item in ingredients:
		machine.put_input(item, ingredients[item] * crafts)
	machine.enqueue(recipe, crafts)

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	deposits = gm.world.deposits
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
			deposits.take(Vector2i(x, y), 1000000)

	print("== Данные")
	for deposit in db.deposits:
		var data: Dictionary = db.deposits[deposit]
		check(db.items.has(data["Drop"]) and db.objects.has(data["Boulder"]), "%s: добыча %s, глыба %s" % [deposit, data["Drop"], data["Boulder"]])
	check(db.get_boulder_deposit("Copper Ore") == "Copper Deposit" and db.get_boulder_deposit("Tree") == "", "глыба меди — медная залежь, у дерева залежи нет")

	print("== Плитки по соседям")
	for y in 3:
		for x in 3:
			deposits.set_deposit(Vector2i(40 + x, 20 + y), "Iron Deposit", 1000)
	var atlas: Vector2i = db.deposits["Iron Deposit"]["Atlas"]
	check(deposits.get_cell_atlas_coords(Vector2i(41, 21)) == atlas + Vector2i(1, 1), "в середине пятна 3x3 — середина набора")
	check(deposits.get_cell_atlas_coords(Vector2i(40, 20)) == atlas and deposits.get_cell_atlas_coords(Vector2i(42, 22)) == atlas + Vector2i(2, 2), "в углах — углы набора")
	deposits.take(Vector2i(41, 20), 1000)
	check(deposits.get_deposit(Vector2i(41, 20)) == "" and deposits.get_cell_source_id(Vector2i(41, 20)) == -1, "кончилась — клетка пустая")
	check(deposits.get_cell_atlas_coords(Vector2i(41, 21)) == atlas + Vector2i(1, 0), "соседняя стала верхним краем")
	deposits.set_deposit(Vector2i(44, 20), "Unknown Deposit", 1000)
	check(deposits.get_deposit(Vector2i(44, 20)) == "", "неизвестная залежь (убранный мод) пропускается")

	print("== Бур ставится только на залежь без глыб")
	var ore_cell := Vector2i(30, 24)
	deposits.set_deposit(ore_cell, "Copper Deposit", 2)
	deposits.set_deposit(ore_cell + Vector2i(1, 1), "Copper Deposit", 2)
	gm.world.gather_layer.set_cell(ore_cell, 0, db.objects["Copper Ore"]["Atlas_Coords"][0])
	await frames(1)
	bus.add_item_to_inventory.emit("Electric Drill", 1)
	check(not b.can_place("Electric Drill", Vector2i(34, 24)), "бур не ставится на траву")
	check(not b.can_place("Electric Drill", ore_cell), "бур не ставится на глыбу поверх залежи")
	check(gm.world.get_object_at(ore_cell + Vector2i(1, 1)) == "", "залежь без глыбы — не объект: руками её не добыть")
	gm.world.gather_layer.erase_cell(ore_cell)
	check(b.can_place("Electric Drill", ore_cell), "глыбу сломали — бур ставится")

	print("== Руда на клетке конечна")
	load_machine(put("Burner Generator", Vector2i(42, 30)), "Burn Coal", 20)
	var drill = put("Electric Drill", ore_cell)
	check(drill.get_ore() == "Raw Copper" and drill.get_ore_left() == 4, "бур на меди, под ним 2 + 2")
	var body = drill.get_node("CollisionShape2D")
	var body_rect: Rect2 = Rect2(drill.global_position + body.position - body.shape.size / 2.0, body.shape.size)
	check(body_rect == Rect2(Vector2(ore_cell) * 16.0, Vector2(32, 32)), "коллизия бура — ровно его клетки 2x2: %s" % body_rect)
	deposits.set_deposit(ore_cell + Vector2i(0, -1), "Copper Deposit", 1000)
	check(drill.get_ore_left() == 4, "ряд под крышей спрайта бур не копает")
	deposits.take(ore_cell + Vector2i(0, -1), 1000)
	await wait_game(16.0)
	print("  бур: ", drill.get_status_text().replace("\n", " | "))
	check(drill.output.get("Raw Copper", 0) == 4, "бур добыл ровно 4: %s" % drill.output)
	check(drill.get_ore() == "" and drill.get_status_text().begins_with("No ore left"), "залежь кончилась — бур стоит: No ore left")
	check(deposits.get_deposit(ore_cell) == "" and deposits.get_deposit(ore_cell + Vector2i(1, 1)) == "", "обе клетки опустели")
	b.dismantle(ore_cell)

	print("== Сохранение")
	deposits.set_deposit(Vector2i(26, 34), "Gold Deposit", 777)
	var saved: Dictionary = gm.world.get_save_data()
	deposits.clear_deposits()
	gm.world.load_save_data(saved)
	check(deposits.get_deposit(Vector2i(26, 34)) == "Gold Deposit" and deposits.get_amount(Vector2i(26, 34)) == 777, "залежь и остаток сохранились")
	check(gm.world.has_deposits, "в сохранении есть залежи")

	print("== Старый мир: залежь под глыбами и под старым буром")
	var old: Dictionary = saved.duplicate()
	old.erase("Deposits")
	gm.world.load_save_data(old)
	check(not gm.world.has_deposits and deposits.cells.is_empty(), "в старом сохранении залежей нет")
	gm.world.gather_layer.set_cell(Vector2i(28, 36), 0, db.objects["Tin Ore"]["Atlas_Coords"][0])
	gm.world._add_deposits_under_boulders()
	check(deposits.get_deposit(Vector2i(28, 36)) == "Tin Deposit" and deposits.get_amount(Vector2i(28, 36)) == db.deposits["Tin Deposit"]["Amount"], "под оловянной глыбой появилась залежь")
	var old_drill = b.create_building("Electric Drill", Vector2i(36, 34))
	var drill_data: Dictionary = old_drill.get_save_data()
	drill_data["Deposit"] = "Iron Ore"
	drill_data["Deposit_Tiles"] = {Vector2i(0, 0): Vector2i(0, 2), Vector2i(1, 1): Vector2i(1, 2)}
	old_drill.load_save_data(drill_data)
	old_drill.free()
	check(deposits.get_deposit(Vector2i(36, 34)) == "Iron Deposit" and deposits.get_deposit(Vector2i(37, 35)) == "Iron Deposit" and deposits.get_deposit(Vector2i(37, 34)) == "", "под старым буром железная залежь там, где он забрал глыбы")

	print("== Генератор")
	var generator = load("res://World/map_generator.gd").new()
	var layers: Dictionary = {}
	for key in gm.world.get_layers():
		var layer := TileMapLayer.new()
		layer.tile_set = gm.world.get_layers()[key].tile_set
		layers[key] = layer
	generator.generate(12345, layers)
	var found: Dictionary = {}
	var wrong_boulders: int = 0
	var boulders: int = 0
	for cell in generator.deposits:
		var deposit: String = generator.deposits[cell]
		found[deposit] = found.get(deposit, 0) + 1
		var coords: Vector2i = layers["Objects"].get_cell_atlas_coords(cell)
		if coords != Vector2i(-1, -1):
			boulders += 1
			if not db.objects[db.deposits[deposit]["Boulder"]]["Atlas_Coords"].has(coords):
				wrong_boulders += 1
	print("  залежи: ", found, " глыб на них: ", boulders)
	check(found.size() == db.deposits.size(), "все виды залежей на острове: %d" % found.size())
	check(boulders > 0 and wrong_boulders == 0, "на залежах только глыбы той же руды: %d" % boulders)
	for layer in layers.values():
		layer.free()

	print("FAILURES: ", failures)
	quit(failures)
