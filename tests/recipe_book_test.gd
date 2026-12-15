extends SceneTree

# Книга рецептов (UI/RecipeBook): разделы, поиск (сначала названия от сырья к деталям, потом то, что
# делается из найденного), страницы и вкладки, история, крафт руками из книги, страница постройки,
# закреплённый рецепт, фильтр «можно сделать сейчас»; окно машины закрывает книгу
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
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func group_items(title_start: String) -> Array:
	for group in book._get_list_groups():
		if group[0].begins_with(title_start):
			return group[1]
	return []

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	inv = gm.player.inventory
	book = main.get_node("UI/RecipeBook")
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))

	print("== Открыть и разделы")
	book.open()
	await frames(2)
	check(book.is_open and book.list_panel != null and book.page_panel != null, "книга открылась: список и страница")
	check(book.item != "" and book._get_section_index(book.item) == 0, "сначала открыт первый материал: %s" % book.item)
	var groups: Array = book._get_list_groups()
	check(groups.size() == book.SECTIONS.size() and groups[0][0] == "Materials" and groups[2][0] == "Machines", "разделы: Materials, Parts, Machines, Equipment")
	check(group_items("Machines").has("Stone Furnace") and group_items("Materials").has("Raw Copper"), "печь в Machines, медная руда в Materials")
	check(not group_items("Materials").any(func(name: String) -> bool: return name.contains("#")), "диски с содержимым (#) в списке не видны")

	var view_buttons: Array = book.list_panel.get_children().filter(func(child: Node) -> bool: return child is Panel and child.size == Vector2(32, 24))
	check(view_buttons.size() == 2 and view_buttons.all(func(button: Panel) -> bool: return not button.get_signal_connection_list("gui_input").is_empty()), "обе кнопки вида (список, сетка) нажимаются")
	book._set_grid(true)
	check(book.is_grid and book.list_scroll.get_child(0).get_children().any(func(child: Node) -> bool: return child is GridContainer), "сетка включается")
	book._set_grid(false)

	print("== Поиск")
	book._on_search_changed("copper")
	var named: Array = group_items("Name")
	check(named.size() >= 4 and named.find("Raw Copper") < named.find("Copper Ingot") and named.find("Copper Ingot") < named.find("Copper Wire"), "сначала сырьё, потом слиток, потом провод: %s" % str(named))
	var made_from: Array = group_items("Made from")
	check(not made_from.has("Bronze Ingot") and made_from.has("Electric Drill") and made_from.has("Circuit") and not made_from.has("Copper Wire"), "дальше то, что делается из меди: %s" % str(made_from))
	book._on_search_changed("copper wire")
	check(group_items("Name")[0] == "Copper Wire", "точное совпадение — первым")
	book._on_search_changed("")

	print("== Страницы, вкладки и история")
	book.open("Stone Furnace")
	var tabs: Array = book._get_tabs()
	check(tabs[0][0] == book.RECIPES and tabs[0][1] >= 5, "у печи первая вкладка — её рецепты: %s" % str(tabs))
	check(book.tab == book.RECIPES and book.selected_recipe != "", "открыта вкладка рецептов, рецепт выбран")
	book.open_item("Copper Ingot")
	check(book.item == "Copper Ingot" and book.history.size() == 1, "переход на слиток запомнил печь")
	book.open_item("Copper Wire")
	book.go_back()
	check(book.item == "Copper Ingot", "Back вернул на слиток")
	book.go_back()
	check(book.item == "Stone Furnace" and book.history.is_empty(), "и на печь")
	var cells_before: int = book.list_cells.size()
	book.open_item("Stone")
	var selected: Array = book.list_cells.filter(func(cell: Dictionary) -> bool: return cell["Frame"].visible)
	check(selected.size() == 1 and selected[0]["Entry"] == "Stone" and book.list_cells.size() == cells_before, "рамка выбора переехала на камень без перестройки списка")
	var stone_cell: Control = selected[0]["Control"]
	stone_cell.mouse_entered.emit()
	await process_frame
	check(stone_cell.get_children().any(func(child: Node) -> bool: return child is Panel and child.visible and child != selected[0]["Frame"] and child.get_index() > 0), "наведение — тонкая рамка")
	stone_cell.mouse_exited.emit()
	book.go_back()
	book.open("Raw Copper")
	var copper_sources: Array = book._get_sources("Raw Copper")
	check(copper_sources.size() == 2 and copper_sources[0][1] == "Mine Copper Deposit" and copper_sources[1][0] == "Electric Drill", "медь из залежи: кирка и бур")
	book.open("Electric Drill")
	check(book.tab == book.MADE_BY and book._get_recipes_making("Electric Drill").is_empty(), "бур — из меню построек, ручного рецепта нет")

	print("== Ручного крафта нет: где делается")
	book.open("Copper Wire")
	var making: Array = book._get_recipes_making("Copper Wire")
	check(making == ["Copper Wire"] and book._get_station_recipes("Assembler").has("Copper Wire"), "провод делает сборщик: %s" % str(making))
	var labels: Array = []
	for child in book.actions.get_children():
		if child is Label:
			labels.append(child.text)
		for grandchild in child.get_children():
			if grandchild is Label:
				labels.append(grandchild.text)
	check(not labels.has("Craft") and labels.any(func(text: String) -> bool: return text.begins_with("Made in")), "кнопки Craft нет, написано, где делается: %s" % str(labels))

	print("== Можно сделать сейчас")
	bus.add_item_to_inventory.emit("Copper Ingot", 3)
	book._toggle_craftable()
	check(book.only_craftable and group_items("Parts").has("Copper Wire") and not group_items("Parts").has("Motor"), "есть медь: провод в фильтре, мотора нет")
	book._toggle_craftable()

	print("== Закрепить")
	book.open("Copper Wire")
	book._toggle_pin()
	book._build_pin()
	check(book.pinned == book.selected_recipe and book.pinned != "" and book.pin_panel != null, "рецепт закреплён плашкой: %s" % book.pinned)
	book.close()
	book._build_pin()
	check(not book.is_open and book.pin_panel != null, "книга закрыта, плашка осталась")
	book.open("Copper Wire")
	book._toggle_pin()
	book._build_pin()
	check(book.pinned == "" and book.pin_panel == null, "открепили")

	print("== Окно машины закрывает книгу")
	book.open()
	bus.station_opened.emit(null)
	check(not book.is_open, "station_opened закрыл книгу")

	print("FAILURES: ", failures)
	quit(failures)
