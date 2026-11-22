extends SceneTree

# Меню построек (UI/BuildMenu): вкладки по Database.build_categories, карточки с ценой, постройка
# оплачивается материалами из кармана, разборка возвращает материалы; старые предметы-постройки
# ставятся как раньше; постройки пропали из ручного крафта
var main: Node
var gm
var bus
var b
var db
var inv
var menu
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_build_menu.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	# Весь контент сразу: эры проверяет progression_test
	main.get_node("Progression").open_all = true
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func clear_inventory() -> void:
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))

func key(code: int) -> void:
	for is_pressed in [true, false]:
		var event := InputEventKey.new()
		event.pressed = is_pressed
		event.keycode = code
		event.physical_keycode = code
		Input.parse_input_event(event)
		await frames(2)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	inv = gm.player.inventory
	menu = main.get_node("UI/BuildMenu")
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	clear_inventory()

	print("== Данные")
	var categorized: int = 0
	for item in db.items:
		var data: Dictionary = db.items[item]
		if not data.has("Category"):
			continue
		categorized += 1
		var known: bool = false
		for category in db.build_categories:
			known = known or category[0] == data["Category"]
		var cost: Dictionary = db.get_build_cost(item)
		var cost_ok: bool = not cost.is_empty()
		for ingredient in cost:
			cost_ok = cost_ok and db.items.has(ingredient) and not db.items[ingredient].has("Category") and cost[ingredient] > 0
		if not known or not cost_ok:
			check(false, "%s: вкладка %s, цена %s" % [item, data["Category"], cost])
	check(categorized >= 20, "у построек есть вкладки и цена в материалах (без других построек): %d" % categorized)
	check(db.get_build_cost("Conveyor Belt") == {"Iron Ingot": 1}, "лента — 1 железный слиток за штуку")
	check(db.get_build_cost("Stone Furnace") == {"Stone": 12}, "печь — 12 камня")
	check(db.get_build_cost("Sapling").is_empty(), "саженец не покупается")
	# Постройки — только из меню построек: ни один рецепт (ассемблер, верстак, печи) их не делает
	var building_recipes: Array = db.craftings.keys().filter(func(recipe: String) -> bool:
		var result: String = db.get_recipe_result(recipe)
		return result != "" and db.items.get(result, {}).get("Type", "") == "Building")
	check(building_recipes.is_empty(), "рецептов построек нет: %s" % [building_recipes])
	var ingredient_buildings: Array = db.craftings.keys().filter(func(recipe: String) -> bool:
		return db.craftings[recipe]["Ingredients"].keys().any(func(item: String) -> bool: return db.items.get(item, {}).get("Type", "") == "Building"))
	check(ingredient_buildings.is_empty(), "и постройки не идут в рецепты: %s" % [ingredient_buildings])
	var assembler_items: Array = db.craftings.keys().filter(func(recipe: String) -> bool: return db.craftings[recipe]["Station"] == "Hand").map(func(recipe: String) -> String: return db.get_recipe_result(recipe))
	check(not assembler_items.is_empty() and assembler_items.all(func(item: String) -> bool: return db.items[item]["Type"] in ["Component", "Material", "Disk", "Equipment"]), "ассемблер делает только детали: %s" % [assembler_items])

	print("== Вкладки и карточки")
	await frames(2)
	check(not menu.is_open(), "сначала видны только вкладки")
	menu.toggle(1)
	await frames(2)
	check(menu.is_open() and menu.cards.has("Conveyor Belt") and menu.cards.has("Robot Arm"), "вкладка Logistics: лента и рука")
	check(not menu.can_afford("Conveyor Belt"), "пустой карман — на ленту не хватает")
	bus.add_item_to_inventory.emit("Iron Ingot", 3)
	menu._update_costs()
	check(menu.can_afford("Conveyor Belt"), "3 слитка — на ленту хватает")
	menu.toggle(1)
	check(not menu.is_open(), "повторный щелчок закрывает вкладку")

	print("== Цифры, Esc, трей над вкладкой")
	await key(KEY_2)
	check(menu.active == 1, "2 открыл вторую вкладку")
	var tab: Control = menu.tab_looks[1]["Tab"]
	check(absf(menu.tray.position.x + menu.tray.size.x / 2.0 - (tab.position.x + tab.size.x / 2.0)) < 1.0 and menu.tray.position.y + menu.tray.size.y < tab.position.y, "трей средней вкладки — над ней, по центру")
	check(menu.tray.size.y <= 60.0, "трей — одна строка иконок: %d" % menu.tray.size.y)
	await key(KEY_1)
	tab = menu.tab_looks[0]["Tab"]
	check(menu.active == 0 and absf(menu.tray.position.x - tab.position.x) < 1.0, "у первой вкладки — по левому краю")
	var last: int = db.build_categories.size() - 1
	await key(KEY_1 + last)
	tab = menu.tab_looks[last]["Tab"]
	check(menu.active == last and absf(menu.tray.position.x + menu.tray.size.x - (tab.position.x + tab.size.x)) < 1.0, "у последней — по правому")
	var theme_icons: bool = true
	for look in menu.tab_looks.values():
		var icon: TextureRect = look["Face"].get_child(0)
		theme_icons = theme_icons and icon.texture.get_size() == Vector2(9, 9)
	check(theme_icons, "на вкладках — белые значки тем, а не иконки построек")
	await key(KEY_2)
	await key(KEY_4)
	check(menu.active == 3, "4 переключил на четвёртую")
	await key(KEY_4)
	check(not menu.is_open(), "та же цифра закрыла")
	await key(KEY_B)
	check(not menu.is_open(), "B больше ничего не делает")
	await key(KEY_2)
	menu.select("Conveyor Belt")
	await key(KEY_ESCAPE)
	check(b.build_item == "" and menu.is_open(), "первый Esc отменил стройку, трей открыт")
	await key(KEY_ESCAPE)
	check(not menu.is_open() and not main.get_node("UI/PauseMenu").visible, "второй Esc закрыл трей, меню паузы не открылось")

	print("== Стройка за материалы")
	menu.toggle(1)
	menu.select("Conveyor Belt")
	check(b.build_item == "Conveyor Belt" and menu.is_open() and menu.cards["Conveyor Belt"]["Corners"].visible, "иконка включила стройку, трей открыт, лента в уголках")
	check(b.can_place("Conveyor Belt", Vector2i(34, 26)), "лента ставится")
	b.place("Conveyor Belt", Vector2i(34, 26))
	b.place("Conveyor Belt", Vector2i(35, 26))
	check(inv.get_amount("Iron Ingot") == 1 and inv.get_amount("Conveyor Belt") == 0, "две ленты — два слитка, предметов-лент нет")
	b.place("Conveyor Belt", Vector2i(36, 26))
	check(inv.get_amount("Iron Ingot") == 0 and b.build_item == "", "слитки кончились — стройка выключилась")
	check(not b.can_place("Conveyor Belt", Vector2i(37, 26)), "без материалов не ставится")
	b.dismantle(Vector2i(36, 26))
	check(inv.get_amount("Iron Ingot") == 1 and inv.get_amount("Conveyor Belt") == 0, "разборка вернула слиток")

	print("== Отклик мира: постройка приземляется, разборка хлопает")
	var fx = main.get_node("WorldFx")
	bus.add_item_to_inventory.emit("Stone", 12)
	b.place("Stone Furnace", Vector2i(40, 30))
	var placed = b.get_building(Vector2i(40, 30))
	var sprite: Node2D = placed.get_node("Sprite2D")
	check(not fx.particles.is_empty() and sprite.scale != Vector2.ONE, "печь сплющилась, у основания пыль: %d пылинок" % fx.particles.size())
	await create_timer(0.6).timeout
	check(sprite.scale.is_equal_approx(Vector2.ONE) and fx.particles.is_empty(), "через полсекунды печь как была, пыль осела")
	b.dismantle(Vector2i(40, 30))
	check(fx.particles.size() >= 10, "разборка — облачко: %d" % fx.particles.size())
	clear_inventory()

	print("== Старые предметы-постройки")
	clear_inventory()
	bus.add_item_to_inventory.emit("Stone Furnace", 1)
	bus.add_item_to_inventory.emit("Stone", 30)
	check(b.can_pay("Stone Furnace"), "печь из кармана можно поставить")
	b.place("Stone Furnace", Vector2i(30, 30))
	check(inv.get_amount("Stone Furnace") == 0 and inv.get_amount("Stone") == 30, "сначала тратится предмет-печь, камень цел")
	b.dismantle(Vector2i(30, 30))
	check(inv.get_amount("Stone Furnace") == 0 and inv.get_amount("Stone") == 42, "разборка возвращает камень, а не печь")
	bus.add_item_to_inventory.emit("Sapling", 1)
	check(b.can_pay("Sapling"), "саженец ставится из кармана")

	print("== Рецепты")
	var has_buildings: bool = false
	for recipe in db.craftings:
		has_buildings = has_buildings or db.items.get(db.get_recipe_result(recipe), {}).has("Category")
	check(not has_buildings, "ни один рецепт не делает постройку из меню")

	print("FAILURES: ", failures)
	quit(failures)
