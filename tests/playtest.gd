extends SceneTree

var main: Node
var gm: Node
var bus: Node
var player
var inv
var world
var buildings
var station
var storage_panel
var shots_dir: String
var failures: int = 0

func _initialize() -> void:
	shots_dir = OS.get_environment("SHOTS_DIR")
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

# Ждать игровое время (таймер учитывает Engine.time_scale)
func wait_game(seconds: float) -> void:
	Engine.time_scale = 4.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0


# Клетка 16: постройка 2x2 из старой клетки c (32) стоит в 2c, объект карты — в 2c+1
func c16(old: Vector2i) -> Vector2i:
	return old * 2

func o16(old: Vector2i) -> Vector2i:
	return old * 2 + Vector2i.ONE

func check(cond: bool, what: String) -> void:
	if cond:
		print("  OK   ", what)
	else:
		failures += 1
		print("  FAIL ", what)

func shot(name: String) -> void:
	if shots_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await frames(4)
	var img: Image = root.get_texture().get_image()
	img.save_png(shots_dir + "/" + name + ".png")
	print("  shot ", name)

func cell_pos(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 32.0 + Vector2(16, 16)

# Клетки теста — по старой карте 32 пикселя (cell_pos — середина старой клетки). Дотягивание:
# перед действием подходим к цели
func approach(cell: Vector2i) -> void:
	player.global_position = cell_pos(cell) + Vector2(0, 40)

func interact_at(cell: Vector2i) -> void:
	approach(cell)
	bus.cell_interaction.emit(cell_pos(cell))

func dismantle_at(cell: Vector2i) -> void:
	approach(cell)
	bus.cell_dismantle.emit(cell_pos(cell))

# Объекты ломаются ударами (ЛКМ): бьём до конца и сразу подбираем добычу
func harvest(cell: Vector2i) -> void:
	approach(cell)
	for i in ceili(world.get_object_health(o16(cell))):
		world.hit_object(cell_pos(cell))
	for drop in world.drops.get_children():
		drop._pick_up()

func give(item: String, amount: int) -> void:
	bus.add_item_to_inventory.emit(item, amount)

func clear_inventory() -> void:
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.inventory_list[item])

# Дрова генератора: лежат во входе, пока не сгорят (промежуточного буфера нет)
func fuel(generator) -> int:
	return generator.input.get("Wood", 0)

func types_ok() -> bool:
	return inv.inventory_list.size() <= inv.max_item_types

func move_player(cell: Vector2i) -> void:
	player.global_position = cell_pos(cell)
	var cam = main.get_node("Game/PlayerCamera")
	cam.global_position = player.global_position
	cam.reset_physics_interpolation()
	player.reset_physics_interpolation()

func hover(cell: Vector2i) -> void:
	Input.warp_mouse(root.get_canvas_transform() * cell_pos(cell))

func run() -> void:
	await frames(5)
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	player = gm.player
	inv = player.inventory
	world = main.get_node("Game/World")
	buildings = gm.buildings
	station = gm.station_window
	storage_panel = gm.storage_panel

	print("== 2. Сбор")
	for x in range(2, 6):
		harvest(Vector2i(x, 1))
	check(inv.get_amount("Wood") > 0, "дерево собрано: %d" % inv.get_amount("Wood"))
	while inv.get_amount("Wood") < 12:
		give("Wood", 5)

	print("== 3. Печь")
	for x in range(7, 11):
		harvest(Vector2i(x, 1))
	while inv.get_amount("Stone") < 12:
		give("Stone", 5)
	bus.remove_item_from_inventory.emit("Stone", inv.get_amount("Stone") - 12)
	check(not root.get_node("Database").craftings.has("Stone Furnace"), "рецепта печи нет: постройки — в меню построек")
	var build_menu = main.get_node("UI/BuildMenu")
	build_menu.toggle(2)
	check(build_menu.is_open() and build_menu.get_category_items(2).has("Stone Furnace"), "вкладка Production открыта, в ней печь")
	check(build_menu.can_afford("Stone Furnace"), "камня на печь хватает")

	move_player(Vector2i(11, 5))
	await frames(5)
	build_menu.select("Stone Furnace")
	check(buildings.build_item == "Stone Furnace" and build_menu.is_open(), "иконка включила стройку, трей остался открытым")
	build_menu.toggle(2)
	world.gather_layer.set_cell(c16(Vector2i(7, 2)), 0, root.get_node("Database").objects["Rock"]["Atlas_Coords"][0])
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(7, 2))), "нельзя на камень")
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(0, 0))), "нельзя на воду")
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(11, 5))), "нельзя на игрока")
	check(buildings.can_place("Stone Furnace", c16(Vector2i(11, 3))), "можно на траву")
	buildings.place("Stone Furnace", c16(Vector2i(11, 3)))
	check(buildings.get_building(c16(Vector2i(11, 3))) != null, "печь стоит")
	check(buildings.build_item == "", "режим выключился — на вторую печь камня нет")
	check(inv.get_amount("Stone") == 0, "12 камня ушли на печь")

	print("== 4. Плавка меди")
	clear_inventory()
	give("Coal", 4)
	give("Raw Copper", 6)
	var furnace = buildings.get_building(c16(Vector2i(11, 3)))
	interact_at(Vector2i(11, 3))
	await frames(2)
	check(station.machine == furnace, "F по печи открыл панель печи")
	check(station.get_recipes().has("Copper Ingot") and station.selected == "", "рецепт слитка меди в печи, способ ещё не выбран")
	station._pick("Copper Ingot")
	check(station.get_state()[0].begins_with("Needs "), "выбран способ — печь просит руду")
	check(station.deposit("Coal") == 4 and furnace.fuel_count == 3 and furnace.fuel_remaining > 0.0 and furnace.input.is_empty(), "уголь из кармана лёг в топку, один сразу горит")
	check(station.deposit("Raw Copper") == 6 and furnace.input.get("Raw Copper", 0) == 6 and inv.get_amount("Raw Copper") == 0, "вся руда легла во вход")
	await frames(3)
	check(furnace.is_working and station.get_state()[0] == "Smelting", "печь плавит сама, без кнопок")
	Engine.time_scale = 8.0
	await create_timer(1.0).timeout
	await shot("02_furnace_working")
	var waited: float = 0.0
	while furnace.output.get("Copper Ingot", 0) < 6 and waited < 240.0:
		await create_timer(1.0).timeout
		waited += 1.0
	Engine.time_scale = 1.0
	check(furnace.output.get("Copper Ingot", 0) == 6, "печь выдала 6 слитков: %s" % str(furnace.output))
	check(furnace.input.is_empty() and furnace.progress_recipe == "", "руда кончилась, печь встала")
	station._pick("Tin Ingot")
	check(furnace.auto_recipe == "Copper Ingot" and furnace.output.get("Copper Ingot", 0) == 6, "пока медь в выходе, на олово не переключить")
	station.close()
	interact_at(Vector2i(11, 3))
	check(station.machine == furnace and furnace.output.get("Copper Ingot", 0) == 6 and inv.get_amount("Copper Ingot") == 0, "F открыл окно печи и ничего не забрал")
	station.hovered_kind = "out"
	station.withdraw("Copper Ingot")
	check(inv.get_amount("Copper Ingot") == 6, "слитки забраны щелчком по ячейке выхода")
	check(furnace.output.is_empty(), "выход печи пуст")
	station._pick("Tin Ingot")
	check(furnace.auto_recipe == "Tin Ingot", "выход пуст — рецепт сменился на олово")
	station.close()

	print("== 5. Ящик и цепочка деталей в пределах 8 типов")
	clear_inventory()
	give("Wood", 10)
	buildings.place("Storage Crate", c16(Vector2i(16, 5)))
	check(buildings.get_building(c16(Vector2i(16, 5))) != null and inv.get_amount("Wood") == 0, "ящик поставлен за 10 дерева")
	# Детали делает сборщик. Прохождение без выдачи предметов — first_line_test.
	give("Iron Ingot", 6)
	give("Gold Ingot", 3)
	give("Copper Ingot", 5)
	give("Copper Wire", 4)
	give("Iron Gear", 7)
	give("Circuit", 2)
	check(types_ok(), "типов %d/%d" % [inv.inventory_list.size(), inv.max_item_types])

	interact_at(Vector2i(16, 5))
	await frames(1)
	check(storage_panel.is_open(), "F по ящику открыл его")
	for item in ["Iron Ingot", "Gold Ingot", "Copper Ingot"]:
		storage_panel.deposit(item)
	var crate = buildings.get_building(c16(Vector2i(16, 5)))
	check(crate.get_items().size() == 3 and inv.get_amount("Iron Ingot") == 0, "слитки в ящике: %s" % str(crate.get_items()))
	move_player(Vector2i(16, 7))
	await frames(4)
	await shot("03_storage_panel")

	give("Stone", 22)
	var book = main.get_node("UI/RecipeBook")
	book.open()
	await frames(2)
	check(not storage_panel.visible, "книга рецептов закрыла ящик")
	book.close()
	interact_at(Vector2i(16, 5))
	storage_panel.withdraw("Iron Ingot")
	storage_panel.withdraw("Copper Ingot")
	check(inv.get_amount("Copper Ingot") == 5, "медь взята из ящика")
	storage_panel.close()
	check(buildings.can_pay("Burner Generator") and buildings.can_pay("Crusher") and buildings.can_pay("Electric Drill"), "материалов хватает на генератор, дробилку и бур")
	check(types_ok(), "типов %d/%d: %s" % [inv.inventory_list.size(), inv.max_item_types, str(inv.inventory_list)])
	await shot("04_hand_crafting")

	print("== 6. Энергосеть")
	move_player(Vector2i(21, 5))
	await frames(5)
	check(not buildings.can_place("Electric Drill", c16(Vector2i(21, 2))), "бур не ставится на траву")
	check(world.deposits.get_deposit(o16(Vector2i(20, 2))) == "Copper Deposit", "на месте медной глыбы открытая залежь")
	check(buildings.can_place("Electric Drill", c16(Vector2i(20, 2))), "бур сразу ставится на залежь")
	buildings.place("Electric Drill", c16(Vector2i(20, 2)))
	buildings.place("Burner Generator", c16(Vector2i(22, 2)))
	buildings.place("Crusher", c16(Vector2i(21, 4)))
	# Энергия общая на весь мир: провода не нужны
	check(buildings.networks.size() == 1, "одна энергосеть: %d" % buildings.networks.size())
	check(buildings.networks[0].members.size() == 3, "в сети бур, генератор и дробилка: %d" % buildings.networks[0].members.size())
	var drill = buildings.get_building(c16(Vector2i(20, 2)))
	var generator = buildings.get_building(c16(Vector2i(22, 2)))
	var crusher = buildings.get_building(c16(Vector2i(21, 4)))
	check(drill.get_ore() == "Raw Copper", "бур на медной залежи")
	await frames(3)
	check(drill.get_status_text().contains("No power"), "без топлива бур стоит")

	clear_inventory()
	give("Raw Copper", 4)
	give("Wood", 20)
	interact_at(Vector2i(21, 4))
	await frames(1)
	check(station.machine == crusher, "панель дробилки")
	station._pick("Crushed Copper")
	check(station.deposit("Raw Copper") == 4 and inv.get_amount("Raw Copper") == 0, "руда легла в дробилку")
	interact_at(Vector2i(22, 2))
	await frames(1)
	check(station.machine == generator, "панель генератора")
	check(station.get_recipes().has("Burn Wood") and station.get_recipes().has("Burn Coal"), "в генераторе топливо: дерево и уголь")
	station._pick("Burn Wood")
	station.deposit("Wood", 10)
	check(inv.get_amount("Wood") == 10, "в генератор ушло 10 дерева")
	station.close()

	await frames(10)
	var net = buildings.networks[0]
	print("  supply ", net.supply, " demand ", net.demand, " satisfaction ", net.satisfaction, " load ", net.usage)
	check(is_equal_approx(net.supply, 40.0), "генератор даёт 40 Вт")
	check(is_equal_approx(net.demand, 50.0), "бур 20 + дробилка 30 = 50 Вт")
	check(is_equal_approx(net.satisfaction, 0.8), "скорость машин 80%")

	await wait_game(8.0)
	check(drill.output.get("Raw Copper", 0) >= 2, "бур добыл медь: %s" % str(drill.output))
	check(crusher.output.get("Crushed Copper", 0) >= 4, "дробилка выдала пыль: %s" % str(crusher.output))
	check(fuel(generator) < 10, "генератор сжёг дрова: осталось %d" % fuel(generator))
	print("  generator: ", generator.get_status_text().replace("\n", " | "))
	print("  crusher:   ", crusher.get_status_text().replace("\n", " | "))
	print("  drill:     ", drill.get_status_text().replace("\n", " | "))
	move_player(Vector2i(20, 5))
	await frames(10)
	hover(Vector2i(21, 4))
	await shot("05_base_powered")

	# дробилка доделала работу — генератор перестаёт жечь топливо сверх нужного
	await wait_game(8.0)
	var fuel_left: int = fuel(generator)
	print("  после простоя дробилки топлива: ", fuel_left, ", load ", net.usage)

	print("== 7. Разборка")
	var drill_ore: int = drill.output.get("Raw Copper", 0)
	dismantle_at(Vector2i(20, 2))
	check(world.deposits.get_deposit(o16(Vector2i(20, 2))) == "Copper Deposit", "после бура залежь осталась")
	check(inv.get_amount("Electric Drill") == 0 and inv.get_amount("Iron Ingot") == 2 and inv.get_amount("Copper Ingot") == 1, "разборка вернула материалы бура, а не бур (+%d руды)" % drill_ore)

	print("== 8. Режим строительства")
	give("Conveyor Belt", 4)
	bus.build_mode_requested.emit("Conveyor Belt")
	hover(Vector2i(22, 3))
	await frames(5)
	await shot("06_build_ghost")
	buildings.set_build_item("")

	print("== 9. Лимит инвентаря")
	clear_inventory()
	give("Stone", inv.get_capacity() - 5)
	check(inv.get_free_space("Stone") == 5, "свободно 5")
	harvest(Vector2i(7, 15))
	check(inv.get_total_amount() <= inv.get_capacity(), "сбор не переполняет инвентарь: %d/%d" % [inv.get_total_amount(), inv.get_capacity()])

	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
