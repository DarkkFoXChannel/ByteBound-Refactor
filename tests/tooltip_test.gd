extends "res://tests/hotbar_test.gd"

var tip
var bus

func place(item: String, cell: Vector2i):
	var building = gm.buildings.create_building(item, cell)
	gm.buildings._add_building(building)
	return building

func capture(_label: String) -> void:
	await process_frame

func hover(cell: Vector2i, label: String, expected: String) -> void:
	move(view.canvas_transform * gm.world.terrain.map_to_local(cell))
	await frames()
	tip._process(2.1)
	await frames()
	check(tip.visible and tip.resource_tag.visible and tip.text == expected and not tip.keys_box.is_visible_in_tree(), label + " " + tip.text.replace("\n", " / "))
	await capture(label)

func run() -> void:
	await frames()
	gm.is_mouse_in_window = true
	tip = main.get_node("UI/Tooltip")
	bus = root.get_node("EventBus")
	var db = root.get_node("Database")
	var c := Vector2i(36, 24)
	for x in range(-8, 9):
		for y in range(-7, 8):
			gm.world.gather_layer.erase_cell(c + Vector2i(x, y))
	gm.world.deposits.clear_deposits()
	gm.player.global_position = gm.world.terrain.map_to_local(c)
	gm.camera.snap_to_player()
	var tree := c + Vector2i(-3, -1)
	gm.world.gather_layer.set_cell(tree, 0, db.objects.Tree.Atlas_Coords[0])
	var ore := c + Vector2i(2, -1)
	gm.world.deposits.set_deposit(ore, "Copper Deposit")
	var drill = place("Electric Drill", c + Vector2i(4, 2))
	check(tip._machine_status(drill) == gm.settings.menu_text("Нет залежи", "No deposit"), "пустая порода")
	gm.world.deposits.set_deposit(drill.cell, "Iron Deposit")
	check(tip._machine_status(drill) == gm.settings.menu_text("Нет энергии", "No power"), "бур без энергии")
	drill.output["Raw Iron"] = drill.output_limit
	var furnace = place("Stone Furnace", c + Vector2i(-5, 2))
	furnace.put_input("Raw Copper", 10)
	var crate = place("Storage Crate", c + Vector2i(-2, 2))
	crate.add("Stone", 12)
	var arm = place("Robot Arm", c + Vector2i(1, 2))
	var belt = place("Conveyor Belt", c + Vector2i(2, 2))
	var terminal = place("Planetary Terminal", c + Vector2i(-1, -5))
	terminal.insert_item("Steel Ingot", 15)
	var s = gm.settings
	await frames()
	await hover(tree, "tree", s.menu_text("Дерево", "Tree"))
	gm.world.hit_object(gm.world.terrain.map_to_local(ore))
	await hover(ore, "ore", s.menu_text("Медная жила", "Copper Deposit"))
	check(tip.resource_tag.maximum == 5 and tip.resource_tag.health == 4, "деления жилы")
	await hover(drill.cell, "drill", s.menu_text("Электробур\nБуфер полон", "Electric Drill\nBuffer full"))
	await hover(furnace.cell, "fuel", s.menu_text("Каменная печь\nНет топлива", "Stone Furnace\nNo fuel"))
	furnace.put_fuel("Coal", 2)
	await physics_frame
	await hover(furnace.cell, "working", s.menu_text("Каменная печь\nРаботает", "Stone Furnace\nWorking"))
	await hover(crate.cell, "crate", s.menu_text("Ящик", "Storage Crate") + "\n12/" + str(crate.capacity))
	await hover(arm.cell, "arm", s.menu_text("Манипулятор", "Robot Arm"))
	await hover(belt.cell, "belt", s.menu_text("Конвейер", "Conveyor Belt"))
	await hover(terminal.cell, "terminal", s.menu_text("Планетарный терминал\nГрузовой док: 25%", "Planetary Terminal\nCargo dock: 25%"))
	check(tip.resource_tag.progress == 25, "шкала терминала")
	bus.add_item_to_inventory.emit("Iron Gear", 3)
	bus.station_opened.emit(furnace)
	await frames()
	var pocket = gm.player_inventory_ui
	move(pocket.get_drop_point("Iron Gear"))
	await frames()
	check(tip.visible and tip.text == s.menu_text("Железная шестерня", "Iron Gear"), "только имя у печи")
	await capture("pocket")
	for x in [-50, 1240]:
		tip.position.x = x
		tip._fit_screen()
		check(tip.position.x >= 4 and tip.get_global_rect().end.x <= view.size.x - 4, "край экрана " + str(x))
	quit(failures)
