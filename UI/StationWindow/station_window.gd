extends Control

# Просмотр продукта не меняет фильтр. Производство снизу всегда относится к активному рецепту.
signal product_selected(product: String)
signal recipe_chosen(recipe: String)

const WindowDim = preload("res://UI/WindowDim/window_dim.gd")
const PowerMeter = preload("res://UI/StationWindow/power_meter.gd")
const RecipeCardView = preload("res://UI/StationWindow/recipe_card_view.gd")
const CATALOG_WIDTH := 216
const EMPTY_PRODUCTION_WIDTH := 276
const GUTTER := 10
const RECIPE_PAD := 5
const SCROLL_EDGE := 1
const FORMULA_ICON := 32
const PLUS_WIDTH := 16
const ARROW_HALF := 8
const ARROW_GAP := 8
# Левая половина вмещает четыре предмета и три плюса вплоть до зазора перед стрелкой.
const INPUT_WIDTH := FORMULA_ICON * 4 + PLUS_WIDTH * 3
const PRODUCTION_WIDTH := 2 * (GUTTER + 8 + INPUT_WIDTH + ARROW_GAP + ARROW_HALF)
const PROGRESS_WIDTH := 60
const FLOW_GAP := 6
const LIST_ROW := 26
const LIST_GAP := 5
const METHOD_HEIGHT := 40
const METHOD_MIN_ROWS := 3
const METHOD_VISIBLE := 4
const SLOT := 38.0
const SLOT_GAP := 4
const DRILL_GRID_COLUMNS := 6
const DRILL_GRID_SLOT_SIZE := 48
const DRILL_WIDTH := DRILL_GRID_COLUMNS * DRILL_GRID_SLOT_SIZE + (DRILL_GRID_COLUMNS - 1) * SLOT_GAP
const ROW_RADIUS := 3
const REFRESH_TIME := 0.25
const POWER: String = "#power"
const OTHER_PANELS: Array[String] = ["storage_panel", "beacon_panel", "network_panel", "robot_arm_panel", "disk_workbench_panel", "network_io_panel"]
# Общая пиктограмма времени для Книги инженера.
const CLOCK: PackedStringArray = ["..XXX..", ".X...X.", "X..X..X", "X..XX.X", "X.....X", ".X...X.", "..XXX.."]
const STEAM: PackedStringArray = ["..X..X..X", ".X..X..X.", ".X..X..X.", "..X..X..X", "..X..X..X", ".X..X..X.", ".........", "XXXXXXXXX"]
const FLAME: PackedStringArray = ["....X....", "...XX....", "...XXX...", "..XXXX.X.", "..XXXXXX.", ".XXXXXXX.", ".XXX.XXX.", ".XX...XX.", "..XXXXX.."]

var machine: Machine = null
# Выбранный рецепт машины (её auto_recipe), "" — не выбран: машина стоит
var selected: String = ""
# Продукт, способы которого показаны справа
var viewed_product: String = ""
var refresh_timer := 0.0
var shown_state: Array = []
var shown_buffers: Array = []
var ingredient_counts: Dictionary[String, Dictionary] = {}
var window: MarginContainer
var recipe_card_view: RecipeCardView
var bars: Array[Control] = []
var list_scroll: ScrollContainer
var methods_scroll: ScrollContainer
var scroll_product := ""
var list_offset := 0
var method_offset := 0
var animate_open := false
var search_field: LineEdit
var query := ""
var collapsed: Dictionary = {}
var product_rows: Dictionary[String, Button] = {}
var methods_host: VBoxContainer
var work_host: VBoxContainer
var work: PanelContainer
var meter: PowerMeter
var power_bolt: TextureRect
var power_bar: ProgressBar
var gauge_tip: Label
var catalog: Array[String] = []
var language := ""

var pressed_key: String = ""
var error_key: String = ""
var flash_items: Array[String] = []
var icons: Dictionary[String, Texture2D] = {}
# Отклики, которые доиграются в следующем кадре, когда контейнеры разложат элементы: [элемент, вид].
# Элемент мог уже пропасть (окно перестроилось ещё раз) — тогда отклик пропускается
var pending_effects: Array[Array] = []
# Ячейки для переноса мышью: {Control, Item, Kind ("in", "out" или "fuel"), Available}
var transfer_cells: Array[Dictionary] = []
var hovered_kind: String = "out"
# Для переноса мышью окно — само себе хранилище (get_items, get_free_space, remove)
var storage: Control = null
var last_drop_point: Vector2 = Vector2.ZERO
var silhouette_material: ShaderMaterial

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameManager.station_window = self
	storage = self
	EventBus.station_opened.connect(open)
	EventBus.stage_opened.connect(func(_stage: String) -> void: shown_state.clear())
	for entry: Array in [["flame", FLAME], ["steam", STEAM]]:
		icons[entry[0]] = UiStyle.make_pixel_texture(entry[1], Color.WHITE)
	icons["empty_fuel"] = load("res://UI/StationWindow/fuel_flame_silhouette.png")
	var shader: Shader = Shader.new()
	# Приглушённая монохромная подсказка сохраняет детали платы, мотора и диска.
	shader.code = """
		shader_type canvas_item;
		void fragment() {
			vec4 source = texture(TEXTURE, UV);
			float light = dot(source.rgb, vec3(0.30, 0.59, 0.11));
			COLOR = vec4(vec3(0.60, 0.68, 0.84) * (0.32 + light * 0.68), source.a * 0.74);
		}"""
	silhouette_material = ShaderMaterial.new()
	silhouette_material.shader = shader
	product_selected.connect(_select_product)
	recipe_chosen.connect(_choose_recipe)
	EventBus.inventory_changed.connect(_refresh_inventory, CONNECT_DEFERRED)

func _refresh_inventory() -> void:
	if is_instance_valid(machine):
		refresh()

func _exit_tree() -> void:
	if GameManager.station_window == self:
		GameManager.station_window = null

func _input(event: InputEvent) -> void:
	if machine == null:
		return
	if search_field and search_field.has_focus():
		if event is InputEventMouseButton and event.pressed and not search_field.get_global_rect().has_point(event.position):
			search_field.release_focus()
		elif event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER]):
			search_field.release_focus()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_play_pending_effects()
	if machine == null:
		return
	if not is_instance_valid(machine) or machine.is_queued_for_deletion() or not GameManager.is_in_reach(machine.global_position) or _is_other_panel_open():
		close()
		return
	for bar in bars:
		bar.queue_redraw()
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		refresh()
	if gauge_tip:
		_update_gauge_tip()

func is_open() -> bool:
	return machine != null

func open(new_machine: Node) -> void:
	var target: Machine = new_machine as Machine
	if target == null:
		return
	for panel_name in OTHER_PANELS:
		var panel: Variant = GameManager.get(panel_name)
		if panel and panel.has_method("close"):
			panel.close()
	if window:
		close()
	machine = target
	query = ""
	collapsed = {}
	selected = ""
	viewed_product = ""
	list_offset = 0
	list_scroll = null
	method_offset = 0
	methods_scroll = null
	scroll_product = ""
	animate_open = true
	_rebuild()

func get_return_action() -> Callable:
	if not is_instance_valid(machine):
		return Callable()
	return _resume.bind(machine, viewed_product, query, collapsed.duplicate(),
		list_scroll.scroll_vertical if list_scroll else 0, methods_scroll.scroll_vertical if methods_scroll else 0)

func _resume(target: Machine, product: String, search: String, groups: Dictionary, products_y: int, methods_y: int) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not GameManager.is_in_reach(target.global_position):
		return
	if is_open() or _is_other_panel_open() or GameManager.camera.is_map_view or GameManager.buildings.build_item != "":
		return
	for panel in get_tree().get_nodes_in_group(WindowDim.WINDOWS_GROUP):
		if WindowDim.is_window_open(panel):
			return
	machine = target
	selected = machine.auto_recipe
	viewed_product = product
	query = search
	collapsed = groups
	list_offset = products_y
	scroll_product = product
	method_offset = methods_y
	_rebuild()

func _is_other_panel_open() -> bool:
	for panel_name in OTHER_PANELS:
		var panel: Variant = GameManager.get(panel_name)
		if panel and (panel.is_open() if panel.has_method("is_open") else panel.visible):
			return true
	return false

func close() -> void:
	GameManager.player_inventory_ui.undock_window(self)
	machine = null
	_rebuild()

func refresh() -> void:
	if not machine:
		return
	if get_shown_state() != shown_state:
		_rebuild()
		return
	if get_buffer_state() != shown_buffers:
		_rebuild_buffers()
	_refresh_readings()

func _refresh_readings() -> void:
	for recipe: String in ingredient_counts:
		for item: String in ingredient_counts[recipe]:
			var amount: Label = ingredient_counts[recipe][item]
			amount.label_settings.font_color = UiStyle.WHITE if _enough(recipe, item) else UiStyle.LIGHT
	if meter:
		meter.refresh(machine)

func _update_gauge_tip() -> void:
	if meter:
		meter.update_tip(false)
	elif PowerMeter.hovering(gauge_tip):
		var seconds := _fuel_seconds()
		PowerMeter.show_reading(gauge_tip, String.num(seconds, 1).trim_suffix(".0") + GameManager.settings.menu_text(" с", " s"), machine is Generator or machine is Boiler)

# В отличие от печи, котёл и генератор списывают единицу из входа в конце цикла.
func _burn_ratio() -> float:
	if machine is StoneFurnace:
		var furnace := machine as StoneFurnace
		return furnace.fuel_remaining / furnace.fuel_duration if furnace.fuel_duration > 0 else 0.0
	return 1.0 - machine.get_progress_ratio() if machine.has_job() else 0.0

func _fuel_seconds() -> float:
	if machine is StoneFurnace:
		return (machine as StoneFurnace).fuel_remaining
	if not machine.has_job():
		return 0.0
	var recipe: String = machine.get_current_recipe()
	var remaining := float(Database.craftings[recipe]["Time"]) * _burn_ratio()
	# На простое показываем неизрасходованный запас в секундах полной нагрузки.
	var rate := machine.get_power_ratio() * machine.get_speed()
	if machine is Boiler:
		rate = (machine as Boiler).steam_rate * FluidNetwork.STEAM_ENERGY / float(Database.craftings[recipe]["Power"])
	return remaining / rate if rate > 0.0 and not machine.paused else remaining

# ---------- данные ----------

func get_recipes() -> Array[String]:
	var result: Array[String] = []
	if machine == null or machine.station == "":
		return result
	for recipe: String in Database.craftings:
		if Database.craftings[recipe]["Station"] != machine.station:
			continue
		if machine is StoneFurnace and Database.craftings[recipe]["Ingredients"].size() != 1:
			continue
		# Уже настроенную в старом мире машину можно разгрузить и остановить.
		if recipe != machine.auto_recipe and not Database.is_recipe_open(recipe):
			continue
		result.append(recipe)
	return result

# Продукт рецепта: его результат, у топлива генератора и котла — энергия
func get_product(recipe: String) -> String:
	var result: String = Database.get_recipe_result(recipe)
	return result if result != "" else POWER

func get_products() -> Array[String]:
	var products: Array[String] = []
	for recipe in get_recipes():
		if not products.has(get_product(recipe)):
			products.append(get_product(recipe))
	return products

func get_methods(product: String) -> Array[String]:
	var methods: Array[String] = []
	for recipe in get_recipes():
		if get_product(recipe) == product:
			methods.append(recipe)
	return methods

func get_product_name(product: String) -> String:
	if product != POWER:
		return product
	return "Steam" if machine.station == "Boiler" else "Power"

# Статус и цвет для текущего состояния машины.
func get_state() -> Array:
	if machine is Drill:
		var alert := machine.get_alert()
		if alert != "":
			return [alert, UiStyle.RED if alert == "No power" else UiStyle.YELLOW]
		return ["Working", UiStyle.GREEN] if machine.get_power_ratio() >= 1.0 else ["Low power", UiStyle.YELLOW]
	if machine is StoneFurnace or machine.station == "":
		return [machine.get_status_text().get_slice("\n", 0), UiStyle.LIGHT]
	if machine.has_job():
		var ratio: float = machine.get_power_ratio()
		if ratio <= 0.0:
			return ["No power", UiStyle.RED]
		return ["Working", UiStyle.GREEN] if ratio >= 1.0 else ["Low power", UiStyle.YELLOW]
	if machine.is_output_full():
		return ["Output full", UiStyle.YELLOW]
	if machine.auto_recipe != "":
		return ["Waiting for input", UiStyle.YELLOW]
	return ["Idle", UiStyle.LIGHT]

# Запасы, статус и мощность меняются без пересоздания списка рецептов.
func get_shown_state() -> Array:
	return [machine.auto_recipe, machine.auto_pick, machine.get_speed(), GameManager.settings.menu_language]

func get_buffer_state() -> Array:
	var state: Array = [machine.input.duplicate(), machine.output.duplicate()]
	if machine.power_use <= 0.0:
		state.append(_status_title())
	if machine is Drill:
		state.append(machine.get_ore())
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace:
		state.append_array([furnace.fuel_item, furnace.fuel_count, furnace.fuel_remaining > 0.0])
	return state

# Новая машина может сама выбрать рецепт по первому сырью.
func _sync_selected() -> void:
	var recipe: String = machine.auto_recipe if get_recipes().has(machine.auto_recipe) else ""
	if recipe != selected:
		selected = recipe
		if selected != "":
			viewed_product = get_product(selected)
	var products: Array[String] = get_products()
	if not products.has(viewed_product):
		viewed_product = get_product(selected) if selected != "" else (products[0] if not products.is_empty() else "")

# Что мешает выбрать рецепт: сырьё во входе, которого рецепту не нужно, и готовое другого рецепта
func _get_blockers(recipe: String) -> Array[String]:
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	var result: String = Database.get_recipe_result(recipe)
	var blockers: Array[String] = []
	for item: String in machine.input:
		if not ingredients.has(item):
			blockers.append(item)
	for item: String in machine.output:
		if item != result and machine.output[item] > 0:
			blockers.append(item)
	return blockers

func _is_fuel(item: String) -> bool:
	return machine is StoneFurnace and float(Database.items.get(item, {}).get("Fuel_Time", 0.0)) > 0.0

func _pocket() -> Node:
	return GameManager.player.inventory if GameManager.player else null

func _get_pocket_amount(item: String) -> int:
	return _pocket().get_amount(item) if _pocket() else 0

# ---------- вид ----------

func _rebuild() -> void:
	if list_scroll:
		list_offset = list_scroll.scroll_vertical
	if methods_scroll:
		method_offset = methods_scroll.scroll_vertical
	ingredient_counts.clear()
	shown_state = []
	if machine:
		_sync_selected()
		shown_state = get_shown_state()
	var products := get_products()
	var locale: String = GameManager.settings.menu_language
	if window and catalog != products and catalog.size() > 1 and products.size() > 1:
		# Новые стадии могут открыть продукт, пока игрок набирает запрос.
		catalog = products
		_fill_list()
	if window and (machine == null or catalog != products or language != locale):
		recipe_card_view = null
		window.hide()
		window.queue_free()
		window = null
		search_field = null
		list_scroll = null
		methods_scroll = null
		product_rows.clear()
	if machine == null:
		_clear_buffers()
		return
	if not window:
		catalog = products
		language = locale
		_build_window()
	# Не пересоздаём поле ввода и сетку при каждом изменении запасов.
	_mark_products()
	_clear(methods_host)
	if not catalog.is_empty():
		_build_methods(methods_host)
	_rebuild_buffers()
	_refresh_readings()
	animate_open = false
	error_key = ""

func _clear_buffers() -> void:
	bars.clear()
	meter = null
	power_bolt = null
	power_bar = null
	gauge_tip = null
	transfer_cells.clear()
	shown_buffers.clear()

func _rebuild_buffers() -> void:
	_clear_buffers()
	shown_buffers = get_buffer_state()
	_clear(work_host)
	_build_production(work_host)
	pressed_key = ""
	flash_items.clear()

func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _uses_recipe_cards() -> bool:
	if machine == null or machine.is_manual():
		return false
	for recipe in get_recipes():
		if get_product(recipe) != POWER:
			return true
	return false

func _build_window() -> void:
	if _uses_recipe_cards():
		recipe_card_view = RecipeCardView.new()
	window = MarginContainer.new()
	window.mouse_filter = MOUSE_FILTER_STOP
	for side in ["left", "right", "top", "bottom"]:
		window.add_theme_constant_override("margin_" + side, 5)
	var column := _vbox(window, 4)
	_build_header(column)
	var columns := _hbox(column, 5)
	if catalog.size() > 1:
		_build_product_list(columns)
	var production := _vbox(columns, 4)
	production.name = "Production"
	production.custom_minimum_size.x = DRILL_WIDTH if machine is Drill else EMPTY_PRODUCTION_WIDTH if catalog.is_empty() else PRODUCTION_WIDTH
	methods_host = _vbox(production, 0)
	methods_host.visible = not catalog.is_empty()
	work_host = _vbox(production, 0)
	var host := _section(production, UiStyle.SOFT_SECTION, 0)
	host.name = "Pocket"
	GameManager.player_inventory_ui.dock_window(self, window, host, true)
	if list_scroll:
		_fill_list()
		_restore_scroll(list_scroll, list_offset, product_rows.get(viewed_product) if animate_open else null)

func _build_header(column: VBoxContainer) -> void:
	var row := _hbox(column, 3 if machine is Drill else 7)
	row.name = "Header"
	_texture(row, Database.get_item_icon(machine.item_name), 22)
	var title := _label(row, UiStyle.item_title(machine.item_name), UiStyle.WHITE, &"Heading")
	title.name = "Title"
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	var dismiss := _button(row, false)
	dismiss.name = "Close"
	dismiss.custom_minimum_size = Vector2(24, 24)
	dismiss.size_flags_vertical = SIZE_SHRINK_CENTER
	dismiss.pressed.connect(close)
	UiIcons.set_close_icon(dismiss)

func _status_title() -> String:
	const RU := {"Idle": "Простой", "Working": "Работает", "No power": "Нет питания",
		"Low power": "Мало энергии", "Output full": "Выход занят", "Waiting for input": "Нет сырья",
		"No fuel": "Нет топлива", "No deposit": "Нет залежи", "No water": "Нет воды", "Steam full": "Бак пара полон",
		"Standby": "В резерве", "Paused": "Пауза"}
	var status: String = get_state()[0]
	if machine.paused:
		status = "Paused"
	elif machine is Generator:
		status = "Working" if machine.is_working else "Standby" if machine.has_job() else "No fuel"
	elif machine is StoneFurnace:
		if selected == "":
			status = "Idle"
		elif status.begins_with("Needs "):
			status = "Waiting for input"
		elif status == "Add fuel":
			status = "No fuel"
		elif status != "Output full":
			status = "Working"
	elif machine is Boiler and machine.has_job() and not machine.is_working:
		status = "No water" if machine.water <= 0.0 else "Steam full"
	return GameManager.settings.menu_text(RU.get(status, status), status)

func _scroll(column: Control, height: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 6
	bar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UiStyle.soft_style(UiStyle.STEEL if state == "grabber" else UiStyle.LIGHT, 2))
	column.add_child(scroll)
	return scroll

func _build_product_list(columns: HBoxContainer) -> void:
	var chooser := _section(columns, UiStyle.SOFT_SECTION, 5)
	chooser.name = "Products"
	chooser.custom_minimum_size.x = CATALOG_WIDTH
	chooser.size_flags_horizontal = SIZE_FILL
	var column := _vbox(chooser, 4)
	search_field = UiStyle.make_search_field(column, Rect2(), GameManager.settings.menu_text("Поиск", "Search"))
	search_field.name = "Search"
	search_field.custom_minimum_size.y = 25
	search_field.clear_button_enabled = true
	search_field.text = query
	for state in ["normal", "focus"]:
		var style := search_field.get_theme_stylebox(state)
		style.content_margin_left = 24
		style.content_margin_right = 4
	UiIcons.make_icon(search_field, "search", Vector2(4, 4), UiStyle.LIGHT)
	search_field.text_changed.connect(_search)
	list_scroll = _scroll(column, 0)
	list_scroll.size_flags_vertical = SIZE_EXPAND_FILL

func _group(product: String) -> String:
	match product:
		"Iron Gear", "Motor":
			return GameManager.settings.menu_text("Механика", "Mechanics")
		"Copper Wire", "Heating Coil", "Circuit", "Processor", "Blank Board", "Network Link":
			return GameManager.settings.menu_text("Электроника", "Electronics")
		"Data Disk 1K", "Data Disk 4K", "Data Tape 16K":
			return GameManager.settings.menu_text("Носители", "Data storage")
	if product.ends_with(" Ingot"):
		return GameManager.settings.menu_text("Слитки", "Ingots")
	return GameManager.settings.menu_text("Материалы", "Materials")

func _short_name(product: String) -> String:
	if product == "Heating Coil":
		return GameManager.settings.menu_text("Спираль нагрева", product)
	return _product_title(product)

func _search(text: String) -> void:
	query = text
	list_scroll.scroll_vertical = 0
	_fill_list()

func _toggle_group(group: String) -> void:
	collapsed[group] = not collapsed.get(group, false)
	_fill_list()

func _fill_list() -> void:
	_clear(list_scroll)
	product_rows.clear()
	var groups := {}
	var term := query.strip_edges().to_lower()
	for product in catalog:
		if not term.is_empty() and not (_product_title(product).to_lower().contains(term)
				or _short_name(product).to_lower().contains(term) or product.to_lower().contains(term)):
			continue
		var group := _group(product)
		if not groups.has(group):
			groups[group] = []
		groups[group].append(product)
	var list := _vbox(list_scroll, 1)
	if groups.is_empty():
		var empty := _label(list, GameManager.settings.menu_text("Ничего не найдено", "No matches"), UiStyle.LIGHT)
		empty.name = "NoResults"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = LIST_ROW
	for group: String in groups:
		# Поиск видит и свёрнутые группы, очистка возвращает прежнее состояние.
		if term.is_empty():
			var folded: bool = collapsed.get(group, false)
			var toggle := _button(list, false)
			toggle.custom_minimum_size.y = 22
			toggle.pressed.connect(_toggle_group.bind(group))
			var heading := _label(toggle, group, UiStyle.WHITE, &"Category")
			_in_row(heading, 20, CATALOG_WIDTH - 40)
			UiIcons.make_icon(toggle, "collapsed" if folded else "expanded", Vector2(2, 3), UiStyle.LIGHT, 16)
			if folded:
				continue
		for product: String in groups[group]:
			var tile := _button(list, false)
			product_rows[product] = tile
			tile.custom_minimum_size.y = LIST_ROW
			tile.tooltip_text = _product_title(product)
			tile.pressed.connect(product_selected.emit.bind(product))
			_in_row(_texture(tile, _get_product_icon(product), 20), 7, 20)
			var title := _label(tile, _short_name(product), UiStyle.WHITE, &"ListItem")
			title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			title.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			title.offset_left = 31
			title.offset_right = -5
	_mark_products()

func _mark_products() -> void:
	for product in product_rows:
		var viewed := product == viewed_product
		var active := selected != "" and product == get_product(selected)
		var tile := product_rows[product]
		var bg := Color("593921") if viewed else UiStyle.SOFT_SECTION
		_row_style(tile, bg, active)

func _select_product(product: String) -> void:
	if product != viewed_product:
		_view(product)
		_rebuild()

func _restore_scroll(scroll: ScrollContainer, offset: int, show_row: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(scroll):
		return
	if is_instance_valid(show_row):
		scroll.ensure_control_visible(show_row)
	else:
		scroll.scroll_vertical = offset

# Одинаковое число видимых способов для всех продуктов станка.
func _visible_rows() -> int:
	if recipe_card_view:
		return 2
	var counts: Dictionary[String, int] = {}
	var rows := 0
	for recipe in get_recipes():
		var product := get_product(recipe)
		counts[product] = counts.get(product, 0) + 1
		rows = maxi(rows, counts[product])
	return clampi(rows, METHOD_MIN_ROWS, METHOD_VISIBLE)

func _build_methods(column: VBoxContainer) -> void:
	var recipes := get_methods(viewed_product)
	if recipe_card_view:
		recipe_card_view.measure_times(get_recipes(), _seconds)
	var variants := _section(column, UiStyle.SOFT_SECTION, SCROLL_EDGE)
	variants.name = "Recipes"
	# Поля за пределами прокрутки остаются видны и у промежуточных строк.
	var background := variants.get_theme_stylebox("panel") as StyleBoxFlat
	background.content_margin_top = RECIPE_PAD
	background.content_margin_bottom = RECIPE_PAD
	var visible_rows := _visible_rows()
	var row_height := RecipeCardView.CARD_HEIGHT if recipe_card_view else METHOD_HEIGHT
	var row_gap := 3 if recipe_card_view else LIST_GAP
	var height := visible_rows * (row_height + row_gap) - row_gap
	methods_scroll = _scroll(variants, height)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	methods_scroll.add_child(margin)
	# Ползунок перекрывает контент. Одинаковые поля сохраняют ось при прокрутке.
	margin.add_theme_constant_override("margin_left", GUTTER - SCROLL_EDGE)
	margin.add_theme_constant_override("margin_right", GUTTER - SCROLL_EDGE)
	var methods := _vbox(margin, row_gap)
	methods.name = "Methods"
	methods.alignment = BoxContainer.ALIGNMENT_BEGIN
	var current: Button
	var changed := scroll_product != viewed_product
	if changed:
		method_offset = 0
		scroll_product = viewed_product
	for recipe in recipes:
		var row := _build_method(methods, recipe)
		if recipe == selected:
			current = row
	if recipes.size() > visible_rows:
		_restore_scroll(methods_scroll, method_offset, current if changed or animate_open else null)

func _enough(recipe: String, item: String) -> bool:
	return machine.get_stock(item) + _get_pocket_amount(item) >= int(Database.craftings[recipe]["Ingredients"][item])

func _seconds(recipe: String) -> float:
	return float(Database.craftings[recipe].get("Time", 1.0)) / maxf(0.01, machine.get_speed())

func _duration(recipe: String) -> String:
	return String.num(_seconds(recipe), 1).trim_suffix(".0") + GameManager.settings.menu_text("с", "s")

func _result_text(recipe: String) -> String:
	if get_product(recipe) != POWER:
		return str(Database.get_recipe_amount(recipe))
	var power := float(Database.craftings[recipe].get("Power", 0.0))
	if machine is Boiler:
		return str(roundi(power * _seconds(recipe) / FluidNetwork.STEAM_ENERGY))
	return "%d" % roundi(power) + GameManager.settings.menu_text("Вт", "W")

func _build_method(parent: VBoxContainer, recipe: String) -> Button:
	var ingredients: Dictionary = Database.craftings[recipe].Ingredients
	var row := _button(parent, recipe == selected)
	row.custom_minimum_size.y = METHOD_HEIGHT
	var seconds := _seconds(recipe) if recipe_card_view else 0.0
	if recipe_card_view:
		recipe_card_view.frame(row, recipe == selected)
	row.gui_input.connect(_method_input.bind(recipe))
	# При ошибке подсвечиваем строку без бокового сдвига общей оси.
	if error_key == "methods" or error_key == "method:" + recipe:
		pending_effects.append([row, "flash"])
	else:
		_play_effects(row, "method:" + recipe)
	var inputs := _hbox(row, 0)
	inputs.name = "Inputs"
	inputs.alignment = BoxContainer.ALIGNMENT_END
	var item_edge := ARROW_HALF + ARROW_GAP
	_in_row(inputs, -item_edge - INPUT_WIDTH, INPUT_WIDTH, 0.5)
	_build_ingredients(inputs, recipe, ingredients, seconds)
	var arrow := UiIcons.make_icon(row, "recipe_arrow", Vector2.ZERO)
	arrow.name = "Arrow"
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_in_row(arrow, -ARROW_HALF, ARROW_HALF * 2, 0.5)
	var product := get_product(recipe)
	var result := _texture(row, _get_product_icon(product), FORMULA_ICON)
	result.name = "Output"
	result.tooltip_text = _product_title(product)
	result.mouse_filter = MOUSE_FILTER_PASS
	_in_row(result, item_edge, FORMULA_ICON, 0.5)
	if recipe_card_view:
		arrow.offset_bottom = METHOD_HEIGHT - RecipeCardView.CARD_HEIGHT
		inputs.offset_top = RecipeCardView.ICON_TOP
		inputs.offset_bottom = arrow.offset_bottom - RecipeCardView.ICON_TOP
		result.offset_top = RecipeCardView.ICON_TOP
		result.offset_bottom = RecipeCardView.ICON_TOP + FORMULA_ICON - RecipeCardView.CARD_HEIGHT
		recipe_card_view.add_amounts(result, Database.get_recipe_amount(recipe), seconds)
		recipe_card_view.add_time(row, seconds, METHOD_HEIGHT)
		return row
	result.offset_top = (METHOD_HEIGHT - FORMULA_ICON) * 0.5
	result.offset_bottom = -result.offset_top
	_item_count(result, _result_text(recipe))
	var time := _label(row, _duration(recipe), UiStyle.LIGHT, &"CycleTime")
	time.name = "Time"
	# Например, 13.3с для бронзы с одной спиралью. Правый край всегда на месте.
	time.grow_horizontal = GROW_DIRECTION_BEGIN
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_in_row(time, -56, 48, 1.0)
	return row

# По горизонтали отсчитываем от левого края, оси или правого края формулы.
func _in_row(piece: Control, x: int, width: int, origin := 0.0) -> void:
	piece.anchor_left = origin
	piece.anchor_right = origin
	piece.offset_left = x
	piece.offset_right = x + width
	piece.anchor_bottom = 1.0
	piece.offset_top = 0
	piece.offset_bottom = 0

func _item_count(icon: TextureRect, text: String) -> Label:
	var count := _label(icon, text, UiStyle.WHITE, &"Quantity")
	count.name = "Count"
	# «40Вт» шире иконки в стандартном кегле.
	if count.get_minimum_size().x > FORMULA_ICON:
		count.label_settings = UiText.settings(&"CompactQuantity", count.label_settings.font_color)
	count.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE)
	return count

func _build_ingredients(inputs: HBoxContainer, recipe: String, ingredients: Dictionary, seconds: float) -> void:
	if not recipe_card_view:
		ingredient_counts[recipe] = {}
	for item: String in ingredients:
		if inputs.get_child_count() > 0:
			var plus := _label(inputs, "+", UiStyle.LIGHT)
			plus.custom_minimum_size.x = PLUS_WIDTH
			plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var icon := _texture(inputs, Database.get_item_icon(item), FORMULA_ICON)
		icon.tooltip_text = UiStyle.item_title(item)
		icon.mouse_filter = MOUSE_FILTER_STOP
		icon.mouse_default_cursor_shape = CURSOR_HELP
		icon.gui_input.connect(_ingredient_input.bind(item))
		if recipe_card_view:
			icon.mouse_entered.connect(func() -> void: icon.self_modulate = Color(1.4, 1.4, 1.4))
			icon.mouse_exited.connect(func() -> void: icon.self_modulate = Color.WHITE)
			icon.size_flags_vertical = SIZE_SHRINK_BEGIN
			recipe_card_view.add_amounts(icon, ingredients[item], seconds)
		else:
			icon.mouse_entered.connect(func() -> void: icon.modulate = Color(1.4, 1.4, 1.4))
			icon.mouse_exited.connect(func() -> void: icon.modulate = Color.WHITE)
			ingredient_counts[recipe][item] = _item_count(icon, str(int(ingredients[item])))

func _ingredient_input(event: InputEvent, item: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		EventBus.engineer_item_requested.emit(item)

func _method_input(event: InputEvent, recipe: String) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		recipe_chosen.emit(recipe)
	elif event.button_index == MOUSE_BUTTON_RIGHT and recipe == selected:
		get_viewport().set_input_as_handled()
		_press(_clear_recipe, "method:" + recipe)

func _build_production(column: VBoxContainer) -> void:
	var ingredients: Dictionary = Database.craftings[selected]["Ingredients"] if selected != "" else {}
	work = _section(column, Color("24304a"), 4)
	work.name = "Work"
	work.custom_minimum_size.y = 50
	var items := ingredients.keys()
	for item: String in machine.input:
		if not ingredients.has(item):
			items.append(item)
	var furnace := machine as StoneFurnace
	var electric := machine.get_power_use() > 0.0
	var body := _vbox(work, SLOT_GAP)
	# Обе стороны расширяются поровну, середина остаётся на оси рецептов.
	var flow := _hbox(body, FLOW_GAP)
	var left := _hbox(flow, SLOT_GAP)
	left.alignment = BoxContainer.ALIGNMENT_END
	var drill_column: VBoxContainer
	if machine is Drill:
		drill_column = _vbox(left, SLOT_GAP)
		drill_column.name = "DrillColumn"
		# Keep the ore and its power cell together at the arrow-facing edge.
		drill_column.size_flags_horizontal = Control.SIZE_SHRINK_END
		drill_column.alignment = BoxContainer.ALIGNMENT_CENTER
		var ore_row := _hbox(drill_column, 0)
		ore_row.name = "OreRow"
		ore_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var ore_cell := HBoxContainer.new()
		ore_cell.name = "OreCell"
		ore_cell.custom_minimum_size = Vector2(_work_slot_size(), _work_slot_size())
		ore_cell.alignment = BoxContainer.ALIGNMENT_CENTER
		ore_row.add_child(ore_cell)
		var source := _texture(ore_cell, Database.get_item_icon(machine.get_ore()) if machine.get_ore() != "" else null, 32)
		source.name = "Ore"
		source.modulate = Color(1.3, 1.3, 1.3)
		source.mouse_filter = MOUSE_FILTER_STOP
		source.tooltip_text = UiStyle.item_title(machine.get_ore()) if machine.get_ore() != "" else _status_title()
		var power_bar_space := Control.new()
		power_bar_space.custom_minimum_size = Vector2(10, _work_slot_size())
		ore_row.add_child(power_bar_space)
	if furnace or (electric and not machine is Drill):
		_build_supply(body, furnace)
	elif machine is Drill:
		_build_supply(drill_column, null)
	if machine is Generator or machine is Boiler:
		var recipe := machine.get_current_recipe()
		var fuel: String = Database.craftings[recipe]["Ingredients"].keys()[0] if recipe != "" else items.front() if not items.is_empty() else ""
		for item: String in items:
			if item != fuel and machine.get_stock(item) > 0:
				_add_cell(left, item, machine.get_stock(item), "in", _work_slot_size())
		var holder := Control.new()
		holder.name = "Fuel"
		holder.custom_minimum_size = Vector2(74, _work_slot_size())
		left.add_child(holder)
		var cell := _add_cell(holder, fuel, machine.get_stock(fuel), "in", _work_slot_size())
		_place_fuel(holder, cell, 54, 0.0)
	elif machine is Drill:
		pass
	elif items.is_empty():
		_slot(left, _work_slot_size())
	elif recipe_card_view and items.size() > 3:
		# Четыре входа по 48 px в одну половину панели не помещаются.
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", SLOT_GAP)
		grid.add_theme_constant_override("v_separation", SLOT_GAP)
		left.add_child(grid)
		for item: String in items:
			_add_cell(grid, item, machine.get_stock(item), "in", _work_slot_size())
	else:
		var inputs := _hbox(left, SLOT_GAP)
		inputs.size_flags_horizontal = SIZE_SHRINK_END
		for item: String in items:
			_add_cell(inputs, item, machine.get_stock(item), "in", _work_slot_size())
	var progress_host: Control = flow
	if machine is Drill:
		# Ось стрелки совпадает с центром верхнего ряда, где стоят руда и выход.
		var arrow_row := CenterContainer.new()
		arrow_row.name = "ProgressRow"
		arrow_row.custom_minimum_size = Vector2(PROGRESS_WIDTH, _work_slot_size())
		arrow_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		arrow_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.add_child(arrow_row)
		progress_host = arrow_row
	var progress := _indicator(progress_host, Vector2(PROGRESS_WIDTH, 18), _draw_progress)
	progress.name = "Progress"
	# Остатки другого продукта в старом мире не должны расширять колонку.
	var outputs := _vbox(flow, SLOT_GAP)
	outputs.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if machine is Drill else Control.SIZE_SHRINK_CENTER
	_build_outputs(outputs)

func _work_slot_size() -> float:
	return 48.0

func _build_supply(body: VBoxContainer, furnace: StoneFurnace) -> void:
	var footer := Control.new()
	footer.name = "Fuel" if furnace else "PowerSupply"
	footer.custom_minimum_size.y = _work_slot_size()
	footer.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(footer)
	# Одинаковая ось под ближайшим к стрелке входом. Только топливо участвует в обмене.
	var edge := -(PROGRESS_WIDTH >> 1) - FLOW_GAP
	if furnace:
		var cell := _add_cell(footer, furnace.fuel_item, furnace.fuel_count, "fuel", _work_slot_size())
		_place_fuel(footer, cell, edge, 0.5)
	else:
		meter = PowerMeter.new()
		footer.add_child(meter)
		var side := int(_work_slot_size())
		if machine is Drill:
			footer.custom_minimum_size.x = side + 10
			footer.custom_minimum_size.y = side
			footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			meter.anchor_left = 0.5
			meter.anchor_right = 0.5
			meter.anchor_top = 0.0
			meter.anchor_bottom = 0.0
			meter.offset_left = -(side * 0.5 + 5)
			meter.offset_right = side * 0.5 + 5
			meter.offset_top = 0
			meter.offset_bottom = side
		else:
			_in_row(meter, edge - side, side + 10, 0.5)
		power_bolt = meter.bolt
		power_bar = meter.bar
		gauge_tip = meter.tip
		if recipe_card_view or machine is Drill:
			power_bolt.get_parent_control().size = Vector2.ONE * side
			power_bolt.size = Vector2.ONE * 32
			power_bolt.position = (Vector2.ONE * side - power_bolt.size) * 0.5
			power_bar.position.x = side + 2
			power_bar.size.y = side

func _place_fuel(holder: Control, cell: Panel, edge: int, origin: float) -> void:
	var side := int(_work_slot_size())
	var gauge := _indicator(holder, Vector2(8, side), _draw_fuel)
	gauge.name = "Burn"
	var flame := _texture(holder, icons["flame"], 14)
	flame.modulate = UiStyle.FIRE
	flame.visible = _burn_ratio() > 0.0
	_in_row(flame, edge - side - 16, 14, origin)
	_in_row(cell, edge - side, side, origin)
	_in_row(gauge, edge + 2, 8, origin)
	gauge_tip = PowerMeter.make_tip(gauge)

func _indicator(parent: Control, dimensions: Vector2, paint: Callable) -> Control:
	var track := Control.new()
	track.custom_minimum_size = dimensions
	track.size_flags_vertical = SIZE_SHRINK_CENTER
	track.mouse_filter = MOUSE_FILTER_IGNORE
	track.draw.connect(paint.bind(track))
	parent.add_child(track)
	bars.append(track)
	return track

func _build_outputs(outputs: BoxContainer) -> void:
	var result := Database.get_recipe_result(selected) if selected != "" else ""
	if machine is Drill:
		result = machine.get_ore()
	if selected != "" and result == "":
		var power_slot := _slot(outputs, _work_slot_size())
		power_slot.mouse_filter = MOUSE_FILTER_STOP
		power_slot.tooltip_text = _product_title(POWER)
		_center_icon(power_slot, _get_product_icon(POWER), Vector2(32, 32), UiStyle.YELLOW if machine.is_working else UiStyle.STEEL)
	elif result != "":
		_add_cell(outputs, result, machine.output.get(result, 0), "out", _work_slot_size())
	for item: String in machine.output:
		if item != result:
			_add_cell(outputs, item, machine.output[item], "out", _work_slot_size())
	if outputs.get_child_count() == 0:
		_slot(outputs, _work_slot_size())

# В пустой ячейке остаётся силуэт предмета.
func _add_cell(parent: Control, item: String, count: int, kind: String, side: float) -> Panel:
	var cell := _slot(parent, side)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.tooltip_text = UiStyle.item_title(item) if item != "" else GameManager.settings.menu_text("Топливо", "Fuel")
	var icon_side := 32.0
	var hover_target: Control = cell
	if item != "":
		var item_icon: TextureRect = _center_icon(cell, Database.get_item_icon(item), Vector2.ONE * icon_side, Color.WHITE)
		if recipe_card_view:
			hover_target = item_icon
		if count <= 0:
			item_icon.material = silhouette_material
	elif kind == "fuel" or machine is Generator or machine is Boiler:
		_center_icon(cell, icons["empty_fuel"], Vector2.ONE * icon_side, Color.WHITE).material = silhouette_material
	if count > 0:
		UiStyle.make_count(cell, UiStyle.format_count(count), Color.WHITE, &"AssemblerQuantity")
	cell.mouse_entered.connect(UiJuice.hover.bind(hover_target, true))
	cell.mouse_exited.connect(UiJuice.hover.bind(hover_target, false))
	transfer_cells.append({Control = cell, Item = item, Kind = kind, Available = item != "" and count > 0})
	_play_effects(cell, "%s:%s" % [kind, item])
	if flash_items.has(item):
		pending_effects.append([cell, "flash"])
	return cell

func _slot(parent: Control, side: float) -> Panel:
	var cell: Panel = Panel.new()
	cell.custom_minimum_size = Vector2(side, side)
	cell.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.soft_style(UiStyle.SOFT_SLOT, ROW_RADIUS, UiStyle.STEEL, 1)
	cell.add_theme_stylebox_override("panel", style)
	parent.add_child(cell)
	return cell

# ---------- рисование каждый кадр ----------

func _draw_progress(target: Control) -> void:
	if not is_instance_valid(machine):
		return
	var neck := target.size.x - 10
	var arrow := PackedVector2Array([Vector2(0, 7), Vector2(neck, 7), Vector2(neck, 0), Vector2(target.size.x, 9),
		Vector2(neck, 18), Vector2(neck, 11), Vector2(0, 11)])
	target.draw_colored_polygon(arrow, UiStyle.LIGHT)
	var x := roundf(target.size.x * clampf(machine.get_progress_ratio(), 0, 1))
	if x <= 0:
		return
	var fill := PackedVector2Array([Vector2(0, 7), Vector2(minf(x, neck), 7)])
	if x > neck:
		var y := (x - neck) * 0.9
		fill.append_array([Vector2(neck, 0), Vector2(x, y), Vector2(x, 18 - y), Vector2(neck, 18), Vector2(neck, 11)])
	else:
		fill.append(Vector2(x, 11))
	fill.append(Vector2(0, 11))
	target.draw_colored_polygon(fill, UiStyle.ORANGE)

func _draw_fuel(target: Control) -> void:
	if not is_instance_valid(machine):
		return
	target.draw_rect(Rect2(Vector2.ZERO, target.size), UiStyle.SOFT_SLOT)
	var height := roundf(target.size.y * clampf(_burn_ratio(), 0.0, 1.0))
	target.draw_rect(Rect2(0, target.size.y - height, target.size.x, height), UiStyle.FIRE)

func _product_title(product: String) -> String:
	if product != POWER:
		return UiStyle.item_title(product)
	return GameManager.settings.menu_text("Пар" if machine is Boiler else "Энергия", get_product_name(product))

func _get_product_icon(product: String) -> Texture2D:
	if product == POWER:
		return icons["steam"] if machine is Boiler else UiIcons.get_texture("energy")
	return Database.get_item_icon(product)

func _vbox(parent: Control, separation: int) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box

func _hbox(parent: Control, separation: int) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box

func _section(parent: Control, color: Color, padding: float) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	var style := UiStyle.soft_style(color, 4, UiStyle.DIVIDER, 1)
	style.set_content_margin_all(padding)
	box.add_theme_stylebox_override("panel", style)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _label(parent: Control, text: String, color: Color, role: StringName = &"Label") -> Label:
	var label: Label = UiStyle.make_label(parent, text, Vector2.ZERO, color, role)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _texture(parent: Control, texture: Texture2D, side: float) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = Vector2(side, side)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

# Значок посередине ячейки или кнопки
func _center_icon(parent: Control, texture: Texture2D, icon_size: Vector2, color: Color) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.modulate = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_CENTER)
	rect.offset_left = -icon_size.x / 2.0
	rect.offset_top = -icon_size.y / 2.0
	rect.offset_right = icon_size.x / 2.0
	rect.offset_bottom = icon_size.y / 2.0
	parent.add_child(rect)
	return rect

func _button(parent: Control, active: bool) -> Button:
	var button := Button.new()
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.mouse_filter = MOUSE_FILTER_PASS
	_row_style(button, Color("493326") if active else Color("1e2639"), active)
	parent.add_child(button)
	return button

func _row_style(button: Button, bg: Color, active: bool) -> void:
	for state in ["normal", "hover", "pressed"]:
		var color := bg.lightened(0.10) if state == "hover" else bg.darkened(0.15) if state == "pressed" else bg
		var style := UiStyle.soft_style(color, ROW_RADIUS)
		if active:
			style.border_width_left = 3
			style.border_color = UiStyle.ORANGE
		button.add_theme_stylebox_override(state, style)

# Действие, потом перестройка; нажатие (или ошибку) доиграет новая кнопка с тем же ключом
func _press(action: Callable, key: String) -> void:
	pressed_key = key
	action.call()
	_rebuild()

func _play_effects(control: Control, key: String) -> void:
	if key == pressed_key:
		pending_effects.append([control, "press"])

func _play_pending_effects() -> void:
	for effect in pending_effects:
		var target: Variant = effect[0]
		if not is_instance_valid(target) or not target.is_inside_tree():
			continue
		if effect[1] == "press":
			UiJuice.press(target)
		else:
			target.modulate = UiJuice.ERROR_FLASH
			target.create_tween().tween_property(target, "modulate", Color.WHITE, UiJuice.SHAKE_TIME * 1.5)
	pending_effects.clear()

# ---------- перенос мышью (UI/Inventory/item_transfer.gd) ----------
# Для переноса окно — как окно ящика: get_drop_rect, get_hovered_item, deposit, withdraw и storage
# (get_items, get_free_space, remove). Положить можно только сырьё выбранного рецепта — во вход,
# уголь в печи — в топку; забрать — из ячейки, над которой курсор

func get_drop_rect() -> Rect2:
	if not window:
		return Rect2()
	var area := work.get_global_rect()
	# Перетаскивание проверяет прямоугольник панели независимо от mouse_filter.
	if power_bar:
		area.size.y -= _work_slot_size() + SLOT_GAP
	return area

# Куда прилетает предмет из кармана: его ячейка (запомнена до перестройки окна)
func get_drop_point(_item: String) -> Vector2:
	return last_drop_point if last_drop_point != Vector2.ZERO else get_drop_rect().get_center()

func get_hovered_item() -> String:
	if machine == null or not GameManager.is_mouse_in_window:
		return ""
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for cell in transfer_cells:
		if is_instance_valid(cell["Control"]) and cell["Control"].get_global_rect().has_point(mouse_pos):
			if not cell["Available"]:
				return ""
			hovered_kind = cell["Kind"]
			return cell["Item"]
	return ""

func get_items() -> Dictionary:
	var items: Dictionary = {}
	if machine == null:
		return items
	items = machine.output.duplicate()
	for item: String in machine.input:
		items[item] = items.get(item, 0) + machine.input[item]
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace and furnace.fuel_item != "":
		items[furnace.fuel_item] = items.get(furnace.fuel_item, 0) + furnace.fuel_count
	return items

func get_free_space(item: String) -> int:
	if machine == null:
		return 0
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace:
		return furnace.get_insert_space(item)
	return 9999 if machine.accepts_input(item) else 0

# Убрать из машины (стопку бросили в мир): сначала из ячейки под курсором
func remove(item: String, count: int) -> void:
	if _take_from_machine(item, count) > 0:
		_after_transfer(item, "")

# Из кармана во вход (уголь печи — в топку): сколько легло. Не подходит — подсветка и надпись
func deposit(item: String, count: int = -1) -> int:
	if machine == null:
		return 0
	var have: int = _get_pocket_amount(item)
	var amount_to_move: int = have if count < 0 else mini(count, have)
	var furnace: StoneFurnace = machine as StoneFurnace
	var to_fuel: bool = furnace != null and _is_fuel(item)
	var moved: int = furnace.put_fuel(item, amount_to_move) if to_fuel else machine.put_input(item, amount_to_move)
	if moved <= 0:
		if not to_fuel and not machine.accepts_input(item):
			GameManager.show_text(GameManager.settings.menu_text("Не подходит", "Not used here"), machine.global_position, GameManager.TEXT_BAD)
			# Рецепт не выбран — подсвечиваем способы.
			if selected == "" and not machine.auto_pick:
				error_key = "methods"
				_rebuild()
		return 0
	EventBus.remove_item_from_inventory.emit(item, moved)
	var kind: String = "fuel" if to_fuel else "in"
	# Куда прилетит иконка (UI/Inventory/item_transfer.gd) — ячейка, куда лёг предмет, пока окно не перестроилось
	last_drop_point = _get_cell_center(kind, item)
	_after_transfer(item, kind)
	return moved

# Из машины в карман, сколько влезет: сколько ушло
func withdraw(item: String, count: int = -1) -> int:
	var stored: int = get_items().get(item, 0)
	if stored <= 0:
		return 0
	var moved: int = mini(stored if count < 0 else mini(count, stored), _pocket().get_free_space(item) if _pocket() else 0)
	if moved <= 0:
		GameManager.show_text("Inventory full", GameManager.player.global_position, GameManager.TEXT_BAD)
		return 0
	var kind: String = hovered_kind
	moved = _take_from_machine(item, moved)
	EventBus.add_item_to_inventory.emit(item, moved)
	_after_transfer(item, kind)
	return moved

# Забрать из ячейки, над которой курсор (вход, выход или топка), остальное — из другой
func _take_from_machine(item: String, count: int) -> int:
	var taken: int = 0
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace and hovered_kind == "fuel":
		taken = furnace.take_fuel(item, count)
	elif hovered_kind == "in":
		taken = machine.take_input(item, count)
		taken += machine.extract_item(item, count - taken)
	else:
		taken = machine.extract_item(item, count)
		taken += machine.take_input(item, count - taken)
	return taken

# После переноса обновляются буферы и подсветка количества в рецептах.
func _after_transfer(item: String, kind: String) -> void:
	pressed_key = "%s:%s" % [kind if kind != "" else hovered_kind, item]
	refresh()

func _get_cell_center(kind: String, item: String) -> Vector2:
	for cell in transfer_cells:
		var matches_item: bool = cell["Item"] == item or (kind == "fuel" and cell["Item"] == "")
		if cell["Kind"] == kind and matches_item and is_instance_valid(cell["Control"]):
			return cell["Control"].get_global_rect().get_center()
	return get_drop_rect().get_center()

# ---------- действия ----------

func _view(product: String) -> void:
	viewed_product = product

func _choose_recipe(recipe: String) -> void:
	if get_recipes().has(recipe):
		_press(_pick.bind(recipe), "method:" + recipe)

func _clear_recipe() -> void:
	machine.stop()
	machine.progress_recipe = ""
	selected = ""

func _pick(recipe: String) -> void:
	var blockers: Array[String] = _get_blockers(recipe)
	if recipe != machine.auto_recipe and not blockers.is_empty():
		error_key = "method:" + recipe
		flash_items = blockers
		return
	if machine.progress_recipe != recipe:
		machine.progress = 0.0
		machine.progress_recipe = ""
	machine.select_recipe(recipe)
	selected = recipe
	viewed_product = get_product(recipe)
