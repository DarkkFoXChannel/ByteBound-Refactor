extends SceneTree

# Бесконечные залежи: кирка, бур, старые карты и разреженная генерация.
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
	gm.world.respawn_interval = 9999.0
	deposits.clear_deposits()
	for deposit: String in db.deposits:
		test_single_deposit(deposit)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))

	var ore_cell := Vector2i(30, 24)
	var pos: Vector2 = gm.world.terrain.map_to_local(ore_cell)
	gm.player.global_position = pos + Vector2(48, 0)
	deposits.set_deposit(ore_cell, "Copper Deposit")
	gm.world.hit_object(pos)
	check(gm.world.drops.get_child_count() == 0, "издалека руда не добывается")
	gm.player.global_position = pos + Vector2(32, 0)
	# В headless позиция мыши фиксирована. Подставляем под неё клетку без движения курсора.
	gm.camera.enabled = false
	root.canvas_transform = Transform2D(0.0, root.get_mouse_position() - pos)
	await frames(2)
	var tip: Dictionary = main.get_node("UI/Tooltip")._get_hover_content()
	check(tip.get("Title") == gm.settings.menu_text("Медная жила", "Copper Deposit") and tip.get("Health") == 5 and not tip.has("Keys") and not tip.has("Body"), "на залежи только название, значок и пять делений")
	check(gm.world.active_hover_outline != null and gm.world.active_hover_outline.outline_texture != null, "у залежи есть контур")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = root.get_mouse_position()
	click.pressed = true
	root.push_input(click, true)
	check(gm.player.body.animation.begins_with("pickaxe"), "ЛКМ на залежи запускает анимацию кирки")
	click.pressed = false
	root.push_input(click, true)
	await create_timer(1.5).timeout
	var tag = main.get_node("UI/Tooltip").resource_tag
	check(tag.is_visible_in_tree() and tag.health == 4 and tag.maximum == 5, "первый удар виден на шкале")
	gm.camera.enabled = true
	check(gm.player.inventory.get_amount("Raw Copper") == 0, "одним ударом медь не добыть")
	for i in 3:
		gm.world.hit_object(pos)
	check(gm.world.drops.get_child_count() == 0 and gm.world.get_object_health(ore_cell) == 1, "после четырёх ударов остался один")
	var paused_data: Dictionary = gm.world.get_save_data()
	gm.world.load_save_data(paused_data)
	check(gm.world.get_object_health(ore_cell) == 1, "частичная выработка сохраняется")
	gm.world.hit_object(pos)
	check(gm.world.drops.get_child_count() == 2 and gm.world.get_object_health(ore_cell) == 5, "пятый удар даёт две руды и новую шкалу")
	await create_timer(1.0).timeout
	check(gm.player.inventory.get_amount("Raw Copper") == 2, "добыча притянулась в карман")
	for i in 5:
		gm.world.hit_object(pos)
	for drop in gm.world.drops.get_children():
		check(drop.item == "Raw Copper" and drop.amount == 1, "из медной залежи выпала медь")
		drop._pick_up()
	await frames(2)
	check(gm.player.inventory.get_amount("Raw Copper") == 4, "повторная добыча в кармане")
	check(deposits.get_drop(ore_cell) == "Raw Copper" and deposits.get_cell_source_id(ore_cell) == 0, "кирка не уничтожила залежь")
	var free_space: int = gm.player.inventory.get_free_space("Raw Copper")
	bus.add_item_to_inventory.emit("Raw Copper", free_space)
	for i in 6:
		gm.world.hit_object(pos)
	check(gm.world.drops.get_child_count() == 0 and gm.world.get_object_health(ore_cell) == 5, "при полном кармане руда не копится на земле")
	bus.remove_item_from_inventory.emit("Raw Copper", free_space)

	print("== Бур и его основание")
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	bus.add_item_to_inventory.emit("Electric Drill", 1)
	check(not b.can_place("Electric Drill", Vector2i(34, 24)), "бур не ставится на траву")
	check(b.can_place("Electric Drill", ore_cell), "достаточно одной точки под основанием")
	deposits.set_deposit(ore_cell + Vector2i(1, 1), "Copper Deposit")
	deposits.set_deposit(ore_cell + Vector2i.UP, "Gold Deposit")
	load_machine(put("Burner Generator", Vector2i(42, 30)), "Burn Coal", 20)
	var drill = put("Electric Drill", ore_cell)
	check(drill.get_ore() == "Raw Copper", "бур берёт медь под основанием, игнорирует золото под крышей")
	var body = drill.get_node("CollisionShape2D")
	var body_rect: Rect2 = Rect2(drill.global_position + body.position - body.shape.size / 2.0, body.shape.size)
	check(body_rect == Rect2(Vector2(ore_cell) * 16.0, Vector2(32, 32)), "коллизия бура занимает 2×2 клетки")
	gm.player.global_position = pos + Vector2(32, 0)
	bus.add_item_to_inventory.emit("Iron Ingot", 2)
	for x in 2:
		check(b.can_place("Conveyor Belt", ore_cell + Vector2i(x, -1)), "лента за нависающей частью бура")
		check(not b.can_place("Conveyor Belt", ore_cell + Vector2i(x, 0)), "под основанием места нет")
	bus.remove_item_from_inventory.emit("Iron Ingot", 2)
	gm.player.global_position = pos + Vector2(32, 0)
	gm.world.hit_object(pos)
	check(gm.world.drops.get_child_count() == 0, "кирка не бьёт сквозь бур")
	await wait_game(3.5)
	check(drill.output.get("Raw Copper", 0) == 1, "за цикл одна руда даже над двумя точками")
	drill.output.clear()
	for i in 21:
		for cycle in drill.output_limit + 1:
			drill._physics_process(drill.mine_time)
		if drill.output.get("Raw Copper", 0) != drill.output_limit or drill.has_job():
			check(false, "выход должен заполняться до лимита каждый раз")
			break
		drill.output.clear()
	check(drill.has_job() and deposits.get_drop(ore_cell) == "Raw Copper", "после 1050 единиц бур продолжает работать")
	b.dismantle(ore_cell)
	for i in 5:
		gm.world.hit_object(pos)
	check(gm.world.drops.get_child_count() == 2, "после демонтажа снова можно добывать вручную")
	for drop in gm.world.drops.get_children():
		drop._pick_up()
	await frames(2)

	print("== Совместимость с сохранениями")
	var saved: Dictionary = gm.world.get_save_data()
	deposits.clear_deposits()
	gm.world.load_save_data(saved)
	check(deposits.get_drop(ore_cell) == "Raw Copper" and deposits.get_drop(ore_cell + Vector2i.UP) == "Raw Gold", "ресурсы и их координаты сохранились")
	var old: Dictionary = saved.duplicate()
	gm.world.gather_layer.set_cell(ore_cell, 0, db.objects["Copper Ore"]["Atlas_Coords"][0])
	gm.world.gather_layer.set_cell(ore_cell + Vector2i.RIGHT, 0, db.objects["Rock"]["Atlas_Coords"][0])
	old["Objects"] = gm.world.gather_layer.tile_map_data
	old["Deposits"] = {ore_cell: ["Copper Deposit", 1], Vector2i(45, 28): ["Unknown Deposit", 10]}
	gm.world.load_save_data(old)
	check(deposits.cells.size() == 1 and deposits.get_drop(ore_cell) == "Raw Copper", "старый остаток и неизвестная залежь пропускаются")
	check(gm.world.get_object_at(ore_cell) == "" and gm.world.get_object_at(ore_cell + Vector2i.RIGHT) == "Rock", "глыба над залежью снята, отдельный камень остался")
	old.erase("Deposits")
	gm.world.load_save_data(old)
	check(deposits.get_drop(ore_cell) == "Raw Copper" and gm.world.get_object_at(ore_cell) == "", "карта до появления залежей: глыба заменена источником")
	var old_drill = b.create_building("Electric Drill", Vector2i(36, 34))
	var drill_data: Dictionary = old_drill.get_save_data()
	drill_data["Deposit"] = "Iron Ore"
	drill_data["Deposit_Tiles"] = {Vector2i(0, 0): Vector2i(0, 2), Vector2i(1, 1): Vector2i(1, 2)}
	old_drill.load_save_data(drill_data)
	old_drill.free()
	check(deposits.get_drop(Vector2i(36, 34)) == "Raw Iron" and deposits.get_drop(Vector2i(37, 35)) == "Raw Iron" and deposits.get_drop(Vector2i(37, 34)) == "", "под старым буром остались исходные клетки")

	test_generator()
	print("FAILURES: ", failures)
	quit(failures)

func test_single_deposit(deposit: String) -> void:
	var data: Dictionary = db.deposits[deposit]
	var variants: Dictionary = {}
	var cell := Vector2i(25, 20)
	for i in 10:
		var point := cell + Vector2i(2 * i, 0)
		deposits.set_deposit(point, deposit)
		var coords: Vector2i = deposits.get_cell_atlas_coords(point)
		if variants.has(coords):
			continue
		var tile: Image = gm.world._get_hover_tile_image(deposits, point)
		var rounded: bool = tile != null and tile.get_size() == Vector2i(16, 16) and tile.get_used_rect().has_area()
		for corner: Vector2i in [Vector2i.ZERO, Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15)]:
			rounded = rounded and tile.get_pixelv(corner).a == 0.0
		check(rounded and coords in data["SingleAtlas"], "%s %s — плитка россыпи с прозрачными углами" % [deposit, coords])
		variants[coords] = point
	check(variants.size() == 3, deposit + " — выбраны все три варианта")
	deposits.load_save_data(deposits.get_save_data())
	for coords: Vector2i in variants:
		var point: Vector2i = variants[coords]
		check(deposits.get_cell_atlas_coords(point) == coords and deposits.get_drop(point) == data["Drop"], deposit + " — после загрузки сохраняются вид и ресурс")
	deposits.set_deposit(cell + Vector2i.RIGHT, deposit)
	var left_edge: Vector2i = data["Atlas"] + Vector2i.DOWN
	check(deposits.get_cell_atlas_coords(cell) == left_edge and deposits.get_cell_atlas_coords(cell + Vector2i.RIGHT) == left_edge + Vector2i.RIGHT, deposit + " — смежные клетки на старых картах соединяются")
	deposits.clear_deposits()

func test_generator() -> void:
	var generator = load("res://World/map_generator.gd").new()
	var layers: Dictionary = {}
	for key in gm.world.get_layers():
		var layer := TileMapLayer.new()
		layer.tile_set = gm.world.get_layers()[key].tile_set
		layers[key] = layer
	var previous: Dictionary = {}
	for map_seed in [12345, 0, 42, 987654, 4294967295, 12345]:
		generator.generate(map_seed, layers)
		var found: Dictionary = {}
		var clear: bool = true
		var spaced: bool = true
		for cell: Vector2i in generator.deposits:
			var deposit: String = generator.deposits[cell]
			found[deposit] = found.get(deposit, 0) + 1
			for y in range(-1, 3):
				for x in range(-1, 2):
					var tile := cell + Vector2i(x, y)
					if not generator.is_land_cell(tile) or layers["Objects"].get_cell_source_id(tile) != -1:
						clear = false
			var neighbour: bool = false
			for other: Vector2i in generator.deposits:
				if cell == other:
					continue
				var distance: int = cell.distance_squared_to(other)
				if distance < 4:
					spaced = false
				if generator.deposits[other] == deposit and distance <= 13:
					neighbour = true
			spaced = spaced and neighbour
		print("  ", map_seed, " → ", found)
		check(clear and spaced, "точки сгруппированы, вокруг есть место для бура и выхода")
		for deposit: String in db.deposits:
			var vein: Array = generator.VEINS[deposit]
			check(found.get(deposit, 0) >= vein[0] * vein[1] and found.get(deposit, 0) <= vein[0] * vein[2], "плотность %s" % deposit)
		if map_seed == 12345:
			if not previous.is_empty():
				check(previous == generator.deposits, "повторная генерация с тем же сидом")
			previous = generator.deposits.duplicate()
	for layer in layers.values():
		layer.free()
