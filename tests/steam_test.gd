extends SceneTree

# Пар: насос на берегу -> труба -> котёл -> труба -> турбина -> провод -> электропечь
var main: Node
var gm
var bus
var db
var b
var world
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_steam.sav"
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

var s: Vector2i
var d: Vector2i
var n_boiler: int
var n_turbine: int
var n_furnace: int
var beside: Vector2i

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

# Клетка берега, от которой вглубь суши свободна полоса 9 x 18 клеток: машины пака до 6x4 и игрок сбоку
func find_shore() -> Array:
	for cell in world.terrain.get_used_cells():
		if not world.is_land(cell):
			continue
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if world.is_land(cell + direction):
				continue
			var inland: Vector2i = -direction
			var side: Vector2i = Vector2i(absi(inland.y), absi(inland.x))
			var ok: bool = true
			for n in range(0, 18):
				for w in 9:
					var c: Vector2i = cell + inland * n + side * w
					if not world.is_land(c) or b.get_building(c):
						ok = false
			if ok:
				return [cell, inland]
	return []

# Сколько клеток постройка занимает вдоль линии от берега вглубь
func length(item: String) -> int:
	var size: Vector2i = db.get_building_size(item)
	return size.x if d.x != 0 else size.y

# Левая верхняя клетка постройки, которая стоит на линии с клетки n (и вбок от неё)
func block(item: String, n: int) -> Vector2i:
	var size: Vector2i = db.get_building_size(item)
	var side: Vector2i = Vector2i(absi(d.y), absi(d.x))
	var width: int = size.y if d.x != 0 else size.x
	var cells: Array = [s + d * n, s + d * (n + length(item) - 1), s + d * n + side * (width - 1), s + d * (n + length(item) - 1) + side * (width - 1)]
	return Vector2i(cells.map(func(c): return c.x).min(), cells.map(func(c): return c.y).min())

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	world = gm.world
	var found: Array = find_shore()
	check(not found.is_empty(), "нашёлся берег")
	s = found[0]
	d = found[1]
	for n in range(0, 18):
		for side in range(-1, 9):
			world.gather_layer.set_cell(s + d * n + Vector2i(absi(d.y), absi(d.x)) * side, -1)
	# Насос, пустая клетка с трубой, котёл, турбина, печь — подряд по линии; игрок сбоку от них
	n_boiler = length("Water Pump") + 1
	n_turbine = n_boiler + length("Boiler")
	n_furnace = n_turbine + length("Steam Turbine")
	beside = Vector2i(absi(d.y), absi(d.x)) * 7
	gm.player.global_position = world.terrain.map_to_local(s + d * 3 + beside)
	await frames(3)

	print("== Установка")
	bus.add_item_to_inventory.emit("Water Pump", 1)
	bus.add_item_to_inventory.emit("Stone Furnace", 1)
	check(b.can_place("Water Pump", block("Water Pump", 0)), "насос ставится на берег")
	# место 2x2 на суше без воды вокруг рядом с игроком
	var inland: Vector2i = Vector2i.MAX
	var player_cell: Vector2i = world.terrain.local_to_map(gm.player.global_position)
	for dx in range(-6, 7):
		for dy in range(-6, 7):
			var c: Vector2i = player_cell + Vector2i(dx, dy)
			if inland == Vector2i.MAX and b.can_place("Stone Furnace", c) and not b._is_shore(c, Vector2i(2, 2)):
				inland = c
	check(inland != Vector2i.MAX and not b.can_place("Water Pump", inland), "насос не ставится вглубь суши %s" % inland)
	bus.remove_item_from_inventory.emit("Water Pump", 1)
	bus.remove_item_from_inventory.emit("Stone Furnace", 1)
	# Трубы по линии до первой клетки турбины: под турбиной одна
	for n in range(0, n_turbine + 1):
		put("Pipe", s + d * n)
	var pump = put("Water Pump", block("Water Pump", 0))
	var boiler = put("Boiler", block("Boiler", n_boiler))
	var turbine = put("Steam Turbine", block("Steam Turbine", n_turbine))
	var furnace = put("Electric Furnace", block("Electric Furnace", n_furnace))
	check(boiler.size == Vector2i(4, 2) and turbine.size == Vector2i(6, 4) and pump.size == Vector2i(2, 1), "размеры машин пака: котёл 4x2, турбина 6x4, насос 2x1")
	check(b.get_pipe(s + d * n_turbine) != null and b.get_building(s + d * n_turbine) == turbine, "под турбиной труба")
	check(b.fluid_networks.size() == 1 and pump.fluid_network != null and pump.fluid_network == boiler.fluid_network and boiler.fluid_network == turbine.fluid_network, "одна сеть труб на всех")
	check(turbine.network == furnace.network, "турбина и печь в одной энергосети, без проводов")
	check(not furnace.is_fluid_node and furnace.fluid_network == null, "печь трубе не нужна")
	check(not b.can_place("Sapling", s + d * (n_boiler - 1)) and not b.can_place("Pipe", s + d * (n_boiler - 1)), "на трубу саженец и вторую трубу нельзя")

	print("== Вода")
	await wait_game(1.0)
	var net = pump.fluid_network
	check(net.get_amount("Water") + boiler.water >= 25.0, "насос накачал воду: в трубах %d, в котле %d" % [net.get_amount("Water"), boiler.water])
	check(boiler.get_status_text().contains("No fuel") and not boiler.is_working, "без топлива котёл стоит")

	print("== Пар и энергия")
	var smelt: String = db.craftings.keys().filter(func(r): return db.craftings[r]["Station"] == "Electric Furnace")[0]
	load_machine(furnace, smelt, 20)
	boiler.put_input("Coal", 2)
	boiler.enqueue("Boiler Coal", 2)
	await wait_game(4.0)
	if OS.get_environment("SHOTS_DIR") != "":
		var cam: Camera2D = main.get_node("Game/PlayerCamera")
		cam.set_process(false)
		cam.global_position = world.terrain.map_to_local(s + d * 3)
		cam.zoom = Vector2(4, 4)
		cam.reset_physics_interpolation()
		await frames(3)
		var boiler_screen: Vector2 = root.get_final_transform() * (root.get_canvas_transform() * boiler.global_position)
		Input.warp_mouse(boiler_screen)
		var motion := InputEventMouseMotion.new()
		motion.position = boiler_screen
		Input.parse_input_event(motion)
		await frames(6)
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS_DIR") + "/steam_chain.png")
		for target in [["steam_pipe", s + d], ["steam_turbine", s + d * 4]]:
			var at: Vector2 = root.get_final_transform() * (root.get_canvas_transform() * world.terrain.map_to_local(target[1]))
			Input.warp_mouse(at)
			var move := InputEventMouseMotion.new()
			move.position = at
			Input.parse_input_event(move)
			await frames(6)
			root.get_texture().get_image().save_png(OS.get_environment("SHOTS_DIR") + "/" + target[0] + ".png")
		cam.set_process(true)
	print("  котёл: ",boiler.get_status_text().replace("\n", " | "))
	print("  турбина: ", turbine.get_status_text().replace("\n", " | "))
	print("  печь: ", furnace.get_status_text().replace("\n", " | "))
	check(boiler.is_working and boiler.steam_rate > 0.0, "котёл кипятит воду в пар")
	check(turbine.get_power_supply() > 0.0 and turbine.is_working, "турбина даёт энергию")
	check(furnace.get_power_ratio() > 0.95, "печь работает на паре: %d%%" % roundi(furnace.get_power_ratio() * 100.0))
	check(boiler.progress > 0.0 or boiler.queue[0]["Count"] < 2, "уголь горит")
	check(gm.player.global_position != Vector2.ZERO and pump.pump_rate == 30.0, "насос 30 в секунду")

	print("== Сколько тратится и производится")
	var pipe_info: String = b.get_pipe(s + d).get_info()
	print("  труба: ", pipe_info.replace("\n", " | "))
	print("  насос: ", pump.get_status_text().replace("\n", " | "))
	check(pipe_info.contains("Water") and pipe_info.contains("Steam") and pipe_info.contains("/s"), "у трубы запас и поток воды и пара")
	var net_now = boiler.fluid_network
	check(net_now.in_rate.get("Steam", 0.0) > 10.0 and net_now.out_rate.get("Steam", 0.0) > 0.0, "пар: +%d/s  -%d/s" % [net_now.in_rate.get("Steam", 0.0), net_now.out_rate.get("Steam", 0.0)])
	check(net_now.in_rate.get("Water", 0.0) >= 11.0, "вода приходит: +%d/s" % net_now.in_rate.get("Water", 0.0))
	check(boiler.get_status_text().contains("Water -12/s") and boiler.get_status_text().contains("Steam +12/s") and boiler.get_status_text().contains("1 Coal per"), "котёл: поток и расход угля")
	check(turbine.get_status_text().contains("Steam -") and turbine.get_network_text().contains("Energy:"), "турбина: пар в секунду и нагрузка сети")
	check(pump.get_status_text().begins_with("Water +"), "насос: сколько качает")

	print("== Вода кончилась")
	b.set_build_item("")
	gm.player.global_position = world.terrain.map_to_local(s + beside)
	await frames(2)
	b.dismantle(s)
	check(b.get_building(s) is Object and b.get_pipe(s) != null and b.buildings.get(s) == null, "насос разобран, труба под ним осталась")
	# остаток воды выпит
	boiler.water = 0.0
	boiler.fluid_network.take("Water", 9999.0)
	await wait_game(0.5)
	check(not boiler.is_working and boiler.get_status_text().contains("No water") and boiler.get_led_color() == boiler.LED_LOW_POWER, "без воды котёл стоит, жёлтый индикатор")

	print("== Трубы в руке")
	gm.player.global_position = world.terrain.map_to_local(s + d * 3 + beside)
	await frames(2)
	bus.add_item_to_inventory.emit("Pipe", 1)
	b.set_build_item("Pipe")
	await frames(2)
	check(b.get_pipe(s + d * n_turbine).z_index == 1, "с трубой в руке трубы под машинами поверх")
	b.dismantle(s + d * n_turbine)
	check(b.get_pipe(s + d * n_turbine) == null and b.get_building(s + d * n_turbine) == turbine, "X с трубой в руке убрал только трубу")
	check(turbine.fluid_network == null and not turbine.get_status_text().contains("pipe"), "турбина без трубы, про трубу в подсказке ни слова")
	b.set_build_item("")

	print("== Сохранение воды и пара")
	b.place("Pipe", s + d * n_turbine)
	await frames(2)
	b.fluid_networks[0].put("Water", 120.0)
	var water_before: float = b.fluid_networks.map(func(f): return f.get_amount("Water")).reduce(func(a, x): return a + x, 0.0)
	var saved: Array = b.get_save_data()
	for building in b.get_placed_buildings() + b.pipes.values():
		building.free()
	b.buildings.clear()
	b.pipes.clear()
	b.fluid_networks.clear()
	b.load_save_data(saved)
	var water_after: float = b.fluid_networks.map(func(f): return f.get_amount("Water")).reduce(func(a, x): return a + x, 0.0)
	check(b.pipes.size() == n_turbine + 1 and absf(water_after - water_before) < 0.5, "трубы и вода в них сохранились: %.1f -> %.1f" % [water_before, water_after])
	var loaded_boiler = b.get_building(s + d * n_boiler)
	check(loaded_boiler.water >= 0.0 and loaded_boiler.fluid_network != null, "котёл после загрузки на трубе")

	print("FAILURES: ", failures)
	quit(failures)
