extends SceneTree

var main: Node
var gm: Node
var bus: Node
var player
var inv
var world
var buildings
var menu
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

func craft(recipe: String, amount: int = 1) -> void:
	menu._select_recipe(recipe)
	menu.amount_field.value = amount
	menu._on_craftbutton_pressed()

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
	menu = gm.crafting_menu
	storage_panel = gm.storage_panel

	print("== 1. Пустое меню крафта")
	menu.open(null)
	await frames(2)
	check(menu.empty_label.visible, "без ресурсов рецептов нет, видна подсказка")
	await shot("01_empty_menu")
	menu.close()

	print("== 2. Сбор и рюкзак")
	for x in range(2, 6):
		harvest(Vector2i(x, 1))
	check(inv.get_amount("Wood") > 0, "дерево собрано: %d" % inv.get_amount("Wood"))
	while inv.get_amount("Wood") < 12:
		give("Wood", 5)
	menu.open(null)
	await frames(2)
	check(menu.entries.has("Backpack"), "рецепт рюкзака открыт")
	check(not menu.entries.has("Stone Furnace"), "печь скрыта без камня")
	var types_before: int = inv.max_item_types
	craft("Backpack")
	check(inv.max_item_types == types_before + 4, "рюкзак дал +4 типа: %d" % inv.max_item_types)
	menu._select_recipe("Backpack")
	check(menu.craft_button.disabled and menu.craft_hint.text == "Already equipped", "второй рюкзак нельзя: " + menu.craft_hint.text)
	menu.close()

	print("== 3. Печь")
	for x in range(7, 11):
		harvest(Vector2i(x, 1))
	while inv.get_amount("Stone") < 12:
		give("Stone", 5)
	menu.open(null)
	await frames(2)
	check(menu.entries.has("Stone Furnace"), "рецепт печи открылся")
	craft("Stone Furnace")
	check(inv.get_amount("Stone Furnace") == 1, "печь в инвентаре")
	menu.close()

	move_player(Vector2i(11, 5))
	await frames(5)
	bus.build_mode_requested.emit("Stone Furnace")
	check(buildings.build_item == "Stone Furnace", "режим строительства")
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(7, 2))), "нельзя на камень")
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(0, 0))), "нельзя на воду")
	check(not buildings.can_place("Stone Furnace", c16(Vector2i(11, 5))), "нельзя на игрока")
	check(buildings.can_place("Stone Furnace", c16(Vector2i(11, 3))), "можно на траву")
	buildings.place("Stone Furnace", c16(Vector2i(11, 3)))
	check(buildings.get_building(c16(Vector2i(11, 3))) != null, "печь стоит")
	check(buildings.build_item == "", "режим выключился — печи кончились")
	check(inv.get_amount("Stone Furnace") == 0, "печь ушла из инвентаря")

	print("== 4. Плавка меди")
	clear_inventory()
	give("Coal", 10)
	give("Raw Copper", 10)
	var furnace = buildings.get_building(c16(Vector2i(11, 3)))
	interact_at(Vector2i(11, 3))
	await frames(2)
	check(menu.visible and menu.machine == furnace, "F по печи открыл её меню")
	check(menu.entries.has("Copper Ingot"), "рецепт слитка меди в печи")
	check(not menu.entries.has("Tin Ingot"), "олово скрыто — его ещё не находили")
	menu._select_recipe("Copper Ingot")
	menu.amount_field.value = 3
	menu._on_craftbutton_pressed()
	check(inv.get_amount("Coal") == 7 and inv.get_amount("Raw Copper") == 4, "в печь ушло 6 руды и 3 угля")
	check(furnace.queue.size() == 1 and furnace.queue[0]["Count"] == 3, "3 задания в очереди")
	await wait_game(1.5)
	await shot("02_furnace_working")
	await wait_game(11.0)
	check(furnace.output.get("Copper Ingot", 0) == 6, "печь выдала 6 слитков: %s" % str(furnace.output))
	check(furnace.queue.is_empty(), "очередь печи пуста")
	menu.close()
	interact_at(Vector2i(11, 3))
	check(inv.get_amount("Copper Ingot") == 6, "слитки забраны по F")
	check(furnace.output.is_empty(), "выход печи пуст")
	menu.close()

	print("== 5. Ящик и цепочка деталей в пределах 8 типов")
	clear_inventory()
	give("Wood", 20)
	menu.open(null)
	await frames(2)
	craft("Storage Crate")
	check(inv.get_amount("Storage Crate") == 1, "ящик скрафчен")
	menu.close()
	buildings.place("Storage Crate", c16(Vector2i(16, 5)))
	give("Iron Ingot", 20)
	give("Gold Ingot", 5)
	give("Copper Ingot", 10)
	menu.open(null)
	await frames(2)
	craft("Copper Wire", 5)
	craft("Iron Gear", 7)
	craft("Circuit", 2)
	check(inv.get_amount("Copper Wire") == 4 and inv.get_amount("Iron Gear") == 7 and inv.get_amount("Circuit") == 2, "провод 4, шестерни 7, платы 2")
	check(types_ok(), "типов %d/%d" % [inv.inventory_list.size(), inv.max_item_types])
	menu.close()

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

	give("Stone Furnace", 1)
	menu.open(null)
	await frames(2)
	check(not storage_panel.visible, "меню крафта закрыло ящик")
	check(menu.entries.has("Burner Generator"), "генератор открыт")
	craft("Burner Generator")
	check(inv.get_amount("Burner Generator") == 1, "генератор скрафчен")
	menu.close()
	interact_at(Vector2i(16, 5))
	storage_panel.withdraw("Copper Ingot")
	check(inv.get_amount("Copper Ingot") == 5, "медь взята из ящика")
	storage_panel.close()
	menu.open(null)
	await frames(2)
	craft("Copper Wire", 2)
	give("Bronze Ingot", 8)
	give("Stone", 10)
	craft("Crusher")
	craft("Electric Drill")
	check(inv.get_amount("Crusher") == 1 and inv.get_amount("Electric Drill") == 1, "дробилка и бур скрафчены")
	check(types_ok(), "типов %d/%d: %s" % [inv.inventory_list.size(), inv.max_item_types, str(inv.inventory_list)])
	await shot("04_hand_crafting")
	menu.close()

	print("== 6. Энергосеть")
	move_player(Vector2i(21, 5))
	await frames(5)
	check(not buildings.can_place("Electric Drill", c16(Vector2i(21, 2))), "бур не ставится на траву")
	check(world.deposits.get_deposit(o16(Vector2i(20, 2))) == "Copper Deposit", "под медной глыбой медная залежь")
	check(not buildings.can_place("Electric Drill", c16(Vector2i(20, 2))), "бур не ставится на глыбу")
	world.gather_layer.erase_cell(o16(Vector2i(20, 2)))
	check(buildings.can_place("Electric Drill", c16(Vector2i(20, 2))), "глыбу сломали — бур ставится на залежь")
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
	check(menu.machine == crusher, "меню дробилки")
	craft("Crushed Copper", 4)
	check(crusher.queue.size() == 1, "руда в дробилке")
	interact_at(Vector2i(22, 2))
	await frames(1)
	check(menu.machine == generator, "меню генератора")
	check(menu.entries.has("Burn Wood") and menu.entries.has("Burn Coal"), "в генераторе топливо: дерево и уголь")
	craft("Burn Wood", 10)
	menu.close()

	await frames(10)
	var net = buildings.networks[0]
	print("  supply ", net.supply, " demand ", net.demand, " satisfaction ", net.satisfaction, " load ", net.usage)
	check(is_equal_approx(net.supply, 40.0), "генератор даёт 40 Вт")
	check(is_equal_approx(net.demand, 50.0), "бур 20 + дробилка 30 = 50 Вт")
	check(is_equal_approx(net.satisfaction, 0.8), "скорость машин 80%")

	await wait_game(8.0)
	check(drill.output.get("Raw Copper", 0) >= 2, "бур добыл медь: %s" % str(drill.output))
	check(crusher.output.get("Crushed Copper", 0) >= 4, "дробилка выдала пыль: %s" % str(crusher.output))
	check(generator.queue.size() == 1 and generator.queue[0]["Count"] < 10, "генератор сжёг дрова: осталось %d" % generator.queue[0]["Count"])
	print("  generator: ", generator.get_status_text().replace("\n", " | "))
	print("  crusher:   ", crusher.get_status_text().replace("\n", " | "))
	print("  drill:     ", drill.get_status_text().replace("\n", " | "))
	move_player(Vector2i(20, 5))
	await frames(10)
	hover(Vector2i(21, 4))
	await shot("05_base_powered")

	# дробилка доделала работу — генератор перестаёт жечь топливо сверх нужного
	await wait_game(8.0)
	var fuel_left: int = generator.queue[0]["Count"] if not generator.queue.is_empty() else 0
	print("  после простоя дробилки топлива: ", fuel_left, ", load ", net.usage)

	print("== 7. Разборка")
	var drill_ore: int = drill.output.get("Raw Copper", 0)
	dismantle_at(Vector2i(20, 2))
	check(world.deposits.get_deposit(o16(Vector2i(20, 2))) == "Copper Deposit", "после бура залежь осталась")
	check(inv.get_amount("Electric Drill") == 1, "бур вернулся в инвентарь (+%d руды)" % drill_ore)

	print("== 8. Режим строительства")
	give("Data Cable", 4)
	bus.build_mode_requested.emit("Data Cable")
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
