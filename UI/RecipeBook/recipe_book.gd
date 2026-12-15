extends Control

# Книга рецептов (C), как JEI. Справа — все предметы списком (иконка + название) или сеткой, по разделам
# из Type предметов; поиск по названию, затем то, что делается из найденного; фильтр «можно сделать сейчас».
# Слева — страница предмета: откуда берётся и где делается, куда идёт, а у машины — всё, что она делает.
# Щелчок по иконке открывает её страницу, Back возвращает. Ручного крафта нет (всё делают машины).
# Pin закрепляет рецепт плашкой слева вверху

const SECTIONS: Array = [["Materials", ["Material"]], ["Parts", ["Component", "Disk"]], ["Machines", ["Building"]], ["Equipment", ["Equipment"]]]
const LIST_WIDTH: float = 300.0
const PAGE_WIDTH: float = 540.0
const MADE_BY: String = "Made by"
const USED_IN: String = "Used in"
const RECIPES: String = "Recipes"
const REFRESH_TIME: float = 0.5

var logic: CraftingLogic = CraftingLogic.new()
var is_open: bool = false
# Открытая страница и вкладка; история — откуда пришли: [предмет, вкладка]
var item: String = ""
var tab: String = MADE_BY
var history: Array = []
var selected_recipe: String = ""
var search: String = ""
var is_grid: bool = false
var only_craftable: bool = false
var collapsed: Dictionary = {}
var pinned: String = ""
var refresh_timer: float = 0.0

var list_panel: Panel = null
var list_scroll: ScrollContainer = null
var search_field: LineEdit = null
var hover_label: Label = null
# Ячейки списка предметов: {Entry, Control, Frame (оранжевая рамка выбора), Fill и Label — у строк}
var list_cells: Array[Dictionary] = []
var page_panel: Panel = null
var page_body: Control = null
var actions: Control = null
var pin_panel: Panel = null

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	EventBus.station_opened.connect(_on_station_opened)
	resized.connect(_on_resized)

func _on_station_opened(_machine: Node) -> void:
	close()

func _on_resized() -> void:
	if is_open:
		_build()

func _input(event: InputEvent) -> void:
	if search_field and search_field.has_focus():
		if event.is_action_pressed("ui_cancel"):
			search_field.release_focus()
			get_viewport().set_input_as_handled()
		return
	if GameManager.is_typing():
		return
	if event.is_action_pressed("crafting_menu"):
		if is_open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	refresh_timer += delta
	if refresh_timer < REFRESH_TIME:
		return
	refresh_timer = 0.0
	if is_open:
		_build_actions()
	_build_pin()

func open(start_item: String = "") -> void:
	for panel_name in ["storage_panel", "beacon_panel", "network_panel", "robot_arm_panel", "disk_workbench_panel", "station_window", "network_io_panel"]:
		var panel: Variant = GameManager.get(panel_name)
		if panel and panel.has_method("close"):
			panel.close()
	is_open = true
	logic.machine = null
	if start_item != "":
		history.clear()
		_show(start_item, "")
	elif item == "":
		for candidate in Database.items:
			if _get_section_index(candidate) == 0:
				_show(candidate, "")
				break
	_build()

func close() -> void:
	is_open = false
	if search_field:
		search_field.release_focus()
	_build()

# Открыть страницу предмета, запомнив текущую
func open_item(next_item: String, next_tab: String = "") -> void:
	if next_item == item and next_tab == "":
		return
	if item != "":
		history.append([item, tab])
	_show(next_item, next_tab)
	_build_page()
	_update_list_selection()

func go_back() -> void:
	if history.is_empty():
		return
	var view: Array = history.pop_back()
	_show(view[0], view[1])
	_build_page()
	_update_list_selection()

func _show(next_item: String, next_tab: String) -> void:
	item = next_item
	var tabs: Array = _get_tabs()
	tab = next_tab if next_tab != "" else tabs[0][0]
	selected_recipe = ""

# ---------- данные ----------

func _get_section_index(of_item: String) -> int:
	var type: String = Database.items.get(of_item, {}).get("Type", "")
	for index in SECTIONS.size():
		if SECTIONS[index][1].has(type):
			return index
	return SECTIONS.size()

func _get_section_items(index: int) -> Array[String]:
	var result: Array[String] = []
	for candidate in Database.items:
		if candidate.contains("#") or _get_section_index(candidate) != index or not Database.is_item_open(candidate):
			continue
		if only_craftable and not _can_make(candidate):
			continue
		result.append(candidate)
	return result

# Можно сделать сейчас: на рецепт хватает сырья в кармане или на постройку — материалов
func _can_make(target: String) -> bool:
	if Database.items[target].has("Category"):
		return GameManager.buildings != null and GameManager.buildings.can_pay(target)
	for recipe in _get_recipes_making(target):
		if logic.has_available(Database.craftings[recipe]["Ingredients"], 1):
			return true
	return false

# В книге показываем только существующие станции. Старый верстак живёт в сохранениях.
func _has_station(recipe: String) -> bool:
	var station: String = CraftingLogic.get_station_name(Database.craftings[recipe]["Station"])
	return Database.items.has(station) and Database.is_item_open(station)

func _get_recipes_making(target: String) -> Array[String]:
	var result: Array[String] = []
	# Рецепты построек с вкладкой в меню построек не крафтятся — у них своя строка «Build menu»
	if Database.items.get(target, {}).has("Category"):
		return result
	for recipe in Database.craftings:
		if Database.get_recipe_result(recipe) == target and _has_station(recipe):
			result.append(recipe)
	return result

func _get_recipes_using(target: String) -> Array[String]:
	var result: Array[String] = []
	for recipe in Database.craftings:
		var result_item: String = Database.get_recipe_result(recipe)
		if Database.craftings[recipe]["Ingredients"].has(target) and _has_station(recipe) and Database.is_item_open(result_item):
			result.append(recipe)
	return result

func _get_station_recipes(station: String) -> Array[String]:
	var result: Array[String] = []
	for recipe in Database.craftings:
		if CraftingLogic.get_station_name(Database.craftings[recipe]["Station"]) == station and Database.is_item_open(Database.get_recipe_result(recipe)):
			result.append(recipe)
	return result

func _get_buildings_using(target: String) -> Array[String]:
	var result: Array[String] = []
	for building in Database.items:
		if Database.items[building].has("Category") and Database.get_build_cost(building).has(target) and Database.is_item_open(building):
			result.append(building)
	return result

# Отдельные камни и деревья ломаются. Залежь можно копать киркой или буром.
func _get_sources(target: String) -> Array:
	var result: Array = []
	for object in Database.objects:
		if object != "Rock" and Database.get_boulder_deposit(object) != "":
			continue
		var data: Dictionary = Database.objects[object]
		if data["Drop"] == target or data.get("Bonus_Drop", "") == target:
			result.append([target, "Break %s" % object, "LMB, by hand"])
	for deposit in Database.deposits:
		if Database.deposits[deposit]["Drop"] == target:
			result.append([target, "Mine %s" % deposit, "Hold LMB"])
			result.append(["Electric Drill", "Electric Drill on %s" % deposit, "Unlimited"])
	return result

# Вкладки страницы: [название, сколько строк]
func _get_tabs() -> Array:
	var tabs: Array = []
	var station_recipes: int = _get_station_recipes(item).size()
	if station_recipes > 0:
		tabs.append([RECIPES, station_recipes])
	var made: int = _get_recipes_making(item).size() + _get_sources(item).size() + (1 if Database.items.get(item, {}).has("Category") else 0)
	tabs.append([MADE_BY, made])
	tabs.append([USED_IN, _get_recipes_using(item).size() + _get_buildings_using(item).size()])
	return tabs

# Строки списка: [заголовок, предметы, раздел-индекс или -1]. С поиском — сначала совпадения по названию
# от сырья к деталям (точное, начало, вхождение), потом то, что делается из найденного
func _get_list_groups() -> Array:
	var groups: Array = []
	var query: String = search.strip_edges().to_lower()
	if query == "":
		for index in SECTIONS.size():
			groups.append([SECTIONS[index][0], _get_section_items(index), index])
		return groups
	var named: Array[String] = []
	for candidate in Database.items:
		if not candidate.contains("#") and Database.is_item_open(candidate) and candidate.to_lower().contains(query) and (not only_craftable or _can_make(candidate)):
			named.append(candidate)
	# Внутри раздела — точное совпадение первым, дальше по порядку Database: сырьё раньше слитков и деталей
	var order: Array = Database.items.keys()
	named.sort_custom(func(a: String, b: String) -> bool:
		var section_a: int = _get_section_index(a)
		var section_b: int = _get_section_index(b)
		if section_a != section_b:
			return section_a < section_b
		var exact_a: bool = a.to_lower() == query
		var exact_b: bool = b.to_lower() == query
		if exact_a != exact_b:
			return exact_a
		return order.find(a) < order.find(b))
	var made_from: Array[String] = []
	for found in named:
		for recipe in _get_recipes_using(found):
			var result_item: String = Database.get_recipe_result(recipe)
			if result_item != "" and not named.has(result_item) and not made_from.has(result_item):
				made_from.append(result_item)
		for building in _get_buildings_using(found):
			if not named.has(building) and not made_from.has(building):
				made_from.append(building)
	if only_craftable:
		made_from = made_from.filter(func(candidate: String) -> bool: return _can_make(candidate))
	made_from.sort_custom(func(a: String, b: String) -> bool: return _get_section_index(a) < _get_section_index(b))
	groups.append(["Name: " + query, named, -1])
	groups.append(["Made from " + query, made_from, -1])
	return groups

func _get_amount_in_pocket(target: String) -> int:
	if GameManager.player == null or GameManager.player.inventory == null:
		return 0
	return GameManager.player.inventory.get_amount(target)

# ---------- вид ----------

func _build() -> void:
	var had_focus: bool = search_field != null and search_field.has_focus()
	for child in get_children():
		if child != pin_panel:
			child.queue_free()
	list_panel = null
	page_panel = null
	page_body = null
	actions = null
	search_field = null
	if not is_open:
		return
	var height: float = size.y - 40.0 - 64.0
	var list_rect: Rect2 = Rect2(size.x - LIST_WIDTH - 10.0, 40.0, LIST_WIDTH, height)
	_build_list_panel(list_rect)
	page_panel = UiStyle.make_window(self, Rect2(list_rect.position.x - PAGE_WIDTH - 10.0, 40.0, PAGE_WIDTH, height))
	_build_page()
	if had_focus:
		search_field.grab_focus()

func _build_list_panel(rect: Rect2) -> void:
	list_panel = UiStyle.make_window(self, rect)
	_fill(list_panel, Rect2(2, 2, rect.size.x - 4, 34), UiStyle.NAVY_2)
	UiStyle.make_divider(list_panel, Rect2(2, 36, rect.size.x - 4, 1))
	UiStyle.make_window_title(list_panel, "Recipe book", Vector2(10, 3))
	# Переключатель вида: список / сетка
	var list_button: Panel = _button(list_panel, Rect2(rect.size.x - 74, 6, 32, 24), "", true, func() -> void: _set_grid(false), not is_grid)
	for row in 3:
		_fill(list_button, Rect2(7, 6 + row * 5, 3, 2), UiStyle.WHITE)
		_fill(list_button, Rect2(12, 6 + row * 5, 13, 2), UiStyle.WHITE)
	var grid_button: Panel = _button(list_panel, Rect2(rect.size.x - 38, 6, 32, 24), "", true, func() -> void: _set_grid(true), is_grid)
	for column in 2:
		for row in 2:
			_fill(grid_button, Rect2(9 + column * 8, 5 + row * 8, 6, 6), UiStyle.WHITE if is_grid else UiStyle.LIGHT)
	# Поиск и фильтр
	UiStyle.make_magnifier(list_panel, Vector2(8, 46), UiStyle.LIGHT)
	search_field = UiStyle.make_search_field(list_panel, Rect2(32, 42, rect.size.x - 40, 26), "Search: name, part, machine")
	search_field.text = search
	search_field.text_changed.connect(_on_search_changed)
	search_field.caret_column = search.length()
	var check: Panel = UiStyle.make_panel(list_panel, Rect2(8, 74, 14, 14), UiStyle.ORANGE if only_craftable else UiStyle.NAVY_0, UiStyle.NAVY_2)
	check.gui_input.connect(_on_click.bind(_toggle_craftable))
	var check_label: Label = UiStyle.make_label(list_panel, "Can make now", Vector2(28, 73), UiStyle.LIGHT)
	check_label.mouse_filter = Control.MOUSE_FILTER_STOP
	check_label.gui_input.connect(_on_click.bind(_toggle_craftable))
	# Строки
	list_cells.clear()
	list_scroll = ScrollContainer.new()
	list_scroll.position = Vector2(6, 96)
	list_scroll.size = Vector2(rect.size.x - 12, rect.size.y - 96 - 26)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(list_scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	column.custom_minimum_size = Vector2(list_scroll.size.x - 10, 0)
	list_scroll.add_child(column)
	for group in _get_list_groups():
		_add_list_group(column, group)
	hover_label = UiStyle.make_label(list_panel, "", Vector2(10, rect.size.y - 22), UiStyle.LIGHT)

func _add_list_group(column: VBoxContainer, group: Array) -> void:
	var title: String = group[0]
	var items: Array = group[1]
	var section: int = group[2]
	var is_collapsed: bool = section >= 0 and collapsed.get(section, false)
	var header: Control = Control.new()
	header.custom_minimum_size = Vector2(column.custom_minimum_size.x, 22)
	column.add_child(header)
	_fill(header, Rect2(0, 0, column.custom_minimum_size.x, 22), UiStyle.NAVY_2)
	UiStyle.make_label(header, (">  " if is_collapsed else "v  ") + title, Vector2(4, 3), UiStyle.WHITE)
	var count: Label = UiStyle.make_label(header, str(items.size()), Vector2(column.custom_minimum_size.x - 54, 3), UiStyle.STEEL)
	count.size = Vector2(50, 16)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if section >= 0:
		header.gui_input.connect(_on_click.bind(_toggle_section.bind(section)))
	if is_collapsed:
		return
	if is_grid:
		var grid: GridContainer = GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		column.add_child(grid)
		for entry in items:
			var cell: Panel = UiStyle.make_panel(grid, Rect2(0, 0, 46, 46), UiStyle.NAVY_2, UiStyle.NAVY_3)
			cell.custom_minimum_size = Vector2(46, 46)
			UiStyle.make_icon(cell, entry, Rect2(7, 7, 32, 32))
			_connect_item(cell, entry, {Entry = entry, Control = cell, Frame = UiStyle.make_frame(cell, Rect2(-1, -1, 48, 48))})
		return
	for entry in items:
		var row: Control = Control.new()
		row.custom_minimum_size = Vector2(column.custom_minimum_size.x, 26)
		column.add_child(row)
		var fill: ColorRect = _fill(row, Rect2(0, 0, row.custom_minimum_size.x, 26), UiStyle.NAVY_3)
		UiStyle.make_icon(row, entry, Rect2(6, 1, 24, 24))
		var name_label: Label = UiStyle.make_label(row, entry, Vector2(36, 5), UiStyle.LIGHT)
		name_label.size = Vector2(row.custom_minimum_size.x - 90, 16)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var have: int = _get_amount_in_pocket(entry)
		if have > 0:
			var have_label: Label = UiStyle.make_label(row, str(have), Vector2(row.custom_minimum_size.x - 60, 5), UiStyle.STEEL)
			have_label.size = Vector2(54, 16)
			have_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var frame: Panel = UiStyle.make_frame(row, Rect2(0, 0, row.custom_minimum_size.x, 26), UiStyle.ORANGE, 1)
		_connect_item(row, entry, {Entry = entry, Control = row, Frame = frame, Fill = fill, Label = name_label})

# Ячейка списка: щелчок открывает страницу, наведение подсвечивает и рисует тонкую белую рамку.
# Выбор (оранжевая рамка) переключается на месте — _update_list_selection, без перестройки списка
func _connect_item(control: Control, entry: String, cell: Dictionary) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.gui_input.connect(_on_click.bind(open_item.bind(entry, "")))
	var hover_frame: Panel = UiJuice.make_hover_frame(control, Rect2(Vector2.ZERO, control.custom_minimum_size))
	control.mouse_entered.connect(_on_item_hovered.bind(entry, control, hover_frame, true))
	control.mouse_exited.connect(_on_item_hovered.bind(entry, control, hover_frame, false))
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			UiJuice.press(control))
	list_cells.append(cell)
	_show_cell_selection(cell)

# В сетке названий нет — название предмета под курсором внизу списка
func _on_item_hovered(entry: String, control: Control, hover_frame: Panel, is_on: bool) -> void:
	hover_frame.visible = is_on
	UiJuice.hover(control, is_on)
	if hover_label and is_on:
		hover_label.text = entry

func _show_cell_selection(cell: Dictionary) -> void:
	var is_selected: bool = cell["Entry"] == item
	cell["Frame"].visible = is_selected
	if cell.has("Fill"):
		cell["Fill"].visible = is_selected
		cell["Label"].label_settings.font_color = UiStyle.WHITE if is_selected else UiStyle.LIGHT
	else:
		cell["Control"].add_theme_stylebox_override("panel", UiStyle.panel_style(UiStyle.NAVY_3 if is_selected else UiStyle.NAVY_2))

# Открыли другую страницу: оранжевая рамка переезжает на её предмет, список прокручивается к нему
func _update_list_selection() -> void:
	for cell in list_cells:
		if not is_instance_valid(cell["Control"]):
			continue
		_show_cell_selection(cell)
		if cell["Entry"] == item and list_scroll:
			list_scroll.ensure_control_visible.call_deferred(cell["Control"])

# Страница: путь, заголовок, вкладки, строки вкладки и действия внизу
func _build_page() -> void:
	if page_panel == null:
		return
	if page_body:
		page_body.queue_free()
	page_body = Control.new()
	page_body.size = page_panel.size
	page_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_panel.add_child(page_body)
	actions = null
	var page: Control = page_body
	var width: float = page_panel.size.x
	_fill(page, Rect2(2, 2, width - 4, 34), UiStyle.NAVY_2)
	UiStyle.make_divider(page, Rect2(2, 36, width - 4, 1))
	if not history.is_empty():
		_button(page, Rect2(6, 6, 64, 24), "< Back", true, go_back)
	var path: PackedStringArray = []
	for view in history.slice(maxi(history.size() - 2, 0)):
		path.append(view[0])
	path.append(item)
	var path_label: Label = UiStyle.make_label(page, ("...  >  " if history.size() > 2 else "") + "   >   ".join(path), Vector2(80, 9), UiStyle.WHITE)
	path_label.size = Vector2(width - 90, 16)
	path_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiStyle.make_icon(page, item, Rect2(12, 44, 48, 48))
	UiStyle.make_label(page, item, Vector2(70, 44), UiStyle.WHITE, true)
	var section: int = _get_section_index(item)
	var subtitle: String = SECTIONS[section][0] if section < SECTIONS.size() else ""
	if Database.items.get(item, {}).has("Category"):
		subtitle += "  -  build menu: " + _get_build_tab(item)
	UiStyle.make_label(page, subtitle, Vector2(70, 66), UiStyle.STEEL)
	var description: Label = UiStyle.make_label(page, Database.items.get(item, {}).get("Description", ""), Vector2(70, 82), UiStyle.LIGHT)
	description.size = Vector2(width - 82, 16)
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Вкладки
	var x: float = 12.0
	for entry in _get_tabs():
		var label: String = "%s  %d" % [entry[0], entry[1]]
		var tab_width: float = 24.0 + label.length() * 8.0
		var is_active: bool = entry[0] == tab
		var tab_button: Panel = _button(page, Rect2(x, 104, tab_width, 26), label, true, _set_tab.bind(entry[0]), is_active)
		if is_active:
			_fill(tab_button, Rect2(2, 0, tab_width - 4, 2), UiStyle.ORANGE)
		x += tab_width + 4.0
	# Строки вкладки
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(10, 138)
	scroll.size = Vector2(width - 20, page_panel.size.y - 138 - 84)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.custom_minimum_size = Vector2(scroll.size.x - 10, 0)
	scroll.add_child(column)
	var recipes: Array[String] = []
	if tab == RECIPES:
		recipes = _get_station_recipes(item)
	elif tab == MADE_BY:
		if Database.items.get(item, {}).has("Category"):
			_add_build_row(column, item, "Build menu: " + _get_build_tab(item))
		for source in _get_sources(item):
			_add_source_row(column, source)
		recipes = _get_recipes_making(item)
	else:
		recipes = _get_recipes_using(item)
		for building in _get_buildings_using(item):
			_add_build_row(column, building, "Builds %s" % building)
	if selected_recipe == "" and not recipes.is_empty():
		selected_recipe = recipes[0]
	for recipe in recipes:
		_add_recipe_row(column, recipe)
	if column.get_child_count() == 0:
		UiStyle.make_label(column, "Nothing here yet", Vector2.ZERO, UiStyle.STEEL)
	_build_actions()

func _add_source_row(column: VBoxContainer, source: Array) -> void:
	var row: Panel = _row_panel(column, 52, false)
	_slot(row, Vector2(4, 4), source[0], "")
	UiStyle.make_label(row, source[1], Vector2(58, 10), UiStyle.WHITE)
	UiStyle.make_label(row, source[2], Vector2(58, 28), UiStyle.LIGHT)

# Постройка за материалы: её карточка и цена
func _add_build_row(column: VBoxContainer, building: String, title: String) -> void:
	var row: Panel = _row_panel(column, 52, false)
	_slot(row, Vector2(4, 4), building, "")
	UiStyle.make_label(row, title, Vector2(58, 6), UiStyle.WHITE)
	var x: float = 58.0
	var cost: Dictionary = Database.get_build_cost(building)
	for ingredient in cost:
		var icon: TextureRect = UiStyle.make_icon(row, ingredient, Rect2(x, 26, 16, 16))
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		icon.gui_input.connect(_on_click.bind(open_item.bind(ingredient, "")))
		var enough: bool = logic.get_available(ingredient) >= cost[ingredient]
		UiStyle.make_label(row, str(cost[ingredient]), Vector2(x + 18, 26), UiStyle.WHITE if enough else UiStyle.RED)
		x += 50.0

# Рецепт строкой: сырьё -> результат, время и станция. Щелчок по иконке — её страница, по строке — выбор
func _add_recipe_row(column: VBoxContainer, recipe: String) -> void:
	var row: Panel = _row_panel(column, 52, recipe == selected_recipe)
	row.gui_input.connect(_on_click.bind(_select_recipe.bind(recipe)))
	_add_hover(row)
	var x: float = 4.0
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	for ingredient in ingredients:
		_slot(row, Vector2(x, 4), ingredient, str(ingredients[ingredient]))
		x += 48.0
	for dot in 3:
		_fill(row, Rect2(x + 2 + dot * 5, 24, 3, 3), UiStyle.STEEL)
	_fill(row, Rect2(x + 17, 22, 10, 7), UiStyle.STEEL)
	_fill(row, Rect2(x + 27, 19, 3, 13), UiStyle.STEEL)
	_fill(row, Rect2(x + 30, 22, 3, 7), UiStyle.STEEL)
	var result: String = Database.get_recipe_result(recipe)
	if result != "":
		_slot(row, Vector2(x + 40, 4), result, str(Database.get_recipe_amount(recipe)))
	var station: String = Database.craftings[recipe]["Station"]
	var data: Dictionary = Database.craftings[recipe]
	var time_text: String = ("%s W for %s s" % [data["Power"], String.num(data["Time"])]) if data.has("Power") else "%s s" % String.num(data.get("Time", 1.0))
	var name_label: Label = UiStyle.make_label(row, Database.get_recipe_name(recipe), Vector2(x + 92, 8), UiStyle.WHITE)
	name_label.size = Vector2(row.size.x - x - 100, 16)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var where: String = CraftingLogic.get_station_name(station)
	UiStyle.make_label(row, "%s   %s" % [time_text, where], Vector2(x + 92, 27), UiStyle.LIGHT)

# Действия внизу страницы: где делается рецепт и Pin
func _build_actions() -> void:
	if page_panel == null:
		return
	if actions:
		actions.queue_free()
	actions = Control.new()
	actions.position = Vector2(10, page_panel.size.y - 80)
	actions.size = Vector2(page_panel.size.x - 20, 74)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_body.add_child(actions)
	_fill(actions, Rect2(0, 0, actions.size.x, 1), UiStyle.NAVY_3)
	if selected_recipe == "":
		UiStyle.make_label(actions, "Pick a recipe to pin it", Vector2(2, 10), UiStyle.STEEL)
		return
	# Ручного крафта нет: делается всё в машинах, отсюда — только закрепление
	var station: String = CraftingLogic.get_station_name(Database.craftings[selected_recipe]["Station"])
	UiStyle.make_label(actions, "Made in %s" % station, Vector2(2, 8), UiStyle.LIGHT)
	_button(actions, Rect2(0, 34, 90, 30), "Unpin" if pinned == selected_recipe else "Pin", true, _toggle_pin)

# Закреплённый рецепт слева вверху: что нужно и сколько уже есть в кармане
func _build_pin() -> void:
	if pin_panel:
		pin_panel.queue_free()
		pin_panel = null
	if pinned == "" or not Database.craftings.has(pinned):
		return
	var ingredients: Dictionary = Database.craftings[pinned]["Ingredients"]
	pin_panel = UiStyle.make_panel(self, Rect2(10, 40, 208, 50 + ingredients.size() * 20))
	pin_panel.gui_input.connect(_on_click.bind(open.bind(Database.get_recipe_result(pinned))))
	UiStyle.make_label(pin_panel, "Pinned", Vector2(8, 3), UiStyle.STEEL)
	var result: String = Database.get_recipe_result(pinned)
	UiStyle.make_icon(pin_panel, result if result != "" else ingredients.keys()[0], Rect2(8, 20, 24, 24))
	UiStyle.make_label(pin_panel, Database.get_recipe_title(pinned), Vector2(38, 24), UiStyle.WHITE)
	var y: float = 48.0
	for ingredient in ingredients:
		var have: int = logic.get_available(ingredient)
		UiStyle.make_icon(pin_panel, ingredient, Rect2(10, y, 16, 16))
		var name_label: Label = UiStyle.make_label(pin_panel, ingredient, Vector2(30, y), UiStyle.LIGHT)
		name_label.size = Vector2(110, 16)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var count: Label = UiStyle.make_label(pin_panel, "%d/%d" % [have, ingredients[ingredient]], Vector2(130, y), UiStyle.GREEN if have >= ingredients[ingredient] else UiStyle.RED)
		count.size = Vector2(70, 16)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 20.0

# ---------- кирпичики ----------

func _fill(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var fill: ColorRect = ColorRect.new()
	fill.position = rect.position
	fill.size = rect.size
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fill)
	return fill

func _row_panel(column: VBoxContainer, height: float, is_selected: bool) -> Panel:
	var row: Panel = UiStyle.make_panel(column, Rect2(0, 0, column.custom_minimum_size.x, height), UiStyle.NAVY_2 if is_selected else UiStyle.NAVY_1, UiStyle.NAVY_3)
	row.custom_minimum_size = Vector2(column.custom_minimum_size.x, height)
	if is_selected:
		UiStyle.make_frame(row, Rect2(-1, -1, column.custom_minimum_size.x + 2, height + 2))
	return row

# Ячейка с иконкой и числом; щелчок открывает страницу предмета
func _slot(parent: Control, at: Vector2, slot_item: String, count: String) -> void:
	var cell: Panel = UiStyle.make_panel(parent, Rect2(at, Vector2(44, 44)), UiStyle.NAVY_2, UiStyle.NAVY_3)
	UiStyle.make_icon(cell, slot_item, Rect2(6, 6, 32, 32))
	if count != "" and count != "1":
		var label: Label = UiStyle.make_label(cell, count, Vector2(2, 28))
		label.size = Vector2(40, 16)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cell.gui_input.connect(_on_click.bind(open_item.bind(slot_item, "")))
	_add_hover(cell)

func _button(parent: Control, rect: Rect2, text: String, enabled: bool, action: Callable, is_active: bool = false) -> Panel:
	var bg: Color = UiStyle.NAVY_3 if is_active else UiStyle.NAVY_2
	var light: Color = UiStyle.STEEL if is_active else UiStyle.NAVY_3
	var button: Panel = UiStyle.make_panel(parent, rect, bg, light)
	if text != "":
		var label: Label = UiStyle.make_label(button, text, Vector2(0, roundf((rect.size.y - 16.0) / 2.0) - 1.0), UiStyle.WHITE)
		label.size = Vector2(rect.size.x, 16)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if enabled:
		button.gui_input.connect(_on_click.bind(action))
		_add_hover(button)
	else:
		button.modulate = Color(1, 1, 1, 0.45)
	return button


# Наведение на то, что можно нажать: тонкая белая рамка и лёгкая подсветка
func _add_hover(control: Control) -> void:
	var hover_frame: Panel = UiJuice.make_hover_frame(control, Rect2(Vector2.ZERO, control.size))
	control.mouse_entered.connect(func() -> void:
		hover_frame.visible = true
		UiJuice.hover(control, true))
	control.mouse_exited.connect(func() -> void:
		hover_frame.visible = false
		UiJuice.hover(control, false))
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			UiJuice.press(control))
func _on_click(event: InputEvent, action: Callable) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		action.call()
		accept_event()

# ---------- действия ----------

func _on_search_changed(text: String) -> void:
	search = text
	var scroll_parent: Control = list_panel
	list_panel = null
	scroll_parent.queue_free()
	var height: float = size.y - 40.0 - 64.0
	_build_list_panel(Rect2(size.x - LIST_WIDTH - 10.0, 40.0, LIST_WIDTH, height))
	search_field.grab_focus()

func _set_grid(value: bool) -> void:
	is_grid = value
	_build()

func _toggle_craftable() -> void:
	only_craftable = not only_craftable
	_build()

func _toggle_section(section: int) -> void:
	collapsed[section] = not collapsed.get(section, false)
	_build()

func _set_tab(next_tab: String) -> void:
	tab = next_tab
	selected_recipe = ""
	_build_page()

func _select_recipe(recipe: String) -> void:
	selected_recipe = recipe
	_build_page()

func _toggle_pin() -> void:
	pinned = "" if pinned == selected_recipe else selected_recipe
	_build_actions()
	_build_pin()

# Вкладка меню построек и её цифра: «Production (3)»
func _get_build_tab(target: String) -> String:
	var category: String = Database.items.get(target, {}).get("Category", "")
	for index in Database.build_categories.size():
		if Database.build_categories[index][0] == category:
			return "%s (%d)" % [category, index + 1]
	return category
