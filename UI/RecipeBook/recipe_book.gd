extends Control

signal item_selected(target: String)
signal history_back
signal tab_selected(power: bool)

const Chart = preload("res://UI/Statistics/statistics.gd")
const Station = preload("res://UI/StationWindow/station_window.gd")
const BLUE := Chart.BLUE
const PERIODS := [30, 60, 300]
const TYPES := ["Material", "Component", "Building"]
var is_open := false
var energy := false
var item := ""
var period := 60
var history := []
var reverse := false
var category := 0
var return_to_station: Callable
var report: Dictionary
var names := []
var periods: Dictionary
var tab_buttons: Array[Button]
var cost_counts: Dictionary
var built := {}
var working := {}
var grid_now := Vector2.ZERO
var installed_watts := 0.0
var grid_numbers: Array[Label] = []
var last_item := ""
var last_path := []
var last_reverse := false
var direction_buttons: Array[Button]
var clock: Texture2D
var fluids := {}
var machine_list: ScrollContainer
var stock: Label
var panel: PanelContainer
var list_panel: VBoxContainer
var page_panel: VBoxContainer
var search_field: LineEdit
var categories: HBoxContainer
var list_scroll: ScrollContainer
var catalog: VBoxContainer
var navigation: HBoxContainer
var metrics: HBoxContainer
var chart: Chart
var machines: VBoxContainer
var recipe_tabs: HBoxContainer
var recipes: VBoxContainer
var cost_panel: VBoxContainer
var rows := {}
var last_second := -1

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func _title(key: String) -> String:
	if key == "":
		return _t("Энергосеть", "Power grid")
	if key == "Water":
		return _t("Вода", "Water")
	if key == "Steam":
		return _t("Пар", "Steam")
	return UiStyle.item_title(key)

func _ready() -> void:
	hide()
	clock = UiStyle.make_pixel_texture(Station.CLOCK, UiStyle.LIGHT, 2)
	fluids.Steam = UiStyle.make_pixel_texture(Station.STEAM, UiStyle.LIGHT, 2)
	fluids.Water = UiStyle.make_pixel_texture(PackedStringArray(["...X...", "..XXX..", "..XXX..", ".XXXXX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX.."]), BLUE, 2)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	add_to_group("ui_windows")
	add_to_group("modal_ui_windows")
	EventBus.statistics_requested.connect(_open_tab)
	EventBus.engineer_item_requested.connect(open_engineer_item)
	EventBus.station_opened.connect(func(_m: Node) -> void: close(false))
	EventBus.map_view_changed.connect(func(active: bool) -> void:
		if active: close(false))
	EventBus.stage_opened.connect(func(_s: String) -> void:
		if is_open: _refresh(true))
	EventBus.inventory_changed.connect(func() -> void:
		if is_open: _refresh_stock())
	item_selected.connect(open_item)
	history_back.connect(go_back)
	tab_selected.connect(_open_tab)

func _open_tab(power: bool) -> void:
	if power != energy or not is_open:
		open("", power)

func open_engineer_item(target: String) -> void:
	if Database.items.has(target) or fluids.has(target):
		if is_open and not energy:
			open_item(target)
		else:
			open(target)

func open(target := "", power := false) -> void:
	if GameManager.camera.is_map_view or get_tree().paused:
		return
	if not is_open:
		if GameManager.is_modal_ui_open() or GameManager.is_typing():
			return
		if GameManager.item_transfer:
			GameManager.item_transfer.cancel()
		var station: Control = GameManager.station_window
		if station and station.is_open():
			return_to_station = station.get_return_action()
			station.close()
		for other in get_tree().get_nodes_in_group("ui_windows"):
			if other != self and other.is_visible_in_tree() and other.has_method("close"):
				other.close()
		GameManager.buildings.set_build_item("")
		get_node("../TopBar").close_list()
	if is_open and not energy:
		_remember()
	is_open = true
	show()
	energy = power
	item = target if power or not target.is_empty() else last_item
	var restore := not energy and target.is_empty()
	history = last_path.duplicate() if restore else []
	reverse = restore and last_reverse
	category = maxi(0, _category(item))
	_build()
	_refresh(true)

func _remember() -> void:
	last_item = item
	last_path = history.duplicate()
	last_reverse = reverse

func close(resume := true) -> void:
	if not is_open:
		return
	if not energy:
		_remember()
	is_open = false
	hide()
	search_field.release_focus()
	if resume and return_to_station.is_valid():
		return_to_station.call_deferred()
	return_to_station = Callable()

func _input(event: InputEvent) -> void:
	if is_open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var bar := get_node("../TopBar")
		if bar.energy_at(event.position):
			get_viewport().set_input_as_handled()
			_open_tab(true)
			return
		if bar.get_node("EngineerBook").get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()
			_open_tab(false)
			return
	if is_open and search_field.has_focus():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			search_field.release_focus()
			get_viewport().set_input_as_handled()
		return
	if GameManager.is_typing():
		return
	if event.is_action_pressed("factory_stats") or event.is_action_pressed("crafting_menu"):
		if is_open and not energy:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif is_open:
		if event.is_action_pressed("ui_cancel"):
			close()
		elif event.is_action_pressed("map_view"):
			close(false)
			return
		elif GameManager.settings.is_inventory_pressed(event):
			close(false)
			GameManager.player_inventory_ui.set_expanded(true)
		elif not event is InputEventKey:
			return
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not panel.get_global_rect().has_point(event.global_position):
			close()

func _process(_delta: float) -> void:
	if is_open and last_second != floori(GameManager.save_manager.play_seconds):
		_refresh(false)
	elif is_open and energy and item.is_empty():
		# Меняем только цифры, без пересборки графика и списка при скачках нагрузки.
		var current := _grid_power()
		if not current.is_equal_approx(grid_now):
			grid_now = current
			grid_numbers[0].text = _num(current.x) + _unit()
			grid_numbers[1].text = _num(current.y) + _unit()
			_balance(grid_numbers[2], current)
			if rows.has(""):
				_row_value("")

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _box(parent: Control, vertical := false, gap := 6) -> BoxContainer:
	var box: BoxContainer
	if vertical:
		box = VBoxContainer.new()
	else:
		box = HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _scroll(parent: Control, height := 0) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = height
	if height == 0: scroll.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(scroll)
	return _box(scroll, true, 3)

func _label(parent: Control, caption: String, tint := UiStyle.WHITE, role: StringName = &"Label", stretch := false) -> Label:
	var label := Label.new()
	UiText.apply(label, role)
	label.text = caption
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", tint)
	if stretch:
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, action: Callable, active := false, width := 0) -> Button:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	UiText.apply(b, &"Button")
	b.text = caption
	b.custom_minimum_size = Vector2(width, 31)
	b.add_theme_stylebox_override("normal", UiStyle.soft_style(UiStyle.NAVY_3 if active else UiStyle.NAVY_2, 3, UiStyle.ORANGE if active else UiStyle.NAVY_2, 1))
	for state in ["hover", "pressed"]:
		b.add_theme_stylebox_override(state, UiStyle.soft_style(UiStyle.NAVY_3, 3, UiStyle.LIGHT, 1))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _icon(parent: Control, key: String, extent := 26) -> void:
	_texture(parent, fluids[key] if fluids.has(key) else Database.get_item_icon(key), extent)

func _texture(parent: Control, texture: Texture2D, extent: int) -> void:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(extent, extent)
	icon.texture_filter = TEXTURE_FILTER_NEAREST
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(icon)

func _recipe_arrow(parent: Control, extent := 16) -> void:
	var arrow := UiIcons.make_icon(parent, "recipe_arrow", Vector2.ZERO, UiStyle.LIGHT, extent)
	arrow.custom_minimum_size = arrow.size
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

func _inner(b: Button) -> HBoxContainer:
	var inner := _box(b)
	inner.mouse_filter = MOUSE_FILTER_IGNORE
	inner.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 6)
	inner.offset_top = 1
	inner.offset_bottom = -1
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	return inner

func _build() -> void:
	_clear(self)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_PASS
	panel = PanelContainer.new()
	center.add_child(panel)
	panel.custom_minimum_size = Vector2(956, 580)
	var style := UiStyle.soft_style(UiStyle.SOFT_WINDOW, 5, UiStyle.SOFT_EDGE, 2)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	var body := _box(panel, true, 10)
	var top := _box(body)
	tab_buttons.clear()
	tab_buttons.append(_button(top, _t("Предметы", "Items"), tab_selected.emit.bind(false), not energy, 155))
	tab_buttons.append(_button(top, _t("Энергосеть", "Power grid"), tab_selected.emit.bind(true), energy, 155))
	var heading := _label(top, _t("Книга инженера", "Engineer's book"), UiStyle.LIGHT, &"Heading", true)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	periods.clear()
	for p: int in PERIODS:
		var caption := _t("30 с", "30 s") if p == 30 else str(roundi(p / 60.0)) + _t(" мин", " min")
		periods[p] = _button(top, caption, _period.bind(p), period == p, 73)
	var dismiss := _button(top, "", close, false, 32)
	UiIcons.set_close_icon(dismiss)
	var columns := _box(body, false, 14)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	list_panel = _box(columns, true)
	list_panel.custom_minimum_size.x = 332
	list_panel.size_flags_horizontal = SIZE_FILL
	search_field = UiStyle.make_search_field(list_panel, Rect2(), _t("Поиск", "Search"))
	search_field.custom_minimum_size.y = 32
	search_field.clear_button_enabled = true
	search_field.add_theme_constant_override("minimum_character_width", 2)
	for state in ["normal", "focus"]:
		search_field.get_theme_stylebox(state).content_margin_left = 31
	UiIcons.make_icon(search_field, "search", Vector2(7, 7), UiStyle.LIGHT)
	search_field.text_changed.connect(func(_q: String) -> void:
		list_scroll.scroll_vertical = 0
		_catalog())
	categories = _box(list_panel, false, 3)
	categories.visible = not energy
	catalog = _scroll(list_panel)
	list_scroll = catalog.get_parent()
	page_panel = _box(columns, true, 7)
	navigation = _box(page_panel)
	metrics = _box(page_panel)
	chart = Chart.new()
	chart.custom_minimum_size.y = 170 if energy else 114
	page_panel.add_child(chart)
	machines = _scroll(page_panel, 0 if energy else 105)
	machine_list = machines.get_parent()
	cost_panel = _box(page_panel, true)
	recipe_tabs = _box(page_panel)
	recipes = _scroll(page_panel)
	recipe_tabs.visible = not energy
	recipes.get_parent().visible = not energy

func _period(value: int) -> void:
	period = value
	for p: int in periods:
		var style: StyleBoxFlat = periods[p].get_theme_stylebox("normal")
		style.border_color = UiStyle.ORANGE if p == value else UiStyle.NAVY_2
		style.bg_color = UiStyle.NAVY_3 if p == value else UiStyle.NAVY_2
	_refresh(false)

func _category(key: String) -> int:
	if fluids.has(key):
		return 0
	return TYPES.find(Database.items.get(key, {}).get("Type", ""))

func _unit() -> String:
	return _t(" Вт", " W") if energy else _t("/мин", "/min")

func _num(value: float) -> String:
	return ("%.1f" % snappedf(value, 0.1)).trim_suffix(".0")

func _balance(label: Label, pair: Vector2) -> void:
	var net := snappedf(pair.x - pair.y, 0.1)
	label.text = ("+" if net > 0 else "") + _num(net) + _unit()
	label.add_theme_color_override("font_color", UiStyle.GREEN if net > 0 else UiStyle.RED if net < 0 else UiStyle.LIGHT)

# Последний расчёт сети, включая заряд батарей и дефицит. История остаётся за период.
func _grid_power() -> Vector2:
	var current := Vector2.ZERO
	for grid in GameManager.buildings.networks:
		current += Vector2(grid.supply * grid.usage, grid.demand * grid.satisfaction)
	return current

# У генератора несколько видов топлива, но одновременно горит только один.
func _rated_power(device: Building) -> float:
	if device is SteamTurbine:
		return device.max_output
	if device is SolarPanel:
		return device.power_output
	var rated := 0.0
	if device is Generator:
		for recipe: Dictionary in Database.craftings.values():
			if recipe.Station == device.station:
				rated = maxf(rated, recipe.get("Power", 0.0))
	return rated

func _refresh(rebuild: bool) -> void:
	last_second = floori(GameManager.save_manager.play_seconds)
	report = GameManager.buildings.history.report("power" if energy else "items", period)
	var next := []
	if energy:
		grid_now = _grid_power()
		installed_watts = 0.0
		for grid in GameManager.buildings.networks:
			for device in grid.members:
				installed_watts += _rated_power(device)
				if not device is RobotArm and not device is Storage and not report.rates.has(device.item_name):
					report.rates[device.item_name] = Vector2.ZERO
		next = report.rates.keys()
		next.sort()
		if item != "" and not next.has(item):
			item = ""
			rebuild = true
	else:
		built.clear()
		working.clear()
		for device in GameManager.buildings.get_placed_buildings():
			built[device.item_name] = built.get(device.item_name, 0) + 1
			if device is Machine:
				working[device.item_name] = working.get(device.item_name, 0) + int(device.is_working)
		built["Pipe"] = GameManager.buildings.pipes.size()
		for key: String in Database.items:
			if not key.contains("#") and _category(key) >= 0 and Database.is_item_open(key):
				next.append(key)
		for fluid: String in fluids:
			if report.rates.has(fluid) or Database.is_item_open("Boiler"):
				next.append(fluid)
		if item.is_empty() and not next.is_empty():
			item = next[0]
			for key: String in next:
				if report.rates.has(key):
					item = key
					break
			category = _category(item)
	if rebuild or names != next:
		names = next
		_catalog()
		_card()
	else:
		for key: String in rows:
			_row_value(key)
		_stats()

func _row_value(key: String) -> void:
	if not energy and _category(key) == 2:
		rows[key].text = "×" + str(built.get(key, 0))
	else:
		_balance(rows[key], grid_now if key == "" else report.rates.get(key, Vector2.ZERO))

func _choose(index: int) -> void:
	category = index
	search_field.clear()
	search_field.release_focus()
	_catalog()
	list_scroll.scroll_vertical = 0

func _catalog() -> void:
	rows.clear()
	_clear(categories)
	_clear(catalog)
	var query := search_field.text.strip_edges().to_lower()
	var titles := [_t("Материалы", "Materials"), _t("Детали", "Parts"), _t("Механизмы", "Machines")]
	for i in 3:
		_button(categories, titles[i], _choose.bind(i), query.is_empty() and category == i, 108)
	var entries := names.duplicate()
	if energy:
		entries.push_front("")
	for key: String in entries:
		if query.is_empty():
			if not energy and _category(key) != category:
				continue
		elif not (_title(key) + " " + key).to_lower().contains(query):
			continue
		var b := _button(catalog, "", item_selected.emit.bind(key), key == item)
		b.custom_minimum_size.y = 37
		var line := _inner(b)
		if key != "":
			_icon(line, key, 28)
		_label(line, _title(key), UiStyle.WHITE, &"ListItem", true)
		rows[key] = _label(line, "", UiStyle.LIGHT, &"Metric" if energy else &"Label")
		_row_value(key)
	if rows.is_empty():
		_label(catalog, _t("Нет совпадений", "No matches"), UiStyle.LIGHT)

func open_item(target: String) -> void:
	if energy:
		item = "" if item == target else target
	elif item != target:
		history.append([item, reverse, search_field.text, list_scroll.scroll_vertical, recipes.get_parent().scroll_vertical])
		item = target
		reverse = false
	else:
		return
	if not rows.has(item):
		search_field.clear()
	_navigate()

func go_back() -> void:
	if not history.is_empty():
		_back_to(history.size() - 1)

func _back_to(index: int) -> void:
	var old: Array = history[index]
	history.resize(index)
	item = old[0]
	reverse = old[1]
	search_field.text = old[2]
	_navigate()
	list_scroll.set_deferred("scroll_vertical", old[3])
	recipes.get_parent().set_deferred("scroll_vertical", old[4])

func _navigate() -> void:
	category = maxi(0, _category(item))
	search_field.release_focus()
	_catalog()
	_card()

func _card() -> void:
	_clear(navigation)
	if not history.is_empty():
		_button(navigation, _t("< Назад", "< Back"), history_back.emit, false, 80)
		for i in range(maxi(0, history.size() - 2), history.size()):
			var caption := _title(history[i][0])
			var width := UiText.width(&"Caption", caption)
			var link := _button(navigation, "", _back_to.bind(i), false, mini(116, ceili(width) + 12))
			link.tooltip_text = caption
			if width <= 104:
				_label(_inner(link), caption, UiStyle.LIGHT, &"Caption")
			else:
				_icon(_inner(link), history[i][0], 24)
			_label(navigation, ">", UiStyle.STEEL)
	if item != "":
		_icon(navigation, item, 30)
	_label(navigation, _title(item), UiStyle.WHITE, &"Heading", true)
	stock = _label(navigation, "", UiStyle.LIGHT, &"Caption")
	stock.visible = history.is_empty()
	_stats()
	_recipe_page()
	if rows.has(item):
		_reveal_selected.call_deferred()

func _reveal_selected() -> void:
	if is_open and rows.has(item):
		list_scroll.ensure_control_visible(rows[item].get_parent().get_parent())

func _stats() -> void:
	var building := not energy and _category(item) == 2
	chart.visible = not building
	machine_list.visible = not building
	grid_numbers.clear()
	_clear(metrics)
	if building:
		var total: int = built.get(item, 0)
		_label(metrics, _t("Построено на карте: %d шт.", "Built on map: %d") % total, UiStyle.WHITE, &"Label", true)
		if working.has(item):
			var active: int = working[item]
			_label(metrics, _t("Активно: %d", "Active: %d") % active, UiStyle.GREEN if active else UiStyle.LIGHT)
			_label(metrics, "/", UiStyle.STEEL)
			_label(metrics, _t("Простой: %d", "Idle: %d") % (total - active), UiStyle.LIGHT)
		return
	var meter = GameManager.buildings.history
	chart.update_series(meter, item, period, report.seconds, _unit(), energy)
	var overview := energy and item.is_empty()
	var pair: Vector2 = grid_now if overview else report.rates.get(item, Vector2.ZERO)
	var captions := [_t("Производство", "Production"), _t("Потребление", "Consumption"), _t("Баланс", "Balance")]
	for i in 3:
		var col := _box(metrics, true, 1)
		var tint: Color = [BLUE, UiStyle.ORANGE, UiStyle.LIGHT][i]
		_label(col, captions[i], tint, &"MetricName")
		var value := _box(col) if overview and i == 0 else col
		var number := _label(value, "", tint, &"Metric")
		if overview:
			grid_numbers.append(number)
		if i == 2:
			_balance(number, pair)
		else:
			number.text = _num(pair[i]) + _unit()
		if overview and i == 0:
			col.custom_minimum_size.x = 266
			_label(value, _t("(макс. %s)", "(max. %s)") % (_num(installed_watts) + _unit()), UiStyle.LIGHT, &"Caption")
	var sources := {}
	if energy:
		if item.is_empty():
			stock.text = _t("Сейчас", "Now")
			for key: String in names:
				sources[key] = {name = key, rate = report.rates[key]}
		else:
			sources = meter.machine_rates(item, period, true)
			for grid in GameManager.buildings.networks:
				for device in grid.members:
					if device.item_name == item:
						_include_idle(sources, device)
			var side := 0 if pair.x > pair.y else 1
			var share: float = pair[side] / report.grid[side] if report.grid[side] > 0 else 0.0
			stock.text = _t("Доля  ", "Share  ") + _num(share * 100) + "%"
	else:
		sources = meter.machine_rates(item, period)
		var count := 0
		for device in GameManager.buildings.get_placed_buildings():
			if device is Storage:
				count += device.get_stock(item)
			elif not sources.has(device.get_instance_id()) and _handles_item(device):
				_include_idle(sources, device)
		if not fluids.has(item):
			stock.text = _t("На складах  ", "In storage  ") + str(count)
	_machine_rows(sources)

# Простой не добавляет событий. Учитываем фильтр даже при полном выходе.
func _handles_item(device: Building) -> bool:
	if device is Drill:
		return device.get_ore() == item
	if device is WaterPump:
		return item == "Water"
	if device is SteamTurbine:
		return item == "Steam"
	if device is Boiler and fluids.has(item):
		return true
	if device.item_name == "Forestry":
		return item == "Wood"
	if not device is Machine:
		return false
	if device is StoneFurnace and item in [device.fuel_item, device.burning_item]:
		return true
	var recipe: String = device.auto_recipe if device.queue.is_empty() else device.queue[0].Recipe
	if recipe == "" and device.progress > 0:
		recipe = device.progress_recipe
	return Database.craftings.has(recipe) and (Database.get_recipe_result(recipe) == item or Database.craftings[recipe].Ingredients.has(item))

func _include_idle(sources: Dictionary, device: Building) -> void:
	var id := device.get_instance_id()
	if not sources.has(id):
		sources[id] = {name = device.item_name, cell = device.cell, rate = Vector2.ZERO}

func _machine_order(a: Dictionary, b: Dictionary) -> bool:
	var a_group := 0 if a.rate.x > 0 else 1 if a.rate.y > 0 else 2
	var b_group := 0 if b.rate.x > 0 else 1 if b.rate.y > 0 else 2
	if a_group != b_group:
		return a_group < b_group
	if a.name != b.name:
		return a.name < b.name
	return a.get("cell", Vector2i.ZERO) < b.get("cell", Vector2i.ZERO)

func _machine_rows(sources: Dictionary) -> void:
	_clear(machines)
	if energy and not sources.is_empty() and report.seconds > 0:
		_label(machines, _t("Среднее за %d с", "Average over %d s") % report.seconds, UiStyle.LIGHT, &"Caption")
	var ordered := sources.values()
	ordered.sort_custom(_machine_order)
	for row: Dictionary in ordered:
		var line := _box(machines, false, 9)
		_icon(line, row.name, 24)
		_label(line, _title(row.name), UiStyle.WHITE, &"ListItem", true)
		if row.has("cell"):
			_label(line, str(row.cell), UiStyle.LIGHT, &"Label")
		for i in 2:
			var tint := UiStyle.LIGHT if row.rate[i] == 0 else BLUE if i == 0 else UiStyle.ORANGE
			var number := _label(line, _num(row.rate[i]) + _unit(), tint, &"Metric" if energy else &"MinuteRate")
			number.custom_minimum_size.x = 102
			number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if sources.is_empty():
		_label(machines, _t("Нет активных машин", "No active machines"), UiStyle.LIGHT)

func _refresh_stock() -> void:
	for count: Label in cost_counts:
		var part: String = cost_counts[count]
		var available: int = GameManager.player.inventory.get_amount(part)
		var need: int = Database.get_build_cost(item)[part]
		count.text = "%d / %d" % [available, need]
		count.add_theme_color_override("font_color", UiStyle.GREEN if available >= need else UiStyle.RED)

func _link(line: Control, key: String, amount := 0) -> Button:
	var width := 40 if amount == 0 else 56 + 8 * str(amount).length()
	var b := _button(line, "", item_selected.emit.bind(key), false, width)
	b.custom_minimum_size.y = 36
	var content := _inner(b)
	content.add_theme_constant_override("separation", 3)
	_icon(content, key, 28)
	b.tooltip_text = _title(key)
	b.set_meta("item", key)
	if amount:
		_label(content, "×" + str(amount), UiStyle.WHITE, &"Label")
	return b

func _construction(cost: Dictionary) -> void:
	var layout := _box(cost_panel, false, 12)
	var preview := _box(layout, true)
	preview.size_flags_horizontal = SIZE_FILL
	preview.custom_minimum_size.x = 142
	preview.alignment = BoxContainer.ALIGNMENT_CENTER
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiStyle.soft_style(UiStyle.SOFT_SECTION, 4))
	preview.add_child(frame)
	var picture := _box(frame, true)
	_icon(picture, item, 88)
	var footprint := Database.get_building_size(item)
	var size_label := _label(picture, "%d × %d" % [footprint.x, footprint.y], UiStyle.LIGHT, &"Label")
	size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var parts := _box(layout, true, 3)
	var captions := _box(parts)
	_label(captions, _t("Строительство", "Construction"), UiStyle.WHITE, &"Category", true)
	_label(captions, _t("Инвентарь / Цена", "Inventory / Cost"), UiStyle.LIGHT, &"Caption")
	for key: String in cost:
		var button := _button(parts, "", item_selected.emit.bind(key))
		var content := _inner(button)
		_icon(content, key)
		_label(content, _title(key), UiStyle.WHITE, &"ListItem", true)
		cost_counts[_label(content, "", UiStyle.LIGHT, &"Label")] = key
	_refresh_stock()

func _direction(value: bool) -> void:
	reverse = value
	_recipe_page()

func _recipe_page() -> void:
	cost_counts.clear()
	direction_buttons.clear()
	_clear(cost_panel)
	_clear(recipe_tabs)
	_clear(recipes)
	recipes.get_parent().scroll_vertical = 0
	var building := not energy and _category(item) == 2
	cost_panel.visible = building
	recipe_tabs.visible = not energy and not building
	if energy:
		return
	if building:
		var cost := Database.get_build_cost(item)
		if not cost.is_empty():
			_construction(cost)
		var methods := _get_station_recipes(item)
		if not methods.is_empty():
			_label(cost_panel, _t("Рецепты", "Recipes"), UiStyle.LIGHT, &"Category")
			for recipe: String in methods:
				_recipe_row(recipe)
		else:
			_building_sources()
		return
	for side: bool in [false, true]:
		var button := _button(recipe_tabs, "", _direction.bind(side), reverse == side, 86)
		button.custom_minimum_size.y = 36
		direction_buttons.append(button)
		var inner := _inner(button)
		if not side:
			_recipe_arrow(inner)
		_icon(inner, item, 28)
		if side:
			_recipe_arrow(inner)
	if not reverse:
		_sources()
	for recipe: String in (_get_recipes_using(item) if reverse else _get_recipes_making(item)):
		_recipe_row(recipe)
	if recipes.get_child_count() == 0:
		_label(recipes, _t("Нет рецептов", "No recipes"), UiStyle.LIGHT)

func _building_sources() -> void:
	# Машины без записи в Database.craftings получают реальные источники.
	if item in ["Forestry", "Electric Drill", "Water Pump"]:
		for key: String in names:
			if item == "Forestry" and key == "Wood" or item == "Water Pump" and key == "Water" or item == "Electric Drill" and not _deposit(key).is_empty():
				_source_row(key, item)

func _deposit(key: String) -> Dictionary:
	for deposit: Dictionary in Database.deposits.values():
		if deposit.Drop == key:
			return deposit
	return {}

func _sources() -> void:
	if not _deposit(item).is_empty():
		_source_row(item, "Electric Drill")
	elif item == "Wood":
		_source_row(item, "Forestry")
	elif item == "Water":
		_source_row(item, "Water Pump")
	elif item == "Steam" and Database.is_item_open("Boiler"):
		for recipe: String in _get_station_recipes("Boiler"):
			_recipe_row(recipe)

func _source_row(key: String, source: String) -> void:
	var line := _box(recipes)
	var deposit := _deposit(key)
	if not deposit.is_empty():
		var tile := AtlasTexture.new()
		tile.atlas = load(Deposits.ATLAS)
		tile.region = Rect2(Vector2(deposit.SingleAtlas[0]) * 16, Vector2(16, 16))
		_texture(line, tile, 32)
		_label(line, _t("Залежь", "Deposit"), UiStyle.LIGHT, &"Label")
	elif key == "Wood":
		_label(line, _t("Дерево", "Tree"), UiStyle.LIGHT, &"Label")
	else:
		_label(line, _t("Берег", "Shore"), UiStyle.LIGHT, &"Label")
	if Database.is_item_open(source):
		_link(line, source)
		_label(line, _title(source), UiStyle.LIGHT, &"ListItem")
	_recipe_arrow(line)
	_link(line, key)
	_label(line, _title(key), UiStyle.WHITE, &"ListItem", true)

func _recipe_row(recipe: String) -> void:
	var row := _box(recipes, false, 5)
	row.set_meta("recipe", recipe)
	var data: Dictionary = Database.craftings[recipe]
	var station := CraftingLogic.get_station_name(data.Station)
	_link(row, station)
	var title := _label(row, _title(station), UiStyle.LIGHT, &"ListItem", true)
	title.custom_minimum_size.x = 76
	for key: String in data.Ingredients:
		_link(row, key, data.Ingredients[key])
	var seconds := float(data.get("Time", 1.0))
	var steam := roundi(float(data.get("Power", 0)) * seconds / FluidNetwork.STEAM_ENERGY)
	if station == "Boiler":
		_link(row, "Water", steam)
	var timing := _box(row, true, 0)
	timing.size_flags_horizontal = SIZE_FILL
	timing.custom_minimum_size.x = 64
	timing.alignment = BoxContainer.ALIGNMENT_CENTER
	_recipe_arrow(timing, 15)
	var time := _box(timing, false, 3)
	time.alignment = BoxContainer.ALIGNMENT_CENTER
	_texture(time, clock, 12)
	_label(time, _num(seconds) + _t(" с", " s"), UiStyle.LIGHT, &"CycleTime")
	var result := Database.get_recipe_result(recipe)
	if result != "":
		_link(row, result, Database.get_recipe_amount(recipe))
	elif station == "Boiler":
		_link(row, "Steam", steam)
	else:
		_label(row, str(roundi(data.Power)) + _t(" Вт", " W"), UiStyle.YELLOW).custom_minimum_size.x = 64

func _has_station(recipe: String) -> bool:
	var station: String = CraftingLogic.get_station_name(Database.craftings[recipe]["Station"])
	var result := Database.get_recipe_result(recipe)
	return Database.items.has(station) and Database.is_item_open(station) and _category(result) != 2

func _get_recipes_making(target: String) -> Array[String]:
	var result: Array[String] = []
	# Строительство оплачивается отдельно от рецептов.
	if not Database.is_item_open(target) or Database.items.get(target, {}).has("Category"):
		return result
	for recipe in Database.craftings:
		if Database.get_recipe_result(recipe) == target and _has_station(recipe) and Database.is_recipe_open(recipe):
			result.append(recipe)
	return result

func _get_recipes_using(target: String) -> Array[String]:
	var result: Array[String] = []
	for recipe in Database.craftings:
		var data: Dictionary = Database.craftings[recipe]
		var uses: bool = data.Ingredients.has(target) or (target == "Water" and data.Station == "Boiler")
		if uses and _has_station(recipe) and Database.is_recipe_open(recipe):
			result.append(recipe)
	return result

func _get_station_recipes(station: String) -> Array[String]:
	var result: Array[String] = []
	for recipe in Database.craftings:
		if CraftingLogic.get_station_name(Database.craftings[recipe]["Station"]) == station and _has_station(recipe) and Database.is_recipe_open(recipe):
			result.append(recipe)
	return result
