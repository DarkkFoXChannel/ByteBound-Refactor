extends Control

# Верхняя панель сводки, как в Captain of Industry: одна парящая панель по центру сверху, в ней разделы
# «белый значок + число» — энергия, процессы сети, склад сети — и колокольчик тревог последним. Раздел
# появляется, когда до него доходит игра: энергия — с первой постройкой на энергии, процессы — с первым CPU,
# склад — с первым накопителем. Подробности — в подсказке при наведении. Колокольчик: сколько построек
# требуют игрока (Building.get_alert); щелчок — список, наведение на строку подсвечивает постройку в мире,
# щелчок — следить за ней: рамка мигает, а если постройка за экраном — стрелка у края с расстоянием.
# Решилась проблема — слежка снимается

const TOP: float = UiStyle.HUD_CORNER.y
const HEIGHT: float = UiStyle.HUD_BUTTON_SIZE
const PAD: float = 8.0
const ICON_SIZE: float = UiIcons.SIZE
const ICON_GAP: float = 6.0
const REFRESH_TIME: float = 0.25
const LIST_WIDTH: float = 300.0
const ROW_HEIGHT: float = 28.0
const MAX_ROWS: int = 10
const WARN: Color = Color("f2c224")
const DIM: Color = UiStyle.STEEL
const HOVER: Color = Color(1, 1, 1, 0.08)
const EDGE_MARGIN: float = 40.0
const BADGE_SIZE: float = 26.0
const OUTLINE: Color = Color("131327")
const TEXT_SETTINGS: LabelSettings = preload("res://UI/Theme/text.tres")

# Единая панель; разделы — её дети
var panel: Panel = null
var summary: HBoxContainer
# Разделы сводки по id: {Section, Icon, Label, Bar (полоска заряда), Hover, Divider, Tip (текст подсказки)}
var sections: Dictionary = {}
var order: Array[String] = []
var bell: Control = null
var bell_icon: TextureRect = null
var bell_count: Label = null
# Тревоги: [[постройка, текст], ...]
var alerts: Array = []
var alerts_shown: Array = []
var list_panel: Panel = null
var tip: Panel = null
var hovered_section: String = ""
var tracked: Building = null
var hovered_alert: Building = null
var refresh_timer: float = REFRESH_TIME

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	EventBus.map_view_changed.connect(func(is_map: bool) -> void: visible = not is_map)
	panel = Panel.new()
	panel.add_theme_stylebox_override("panel", UiStyle.floating_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	center.offset_top = TOP
	center.offset_bottom = TOP + HEIGHT
	center.mouse_filter = MOUSE_FILTER_IGNORE
	center.add_child(panel)
	summary = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 0)
	panel.add_child(summary)
	summary.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bell_section: Dictionary = _make_section("bell", "alerts", UiStyle.RED)
	bell = bell_section["Section"]
	bell_icon = bell_section["Icon"]
	bell_count = bell_section["Label"]
	bell.gui_input.connect(_on_bell_input)
	var book := _shortcut("EngineerBook", 1, false)
	UiStyle.make_pixel_icon(book, PackedStringArray([
		"XXX...XXX", "X..X.X..X", "X..XXX..X", "X...X...X",
		"X...X...X", "X...X...X", "XXXX.XXXX", "....X...."
	]), Vector2(5, 6), Color("62d4d0"))
	var stats := _shortcut("Statistics", 2, true)
	stats.draw.connect(func() -> void:
		for i in 3:
			stats.draw_rect(Rect2(6 + i * 6, 16 - i * 4, 4, 6 + i * 4), UiStyle.GREEN)
	)
	_layout()

func _shortcut(id: String, index: int, energy: bool) -> Button:
	var stats := Button.new()
	stats.name = id
	stats.focus_mode = Control.FOCUS_NONE
	stats.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	stats.size = Vector2.ONE * HEIGHT
	stats.position = UiStyle.HUD_CORNER + Vector2.RIGHT * index * UiStyle.HUD_BUTTON_STEP
	stats.add_theme_stylebox_override("normal", UiStyle.floating_style())
	stats.add_theme_stylebox_override("hover", UiStyle.floating_style(UiStyle.NAVY_3, 0.96, UiStyle.STEEL))
	stats.add_theme_stylebox_override("pressed", UiStyle.floating_style(UiStyle.NAVY_2, 1, UiStyle.ORANGE))
	stats.pressed.connect(func() -> void: EventBus.statistics_requested.emit(energy))
	add_child(stats)
	return stats

func _process(delta: float) -> void:
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		_refresh()
	if tracked != null or hovered_alert != null:
		queue_redraw()

# Esc и щелчок мимо закрывают список тревог
func _input(event: InputEvent) -> void:
	if list_panel == null:
		return
	if event.is_action_pressed("ui_cancel"):
		close_list()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		var at: Vector2 = get_global_mouse_position()
		if not list_panel.get_global_rect().has_point(at) and not bell.get_global_rect().has_point(at):
			close_list()

func is_list_open() -> bool:
	return list_panel != null

# ---------- данные ----------

func _refresh() -> void:
	refresh_timer = 0.0
	if GameManager.buildings == null:
		return
	var specs: Array[Dictionary] = get_section_specs()
	var ids: Array[String] = []
	for spec in specs:
		ids.append(spec["Id"])
		if not sections.has(spec["Id"]):
			_add_section(spec)
		_show_spec(sections[spec["Id"]], spec)
	for id in sections.keys():
		if not ids.has(id):
			sections[id]["Section"].hide()
			sections[id]["Section"].queue_free()
			sections.erase(id)
	order = ids
	_refresh_alerts()
	_layout()
	if hovered_section != "":
		_show_tip(hovered_section)

# Что показывать сверху: [{Id, Icon (значок UiIcons), Text, Color, Bar (-1 — без полоски), Tip}]
func get_section_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var buildings: Node2D = GameManager.buildings
	var power: PowerNetwork = buildings.networks[0] if not buildings.networks.is_empty() else null
	if power and not power.members.is_empty():
		specs.append(_get_energy_spec(power))
	var data_network: DataNetwork = buildings.data_network
	var cpus: int = 0
	var drives: int = 0
	for endpoint in data_network.endpoints:
		cpus += 1 if endpoint is Cpu else 0
		drives += 1 if endpoint is StorageDrive else 0
	if cpus > 0:
		specs.append(_get_process_spec(data_network, cpus))
	if drives > 0:
		specs.append(_get_storage_spec(data_network))
	return specs

func _get_energy_spec(power: PowerNetwork) -> Dictionary:
	var stored: float = 0.0
	var capacity: float = 0.0
	for member in power.members:
		var battery: Battery = member as Battery
		if battery:
			stored += battery.charge
			capacity += battery.capacity
	var color: Color = UiStyle.WHITE
	var settings = GameManager.settings
	var lines: PackedStringArray = [settings.menu_text("Энергия", "Energy")]
	if capacity > 0.0:
		lines.append(settings.menu_text("Заряд %d%%", "Charge %d%%") % roundi(stored / capacity * 100.0))
	if power.demand > 0.0 and power.satisfaction < 1.0:
		color = UiStyle.RED
		lines.append(settings.menu_text("Дефицит энергии замедляет машины", "Low power. Machines slow down"))
	elif power.battery_flow <= -1.0:
		color = WARN
		lines.append(settings.menu_text("Питание от батарей", "Running on batteries"))
	var load_ratio := clampf(power.demand / maxf(power.supply, 0.01), 0.0, 1.0)
	return {Id = "energy", Icon = "energy", Text = "%d/%d W" % [roundi(power.demand), roundi(power.supply)], Color = color, Bar = load_ratio, Tip = "\n".join(lines)}

func _get_process_spec(data_network: DataNetwork, cpus: int) -> Dictionary:
	var lines: PackedStringArray = ["Processes", "%d of %d busy" % [data_network.processes_used, data_network.processes_total], "CPU: %d" % cpus, "A printer or scanner uses one while it works"]
	var color: Color = UiStyle.WHITE
	var text: String = "%d/%d" % [data_network.processes_used, data_network.processes_total]
	var waiting: int = data_network.processes_requested - data_network.processes_used
	if not data_network.is_online:
		color = DIM
		text = "off"
		lines.append("Network offline: needs a powered Network Core")
	elif waiting > 0:
		color = UiStyle.RED
		lines.append("%d waiting for a free process" % waiting)
	return {Id = "processes", Icon = "processes", Text = text, Color = color, Bar = -1.0, Tip = "\n".join(lines)}

func _get_storage_spec(data_network: DataNetwork) -> Dictionary:
	var capacity: int = 0
	for cell in data_network.get_cells():
		capacity += cell.capacity
	var fill: float = float(data_network.get_total_amount()) / capacity if capacity > 0 else 0.0
	var color: Color = UiStyle.WHITE
	if not data_network.is_online:
		color = DIM
	elif fill >= 0.95:
		color = UiStyle.RED
	elif fill >= 0.8:
		color = WARN
	var text: String = "%d%%" % roundi(fill * 100.0) if data_network.is_online else "off"
	var storage_summary: String = data_network.get_summary() if capacity > 0 or not data_network.is_online else "No disks in drives"
	return {Id = "storage", Icon = "storage", Text = text, Color = color, Bar = -1.0, Tip = "Network storage\n" + storage_summary}

func _refresh_alerts() -> void:
	var count_before: int = alerts.size()
	alerts.clear()
	for building in GameManager.buildings.get_placed_buildings():
		var alert: String = building.get_alert()
		if alert != "":
			alerts.append([building, alert])
	if tracked != null and not alerts.any(func(entry: Array) -> bool: return entry[0] == tracked):
		tracked = null
	if hovered_alert != null and not is_instance_valid(hovered_alert):
		hovered_alert = null
	bell_count.text = str(alerts.size()) if not alerts.is_empty() else ""
	if alerts.size() > count_before:
		UiJuice.ring(bell_icon)
	if list_panel and _alert_keys(alerts) != _alert_keys(alerts_shown):
		_build_list()

func _alert_keys(source: Array) -> Array:
	return source.map(func(entry: Array) -> Array: return [entry[0].get_instance_id() if is_instance_valid(entry[0]) else 0, entry[1]])

# ---------- разделы ----------

# Раздел панели: значок слева, число справа, полоска (Bar) — по нижнему краю, слева — черта-разделитель.
# Под курсором раздел светлеет
func _make_section(id: String, icon: String, text_color: Color = UiStyle.WHITE) -> Dictionary:
	var section: Control = Control.new()
	section.mouse_filter = Control.MOUSE_FILTER_STOP
	summary.add_child(section)
	var hover: ColorRect = ColorRect.new()
	hover.color = Color(HOVER, 0.0)
	hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_child(hover)
	var divider: ColorRect = ColorRect.new()
	divider.color = UiStyle.DIVIDER
	divider.position = Vector2(0, 6)
	divider.size = Vector2(1, HEIGHT - 12.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_child(divider)
	var bar: ColorRect = ColorRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	section.add_child(bar)
	var icon_rect: TextureRect = UiIcons.make_icon(section, icon, Vector2(PAD, (HEIGHT - ICON_SIZE) / 2.0))
	var label: Label = UiStyle.make_label(section, "", Vector2(PAD + ICON_SIZE + ICON_GAP, (HEIGHT - 18.0) / 2.0), text_color)
	var entry: Dictionary = {Section = section, Icon = icon_rect, Label = label, Bar = bar, Hover = hover, Divider = divider, Tip = ""}
	section.mouse_entered.connect(_on_section_hovered.bind(id, true))
	section.mouse_exited.connect(_on_section_hovered.bind(id, false))
	return entry

func _get_section(id: String) -> Control:
	if id == "bell":
		return bell
	return sections[id]["Section"] if sections.has(id) else null

func _add_section(spec: Dictionary) -> void:
	var entry: Dictionary = _make_section(spec["Id"], spec["Icon"])
	sections[spec["Id"]] = entry
	if spec["Id"] == "energy":
		entry.Section.gui_input.connect(_energy_input)
	# Новая ступень: раздел появляется с пружинкой
	var section: Control = entry["Section"]
	section.scale = Vector2(0.6, 0.6)
	section.create_tween().tween_property(section, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _energy_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_hide_tip()
		EventBus.statistics_requested.emit(true)

func energy_at(pos: Vector2) -> bool:
	return sections.has("energy") and sections.energy.Section.get_global_rect().has_point(pos)

func _show_spec(entry: Dictionary, spec: Dictionary) -> void:
	entry["Label"].text = spec["Text"]
	entry["Label"].label_settings.font_color = spec["Color"]
	entry["Icon"].texture = UiIcons.get_texture(spec["Icon"])
	entry["Tip"] = spec["Tip"]
	var bar: ColorRect = entry["Bar"]
	bar.visible = spec["Bar"] >= 0.0
	bar.set_meta("fill", spec["Bar"])
	bar.color = UiStyle.GREEN if spec["Color"] == UiStyle.WHITE else spec["Color"]

func _get_width(label: Label) -> float:
	return PAD + ICON_SIZE + (ICON_GAP + label.get_minimum_size().x if label.text != "" else 0.0) + PAD

# Разделы в порядке get_section_specs, колокольчик последним; панель — по ним, по центру сверху
func _layout() -> void:
	var ids: Array[String] = order.duplicate()
	ids.append("bell")
	var x: float = 0.0
	for index in ids.size():
		var section: Control = _get_section(ids[index])
		var entry: Dictionary = sections.get(ids[index], {})
		var label: Label = entry["Label"] if not entry.is_empty() else bell_count
		var width: float = _get_width(label)
		summary.move_child(section, index)
		section.custom_minimum_size = Vector2(width, HEIGHT)
		section.size = Vector2(width, HEIGHT)
		section.pivot_offset = section.size / 2.0
		section.get_child(0).position = Vector2(1, 2)
		section.get_child(0).size = Vector2(width - 2.0, HEIGHT - 4.0)
		section.get_child(1).visible = index > 0
		var bar: ColorRect = section.get_child(2)
		if bar.visible:
			bar.position = Vector2(4, HEIGHT - 4)
			bar.size = Vector2((width - 8.0) * float(bar.get_meta("fill", 0.0)), 2)
		x += width
	panel.custom_minimum_size = Vector2(x, HEIGHT)
	if list_panel:
		list_panel.position = Vector2(clampf(panel.global_position.x + panel.size.x - LIST_WIDTH, 4.0, size.x - LIST_WIDTH - 4.0), TOP + HEIGHT + 4.0)

func _on_section_hovered(id: String, is_on: bool) -> void:
	var section: Control = _get_section(id)
	if section:
		var hover: ColorRect = section.get_child(0)
		hover.create_tween().tween_property(hover, "color", HOVER if is_on else Color(HOVER, 0.0), UiJuice.HOVER_TIME)
	if is_on:
		_show_tip(id)
	elif hovered_section == id:
		_hide_tip()

func _show_tip(id: String) -> void:
	_hide_tip()
	hovered_section = id
	var section: Control = _get_section(id)
	if section == null or (id == "bell" and list_panel != null):
		return
	var text: String = "No alerts"
	if id != "bell":
		text = sections[id]["Tip"]
	elif not alerts.is_empty():
		text = "Alerts: %d\nClick to see what needs you" % alerts.size()
	var lines: PackedStringArray = text.split("\n")
	var width: float = 0.0
	for line in lines:
		width = maxf(width, TEXT_SETTINGS.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SETTINGS.font_size).x)
	var rect: Rect2 = Rect2(0, TOP + HEIGHT + 4.0, width + 20.0, lines.size() * 18.0 + 10.0)
	rect.position.x = clampf(panel.global_position.x + section.position.x + section.size.x / 2.0 - rect.size.x / 2.0, 4.0, size.x - rect.size.x - 4.0)
	tip = UiStyle.make_panel(self, rect)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in lines.size():
		UiStyle.make_label(tip, lines[index], Vector2(10, 5 + index * 18), UiStyle.WHITE if index == 0 else UiStyle.LIGHT)

func _hide_tip() -> void:
	hovered_section = ""
	if tip:
		tip.queue_free()
		tip = null

# ---------- список тревог ----------

func _on_bell_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		UiJuice.press(bell_icon)
		toggle_list()
		accept_event()

func toggle_list() -> void:
	if list_panel:
		close_list()
		return
	_hide_tip()
	_build_list()
	# Список вырастает из колокольчика
	list_panel.pivot_offset = Vector2(LIST_WIDTH, 0)
	list_panel.scale = Vector2(1.0, 0.7)
	list_panel.modulate.a = 0.0
	var tween: Tween = list_panel.create_tween().set_parallel()
	tween.tween_property(list_panel, "scale", Vector2.ONE, 0.1)
	tween.tween_property(list_panel, "modulate:a", 1.0, 0.1)

func close_list() -> void:
	if list_panel:
		list_panel.queue_free()
		list_panel = null
	hovered_alert = null
	queue_redraw()

func _build_list() -> void:
	if list_panel:
		list_panel.queue_free()
	alerts_shown = alerts.duplicate()
	var rows: int = mini(alerts.size(), MAX_ROWS)
	var extra: bool = alerts.size() > MAX_ROWS
	var height: float = 8.0 + maxf(rows, 1) * (ROW_HEIGHT + 2.0) + (18.0 if extra else 0.0) + 6.0
	list_panel = Panel.new()
	list_panel.add_theme_stylebox_override("panel", UiStyle.floating_style(UiStyle.NAVY_1, 0.92))
	list_panel.size = Vector2(LIST_WIDTH, height)
	list_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(list_panel)
	if alerts.is_empty():
		UiStyle.make_label(list_panel, "All good: nothing needs you", Vector2(10, 12), DIM)
	for index in rows:
		_add_alert_row(index, alerts[index][0], alerts[index][1])
	if extra:
		UiStyle.make_label(list_panel, "+%d more" % (alerts.size() - MAX_ROWS), Vector2(10, height - 24.0), DIM)
	_layout()

# Строка: иконка постройки, что случилось и сколько до неё клеток. Названия нет — его даёт иконка
func _add_alert_row(index: int, building: Building, alert: String) -> void:
	var is_tracked: bool = building == tracked
	var row: Panel = UiStyle.make_panel(list_panel, Rect2(6, 6 + index * (ROW_HEIGHT + 2.0), LIST_WIDTH - 12.0, ROW_HEIGHT), UiStyle.NAVY_3 if is_tracked else UiStyle.NAVY_2, UiStyle.NAVY_3)
	if is_tracked:
		UiStyle.make_frame(row, Rect2(-1, -1, row.size.x + 2.0, ROW_HEIGHT + 2.0))
	UiStyle.make_icon(row, building.item_name, Rect2(4, 2, 24, 24))
	var alert_label: Label = UiStyle.make_label(row, alert, Vector2(34, 6), UiStyle.RED if alert in ["No power", "Network offline", "Network storage full"] else WARN)
	alert_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	alert_label.size = Vector2(row.size.x - 34.0 - 44.0, 16)
	if GameManager.player:
		var distance: Label = UiStyle.make_label(row, str(roundi(GameManager.player.global_position.distance_to(building.global_position) / 16.0)), Vector2(row.size.x - 44.0, 6), DIM)
		distance.size = Vector2(38, 16)
		distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hover_frame: Panel = UiJuice.make_hover_frame(row, Rect2(Vector2.ZERO, row.size))
	row.mouse_entered.connect(func() -> void:
		hover_frame.visible = true
		UiJuice.hover(row, true)
		hovered_alert = building)
	row.mouse_exited.connect(func() -> void:
		hover_frame.visible = false
		UiJuice.hover(row, false)
		if hovered_alert == building:
			hovered_alert = null)
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			track(building)
			row.accept_event())

# Следить за постройкой (повторный щелчок — перестать)
func track(building: Building) -> void:
	tracked = null if tracked == building else building
	if list_panel:
		_build_list()
	queue_redraw()

# ---------- подсветка в мире ----------

func _draw() -> void:
	var drawn: Array[Building] = []
	for building in [tracked, hovered_alert]:
		if building == null or not is_instance_valid(building) or drawn.has(building):
			continue
		drawn.append(building)
		_draw_marker(building, building == tracked)

func _draw_marker(building: Building, is_tracked: bool) -> void:
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	var half: Vector2 = Vector2(building.size) * 8.0
	var top_left: Vector2 = canvas_transform * (building.global_position - half)
	var bottom_right: Vector2 = canvas_transform * (building.global_position + half)
	var rect: Rect2 = Rect2(top_left, bottom_right - top_left).grow(3.0)
	var screen: Rect2 = Rect2(Vector2.ZERO, size)
	# Мигает: следим — ярко-оранжевым, наведение — белым
	var blink: float = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 120.0)
	var color: Color = Color(UiStyle.ORANGE, blink) if is_tracked else Color(1, 1, 1, blink)
	if screen.intersects(rect):
		_draw_corners(rect, color)
		return
	# За экраном: значок с иконкой у края, стрелка в сторону постройки и расстояние в клетках
	var edge: Rect2 = Rect2(EDGE_MARGIN, TOP + HEIGHT + EDGE_MARGIN, size.x - EDGE_MARGIN * 2.0, size.y - TOP - HEIGHT - EDGE_MARGIN * 2.0)
	var center: Vector2 = edge.get_center()
	var target: Vector2 = rect.get_center()
	var direction: Vector2 = (target - center).normalized()
	var offset: Vector2 = target - center
	var scale_x: float = edge.size.x / 2.0 / absf(offset.x) if offset.x != 0.0 else INF
	var scale_y: float = edge.size.y / 2.0 / absf(offset.y) if offset.y != 0.0 else INF
	var pos: Vector2 = center + offset * minf(scale_x, scale_y)
	var badge: Rect2 = Rect2(pos - Vector2.ONE * BADGE_SIZE / 2.0, Vector2.ONE * BADGE_SIZE)
	draw_rect(badge, Color(UiStyle.NAVY_1, 0.9))
	draw_rect(badge, color, false, 2.0)
	draw_texture_rect(Database.get_item_icon(building.item_name), badge.grow(-4.0), false)
	var side: Vector2 = direction.orthogonal()
	var base: Vector2 = pos + direction * (BADGE_SIZE / 2.0 + 3.0)
	var points: PackedVector2Array = [base + direction * 9.0, base + side * 6.0, base - side * 6.0]
	draw_colored_polygon(points, color)
	if GameManager.player:
		var distance: int = roundi(GameManager.player.global_position.distance_to(building.global_position) / 16.0)
		var origin: Vector2 = pos + Vector2(-40.0, BADGE_SIZE / 2.0 + 14.0)
		draw_string_outline(TEXT_SETTINGS.font, origin, str(distance), HORIZONTAL_ALIGNMENT_CENTER, 80.0, TEXT_SETTINGS.font_size, 4, OUTLINE)
		draw_string(TEXT_SETTINGS.font, origin, str(distance), HORIZONTAL_ALIGNMENT_CENTER, 80.0, TEXT_SETTINGS.font_size, Color.WHITE)

# Уголки вокруг постройки с тёмной обводкой
func _draw_corners(rect: Rect2, color: Color) -> void:
	var arm: float = minf(8.0, rect.size.x / 3.0)
	for shade in [OUTLINE, color]:
		var grow: float = 1.0 if shade == OUTLINE else 0.0
		for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var sign_x: float = 1.0 if corner.x == rect.position.x else -1.0
			var sign_y: float = 1.0 if corner.y == rect.position.y else -1.0
			draw_rect(Rect2(corner, Vector2(arm * sign_x, 2.0 * sign_y)).abs().grow(grow), shade)
			draw_rect(Rect2(corner, Vector2(2.0 * sign_x, arm * sign_y)).abs().grow(grow), shade)
