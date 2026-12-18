extends SceneTree

# Проверяем реальный маршрут по формулам, синтетические события остаются в игре.
var main: Node
var gm
var bus
var db
var inv
var book
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_recipe_book.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	# Весь контент сразу: эры проверяет progression_test
	main.get_node("Progression").open_all = true
	main.get_node("Game/World").use_generated_map = false
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.size = Vector2i(1280, 720)
	root.add_child(main)
	create_timer(30).timeout.connect(func() -> void: quit(1))
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func click(target: Control) -> void:
	var pos := target.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)
	await frames(5)

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
	await frames(4)

func link(target: String) -> Control:
	for button in book.recipes.find_children("*", "Button", true, false):
		if button.get_meta("item", "") == target:
			return button
	return null

func query(text: String) -> void:
	book.search_field.text = text
	book.search_field.text_changed.emit(text)
	await frames(4)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	inv = gm.player.inventory
	book = main.get_node("UI/RecipeBook")
	gm.settings.menu_language = "ru"
	await key(KEY_C)
	check(book.is_open and not book.energy and not main.has_node("UI/Statistics"), "C открывает единственную книгу")
	check(book.panel.size.x <= 1024 and book.panel.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 1, "панель по центру %s / %s" % [book.panel.get_global_rect(), root.get_visible_rect()])
	check(book.rows.has("Raw Iron") and not book.rows.has("Processor"), "материалы")
	await click(book.categories.get_child(1))
	check(book.rows.has("Processor") and not book.rows.has("Electric Drill"), "детали")
	await click(book.categories.get_child(2))
	check(book.rows.has("Advanced Warehouse") and not book.rows.has("Network Core"), "механизмы")
	await query("Conveyor Belt")
	await click(book.rows["Conveyor Belt"])
	check(book.metrics.get_child(0).text == "Построено на карте: 0 шт.", "нет лент на новой карте")
	bus.add_item_to_inventory.emit("Iron Ingot", 12)
	for x in 12:
		gm.buildings.place("Conveyor Belt", Vector2i(12 + x, 20))
	book._refresh(false)
	check(book.metrics.get_child_count() == 1 and book.metrics.get_child(0).text == "Построено на карте: 12 шт.", "поиск → ленты без придуманного статуса")
	check(book.recipes.get_child_count() == 0 and not book.machine_list.visible and not book.cost_counts.is_empty(), "цена без координат")
	await click(book.navigation.get_child(0))
	await click(book.search_field)
	await query("пУсТаЯ плАта")
	check(book.rows.keys() == ["Blank Board"], "поиск по всем категориям и регистрам")
	await click(book.rows["Blank Board"])
	check(book.item == "Blank Board", "поиск → плата")
	await click(book.direction_buttons[1])
	check(book.reverse and link("Circuit") != null and link("Advanced Warehouse") == null, "плата только в рецептах")
	for row in book.recipes.get_children():
		var recipe: String = row.get_meta("recipe", "")
		check(db.craftings.has(recipe) and db.craftings[recipe].Ingredients.has("Blank Board") and db.get_build_cost(db.get_recipe_result(recipe)).is_empty(), "производственное применение " + recipe)
	await click(link("Circuit"))
	check(not book.reverse and book.item == "Circuit" and book.recipes.get_child_count() == 3, "все три способа схемы")
	await click(book.direction_buttons[1])
	await click(link("Processor"))
	check(book.item == "Processor" and book.history[-1][0] == "Circuit" and book.history[-2][0] == "Blank Board", "цепочка карточек")
	await click(book.navigation.get_child(0))
	check(book.item == "Circuit" and book.reverse, "назад возвращает применение")
	await click(book.navigation.get_child(0))
	check(book.item == "Blank Board" and book.reverse and book.search_field.text != "", "назад возвращает запрос")
	await query("advanced warehouse")
	await click(book.rows["Advanced Warehouse"])
	check(book.item == "Advanced Warehouse" and not book.chart.visible and book.cost_counts.size() == db.get_build_cost(book.item).size(), "цена склада отдельно от статистики")
	var count: Label = book.cost_counts.keys()[0]
	var part: String = book.cost_counts[count]
	var before := count.text
	bus.add_item_to_inventory.emit(part, 1)
	check(before != count.text and inv.get_amount("Advanced Warehouse") == 0, "живое количество материалов, без предмета здания")
	await click(count)
	check(book.item == part, "материал из цены открывает карточку")
	book.open("Raw Copper")
	await frames(4)
	check(link("Electric Drill") != null, "бур в источниках руды")
	book.open("Electric Furnace")
	await frames(4)
	check(link("Raw Iron") != null and link("Steel Ingot") == null, "правильные рецепты электропечи")
	book.open("Steel Ingot")
	book.open_item("Iron Ingot")
	book.open_item("Raw Iron")
	await frames(4)
	await click(book.navigation.get_child(1))
	check(book.item == "Steel Ingot" and book.history.is_empty(), "прыжок через две крошки")
	await click(book.tab_buttons[1])
	check(book.energy and book.item == "", "энергосеть")
	await click(book.tab_buttons[0])
	check(not book.energy and book.item == "Steel Ingot", "возврат во вкладку")
	bus.engineer_item_requested.emit("Coal")
	await frames(4)
	check(book.item == "Coal", "переход из станка")
	bus.station_opened.emit(null)
	check(not book.is_open, "станок закрывает книгу")
	await key(KEY_C)
	await key(KEY_C)
	check(not book.is_open, "C переключает книгу")
	print("FAILURES: ", failures)
	quit(failures)
