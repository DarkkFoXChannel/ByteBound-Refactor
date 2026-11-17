extends Control

# Боковая панель машины (F): справа, не шире четверти экрана — центр с персонажем свободен, мир не темнеет.
# Машина знает только вход, выход и рецепт, промежуточного буфера нет: сырьё лежит во входе, пока крафт
# не закончится. Сверху — рецепты станции плитками, под ними поток выбранного рецепта: ячейки входа
# (сколько сырья в машине), полоска прогресса, ячейки выхода. Предметы носит перенос мышью, как с ящиком:
# щелчок по ячейке — в карман, щелчок по сырью в кармане — во вход. Ниже — сколько: [-] N [+] [Max] и кнопки
# ▶ N (заказ на N крафтов: чего не хватает во входе, докладывается из кармана), ∞ Loop (машина держит рецепт
# и делает из того, что приносят руки; повторный щелчок — пауза, ещё раз — дальше) и ■ Stop (Loop и заказы
# сняты; вход и выход не трогаются). Рецепт меняется всегда. Слова — в подсказках, ошибка — покачивание
# кнопки и красная вспышка ячейки, которой не хватает. У бура рецептов нет — строки состояния. Панель
# собирается кодом заново, только когда меняется видимое; нажатие и ошибка доигрываются на новом элементе

const WIDTH: float = 296.0
const FURNACE_WIDTH: float = 384.0
const FURNACE_RECIPE_WIDTH: float = 156.0
const FURNACE_RECIPE_ROW: float = 27.0
const FURNACE_RECIPE_GAP: float = 4.0
const FURNACE_RECIPE_VISIBLE: int = 5
# Первые строки списка — как на референсе: основные слитки и стекло, пыль уходит в прокрутку
const FURNACE_RECIPE_ORDER: PackedStringArray = ["Copper Ingot", "Tin Ingot", "Iron Ingot", "Gold Ingot", "Glass"]
const FURNACE_SLOT: float = 48.0
const FURNACE_FUEL_SLOT: float = 42.0
const FURNACE_SCROLL_GUTTER: float = 8.0
const FURNACE_MARGIN: float = 10.0
# Внутренние плашки печи: поток рецепта и топливо — темнее панели, с тонкой светлой рамкой
const FURNACE_BOX: Color = Color("121827")
const FURNACE_BOX_BORDER: Color = Color("3a4668")
const FURNACE_ACCENT: Color = Color("d8913f")
const FURNACE_ACCENT_LIGHT: Color = Color("f2b761")
const FURNACE_ARROW_TRACK: Color = Color("202842")
const FURNACE_ARROW_EDGE: Color = Color("59688c")
const MARGIN: float = 10.0
const PAD: float = 12.0
# Высота строки управления: -, число, +, Max, ▶, ∞, ■
const CONTROL_HEIGHT: float = 28.0
const LOOP_ON: Color = Color("d9822f")
const FONT: Font = preload("res://Core/Fonts/Monocraft.ttf")
const TILE: float = 40.0
const TILE_GAP: float = 4.0
const GRID_COLUMNS: int = 6
const GRID_ROWS: int = 4
const CELL: float = 34.0
const FURNACE_CELL: float = 42.0
const CELL_MIN: float = 24.0
const CELL_GAP: float = 4.0
const FLOW_MIN: float = 30.0
const REFRESH_TIME: float = 0.25
const MESSAGE_TIME: float = 3.0
const ACCENT: Color = Color("b8642a")
# Сколько места панель оставляет сверху (верхняя панель и подсказки) и снизу (вкладки построек)
const TOP_LIMIT: float = 44.0
const BOTTOM_LIMIT: float = 60.0
const SLIDE: float = 24.0
const OTHER_PANELS: Array[String] = ["crafting_menu", "storage_panel", "beacon_panel", "list_panel", "network_panel", "robot_arm_panel", "disk_workbench_panel", "network_io_panel"]
const PLAY: PackedStringArray = ["X......", "XXX....", "XXXXX..", "XXXXXXX", "XXXXX..", "XXX....", "X......"]
const LOOP: PackedStringArray = [".XXX...XXX.", "X...X.X...X", "X....X....X", "X...X.X...X", ".XXX...XXX."]
const PAUSE: PackedStringArray = ["XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX"]
const STOP: PackedStringArray = ["XXXXXX", "XXXXXX", "XXXXXX", "XXXXXX", "XXXXXX", "XXXXXX"]

var machine: Machine = null
var logic: CraftingLogic = CraftingLogic.new()
# Рецепт, к которому относятся кнопки, и сколько крафтов сделать
var selected: String = ""
var amount: int = 1
var message: Array = []
var message_end: int = 0
var refresh_timer: float = 0.0
var grid_scroll: int = 0
var shown_state: Array = []
var window: PanelContainer = null
var amount_field: LineEdit = null
var led: ColorRect = null
var recipe_label: Label = null
var flow: Control = null
var fuel_flow: Control = null
var furnace_display_recipe: String = ""
var animate_open: bool = false
# Отклик на последнее действие — доигрывается на элементе с этим ключом после перестройки:
# пружинка нажатия, покачивание (нельзя) и красная вспышка ячеек входа, которых не хватает
var pressed_key: String = ""
var shake_key: String = ""
var flash_items: Array[String] = []
var icons: Dictionary = {}
# Ячейки входа и выхода для переноса мышью: {Control, Item, Kind ("in" или "out")}; над какой курсор
var transfer_cells: Array[Dictionary] = []
var hovered_kind: String = "out"
# Для переноса мышью панель — сама себе хранилище (get_items, get_free_space, remove)
var storage: Control = null
var last_drop_point: Vector2 = Vector2.ZERO
var furnace_silhouette_material: ShaderMaterial

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameManager.station_window = self
	storage = self
	EventBus.station_opened.connect(open)
	for entry in [["play", PLAY], ["loop", LOOP], ["pause", PAUSE], ["stop", STOP]]:
		icons[entry[0]] = UiStyle.make_pixel_texture(entry[1], UiStyle.WHITE, 2)
	icons["flame"] = UiStyle.make_pixel_texture(PackedStringArray([".....X....", "....XX....", "...XXX....", "..XXXX....", ".XXXXXX...", ".XXXXXXX..", ".XXXXXXXX.", "..XXXXXXX.", "...XXXXXX.", "....XXXXX.", ".....XXX..", "......X... "]), UiStyle.ORANGE, 2)
	var silhouette_shader: Shader = Shader.new()
	silhouette_shader.code = "shader_type canvas_item; uniform vec4 silhouette_color : source_color = vec4(0.62, 0.67, 0.77, 1.0); void fragment() { vec4 source = texture(TEXTURE, UV); COLOR = vec4(silhouette_color.rgb, source.a * silhouette_color.a); }"
	furnace_silhouette_material = ShaderMaterial.new()
	furnace_silhouette_material.shader = silhouette_shader

func _exit_tree() -> void:
	if GameManager.station_window == self:
		GameManager.station_window = null

func _input(event: InputEvent) -> void:
	# Поле числа в фокусе: Esc и щелчок мимо поля снимают фокус
	if amount_field and amount_field.has_focus():
		if event.is_action_pressed("ui_cancel"):
			amount_field.release_focus()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not amount_field.get_global_rect().has_point(event.position):
			amount_field.release_focus()
		return
	if machine != null and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if machine == null:
		return
	if not is_instance_valid(machine) or machine.is_queued_for_deletion() or not GameManager.is_in_reach(machine.global_position) or _is_other_panel_open():
		close()
		return
	if flow:
		flow.queue_redraw()
	if fuel_flow:
		fuel_flow.queue_redraw()
	if led:
		led.color = machine.get_led_color()
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		refresh()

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
	machine = target
	selected = ""
	amount = 1
	grid_scroll = 0
	message_end = 0
	animate_open = true
	_rebuild()

# Открылось другое окно (ящик, сеть, рука) — это закрывается само, другим окнам о нём знать не нужно
func _is_other_panel_open() -> bool:
	for panel_name in OTHER_PANELS:
		var panel: Variant = GameManager.get(panel_name)
		if panel and (panel.is_open() if panel.has_method("is_open") else panel.visible):
			return true
	return false

func close() -> void:
	machine = null
	_rebuild()

# Печь как на референсе: слева список рецептов, справа выбранный рецепт — вход → стрелка → выход
# и отдельная строка топлива. Пустые ячейки показывают силуэт того, что в них можно положить.
func _build_stone_furnace(column: VBoxContainer) -> void:
	transfer_cells.clear()
	var body: HBoxContainer = _hbox(column, 12)
	var recipe_column: VBoxContainer = _vbox(body, 0)
	recipe_column.custom_minimum_size.x = FURNACE_RECIPE_WIDTH
	recipe_column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	recipe_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_furnace_recipe_list(recipe_column)
	var detail: VBoxContainer = _vbox(body, 0)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_furnace_recipe_detail(detail)

func _build_furnace_recipe_list(parent: VBoxContainer) -> void:
	var recipes: Array[String] = get_recipes()
	var visible_rows: int = mini(maxi(recipes.size(), 1), FURNACE_RECIPE_VISIBLE)
	var scrolls: bool = recipes.size() > FURNACE_RECIPE_VISIBLE
	var row_width: float = FURNACE_RECIPE_WIDTH - (FURNACE_SCROLL_GUTTER if scrolls else 0.0)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(FURNACE_RECIPE_WIDTH, visible_rows * FURNACE_RECIPE_ROW + maxi(visible_rows - 1, 0) * FURNACE_RECIPE_GAP)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var scrollbar: VScrollBar = scroll.get_v_scroll_bar()
	scrollbar.custom_minimum_size.x = 3.0
	scrollbar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	var grabber: StyleBoxFlat = UiStyle.panel_style(Color(UiStyle.STEEL, 0.55), Color.TRANSPARENT)
	grabber.set_corner_radius_all(2)
	grabber.set_content_margin_all(0)
	scrollbar.add_theme_stylebox_override("grabber", grabber)
	scrollbar.add_theme_stylebox_override("grabber_highlight", UiStyle.panel_style(Color(UiStyle.LIGHT, 0.65), Color.TRANSPARENT))
	scrollbar.add_theme_stylebox_override("grabber_pressed", UiStyle.panel_style(UiStyle.ORANGE, Color.TRANSPARENT))
	parent.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", int(FURNACE_RECIPE_GAP))
	rows.custom_minimum_size.x = row_width
	rows.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	scroll.add_child(rows)
	for recipe in recipes:
		var active: bool = recipe == selected
		var button: Button = Button.new()
		button.text = ""
		button.custom_minimum_size = Vector2(row_width, FURNACE_RECIPE_ROW)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_override("font", FONT)
		button.add_theme_stylebox_override("normal", _furnace_recipe_style(active, UiStyle.NAVY_3 if active else UiStyle.NAVY_2, FURNACE_ACCENT if active else UiStyle.NAVY_2))
		button.add_theme_stylebox_override("hover", _furnace_recipe_style(false, UiStyle.NAVY_3, UiStyle.STEEL))
		button.add_theme_stylebox_override("pressed", _furnace_recipe_style(false, UiStyle.NAVY_2, FURNACE_ACCENT))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.tooltip_text = Database.get_recipe_name(recipe)
		button.pressed.connect(func() -> void: _press(_pick.bind(recipe), "furnace_recipe:" + recipe))
		var content: HBoxContainer = HBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 9.0
		content.offset_top = 1.0
		content.offset_right = -4.0
		content.offset_bottom = -1.0
		content.add_theme_constant_override("separation", 7)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon: TextureRect = TextureRect.new()
		icon.texture = Database.get_item_icon(_recipe_icon_item(recipe))
		icon.custom_minimum_size = Vector2(22, 22)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon)
		var recipe_name: Label = UiStyle.make_label(content, Database.get_recipe_name(recipe), Vector2.ZERO, UiStyle.WHITE)
		recipe_name.label_settings.font_size = 13
		recipe_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		recipe_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		recipe_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		recipe_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(content)
		rows.add_child(button)

func _furnace_recipe_style(active: bool, bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = UiStyle.panel_style(bg, border)
	style.set_border_width_all(2 if active else 1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(0)
	return style

func _furnace_box_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = UiStyle.panel_style(FURNACE_BOX, FURNACE_BOX_BORDER)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(0)
	return style

func _spacer(parent: Control, height: float) -> void:
	var spacer: Control = Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)

func _build_furnace_recipe_detail(detail: VBoxContainer) -> void:
	var recipe: String = machine.progress_recipe if machine.progress > 0.0 and get_recipes().has(machine.progress_recipe) else selected
	if recipe == "" or not Database.craftings.has(recipe):
		return
	furnace_display_recipe = recipe
	var result: String = Database.get_recipe_result(recipe)
	var title_row: HBoxContainer = _hbox(detail, 8)
	title_row.custom_minimum_size.y = 28.0
	_icon(title_row, result, 28)
	var title: Label = UiStyle.make_label(title_row, Database.get_recipe_name(recipe), Vector2.ZERO, UiStyle.WHITE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.label_settings.font_size = 17
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_spacer(detail, 8.0)
	var process_box: PanelContainer = PanelContainer.new()
	process_box.add_theme_stylebox_override("panel", _furnace_box_style())
	detail.add_child(process_box)
	var process_margin: MarginContainer = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		process_margin.add_theme_constant_override("margin_" + side, 10)
	process_box.add_child(process_margin)
	var process_row: HBoxContainer = _hbox(process_margin, 6)
	process_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var inputs: Array[String] = []
	inputs.assign(Database.craftings[recipe]["Ingredients"].keys())
	for item in inputs:
		_add_furnace_cell(process_row, item, int(machine.input.get(item, 0)), "in", int(machine.input.get(item, 0)) <= 0, FURNACE_SLOT)
	# Сырьё от прошлого рецепта остаётся видимым: его можно забрать щелчком
	var extra_slots: int = 0
	for item in machine.input:
		if inputs.has(item) or extra_slots >= 2:
			continue
		_add_furnace_cell(process_row, item, int(machine.input[item]), "in", false, 30.0)
		extra_slots += 1
	var arrow: Control = Control.new()
	arrow.custom_minimum_size = Vector2(56, FURNACE_SLOT)
	arrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(_draw_furnace_flow.bind(arrow))
	process_row.add_child(arrow)
	flow = arrow
	var output_count: int = int(machine.output.get(result, 0))
	_add_furnace_cell(process_row, result, output_count, "out", output_count <= 0, FURNACE_SLOT)
	# Готовое от прошлых рецептов не прячем: снизу маленькие ячейки и «Take all»
	var extra_outputs: Array[String] = []
	for item in machine.output:
		if item != result:
			extra_outputs.append(item)
	if not extra_outputs.is_empty():
		_spacer(detail, 4.0)
		var extra_row: HBoxContainer = _hbox(detail, 4)
		extra_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		for item in extra_outputs:
			_add_furnace_cell(extra_row, item, int(machine.output[item]), "out", false, 30.0)
		var take_all: Button = _button(extra_row, "Take all", UiStyle.NAVY_2, true, _take, Vector2(0, CONTROL_HEIGHT), "all")
		take_all.size_flags_horizontal = Control.SIZE_SHRINK_END
		take_all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		take_all.add_theme_font_size_override("font_size", 10)
		take_all.tooltip_text = "Take everything ready"
	_spacer(detail, 8.0)
	var fuel_label: Label = _label(detail, "Fuel", UiStyle.LIGHT)
	fuel_label.label_settings.font_size = 13
	_spacer(detail, 4.0)
	var fuel_box: PanelContainer = PanelContainer.new()
	fuel_box.add_theme_stylebox_override("panel", _furnace_box_style())
	detail.add_child(fuel_box)
	var fuel_margin: MarginContainer = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		fuel_margin.add_theme_constant_override("margin_" + side, 7)
	fuel_box.add_child(fuel_margin)
	var fuel_row: HBoxContainer = _hbox(fuel_margin, 8)
	# В ячейке — только запас. Горящая единица уже превратилась в секунды и показывается полосой
	var shown_fuel: String = machine.fuel_item
	var shown_count: int = machine.fuel_count
	_add_furnace_cell(fuel_row, shown_fuel, shown_count, "fuel", shown_fuel == "", FURNACE_FUEL_SLOT)
	var burn: Control = Control.new()
	burn.custom_minimum_size = Vector2(0, FURNACE_FUEL_SLOT)
	burn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	burn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burn.draw.connect(_draw_fuel_bar.bind(burn))
	fuel_row.add_child(burn)
	fuel_flow = burn

func _add_furnace_cell(row: HBoxContainer, item: String, count: int, kind: String, silhouette: bool = false, side: float = FURNACE_SLOT) -> void:
	var cell: Panel = UiStyle.make_slot(row, Rect2(Vector2.ZERO, Vector2(side, side)))
	cell.custom_minimum_size = Vector2(side, side)
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon_side: float = roundf(side * 0.68)
	var icon_rect: Rect2 = Rect2(Vector2.ONE * roundf((side - icon_side) / 2.0), Vector2.ONE * icon_side)
	if item != "":
		var icon: TextureRect = UiStyle.make_icon(cell, item, icon_rect)
		if silhouette and count <= 0:
			icon.material = furnace_silhouette_material
	elif kind == "fuel":
		var flame: TextureRect = TextureRect.new()
		flame.texture = icons["flame"]
		flame.material = furnace_silhouette_material
		flame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		flame.position = Vector2.ONE * roundf((side - icon_side) / 2.0)
		flame.size = Vector2.ONE * icon_side
		flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(flame)
	if count > 0:
		var label: Label = UiStyle.make_label(cell, "x%d" % count, Vector2.ZERO, UiStyle.WHITE)
		label.label_settings.font_size = 9 if side >= 40.0 else 8
		label.size = Vector2(side - 5.0, 14.0)
		label.position = Vector2(3.0, side - 15.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if kind == "out" else HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var hover: Panel = UiJuice.make_hover_frame(cell, Rect2(Vector2.ZERO, Vector2(side, side)))
	cell.mouse_entered.connect(func() -> void:
		hover.visible = true
		UiJuice.hover(cell, true))
	cell.mouse_exited.connect(func() -> void:
		hover.visible = false
		UiJuice.hover(cell, false))
	if item != "" and count > 0:
		cell.tooltip_text = "%s x%d" % [item, count]
		transfer_cells.append({Control = cell, Item = item, Kind = kind, Available = true})
	else:
		cell.tooltip_text = "Drop %s here" % item if item != "" else ("Drop fuel here" if kind == "fuel" else "")
		if kind == "in" and item != "":
			transfer_cells.append({Control = cell, Item = item, Kind = kind, Available = false})
		elif kind == "fuel":
			transfer_cells.append({Control = cell, Item = "", Kind = kind, Available = false})

func _draw_furnace_flow(target: Control) -> void:
	if not is_instance_valid(machine):
		return
	var mid: float = roundf(target.size.y * 0.62)
	var left: float = 1.0
	var right: float = target.size.x - 1.0
	var ratio: float = clampf(machine.get_progress_ratio(), 0.0, 1.0) if machine.progress_recipe == furnace_display_recipe else 0.0
	if ratio <= 0.0:
		# Пустая печь: тонкая серая стрелка без шкалы, как на третьем скриншоте
		var glyph: Color = UiStyle.STEEL
		target.draw_line(Vector2(left + 2.0, mid), Vector2(right - 4.0, mid), glyph, 2.0, true)
		target.draw_line(Vector2(right - 12.0, mid - 7.0), Vector2(right - 3.0, mid), glyph, 2.0, true)
		target.draw_line(Vector2(right - 12.0, mid + 7.0), Vector2(right - 3.0, mid), glyph, 2.0, true)
		return
	var head: float = 14.0
	var shaft_end: float = right - head
	var half: float = 6.5
	var head_half: float = 13.0
	var points: PackedVector2Array = PackedVector2Array([
		Vector2(left, mid - half), Vector2(shaft_end, mid - half), Vector2(shaft_end, mid - head_half),
		Vector2(right, mid), Vector2(shaft_end, mid + head_half), Vector2(shaft_end, mid + half),
		Vector2(left, mid + half),
	])
	target.draw_colored_polygon(points, FURNACE_ARROW_TRACK)
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	target.draw_polyline(outline, FURNACE_ARROW_EDGE, 1.0, true)
	var fill_end: float = left + maxf(shaft_end - left - 2.0, 1.0) * minf(ratio / 0.8, 1.0)
	if fill_end > left + 1.5:
		target.draw_rect(Rect2(left + 1.0, mid - half + 1.0, fill_end - left - 1.0, half * 2.0 - 2.0), FURNACE_ACCENT)
		target.draw_rect(Rect2(left + 1.0, mid - half + 1.0, fill_end - left - 1.0, 2.0), FURNACE_ACCENT_LIGHT)
	if ratio > 0.8:
		var tip_x: float = lerpf(shaft_end, right - 1.0, (ratio - 0.8) / 0.2)
		target.draw_colored_polygon(PackedVector2Array([
			Vector2(shaft_end, mid - head_half + 2.0), Vector2(tip_x, mid), Vector2(shaft_end, mid + head_half - 2.0),
		]), FURNACE_ACCENT)
	var remaining: float = maxf(float(Database.craftings[furnace_display_recipe].get("Time", 10.0)) - machine.progress, 0.0) if machine.progress_recipe == furnace_display_recipe else 0.0
	if remaining > 0.0:
		target.draw_string(FONT, Vector2(0.0, mid - 12.0), "00:%02d" % ceili(remaining), HORIZONTAL_ALIGNMENT_CENTER, target.size.x, 9, UiStyle.LIGHT)

func _draw_fuel_bar(target: Control) -> void:
	var bar_height: float = 10.0
	var bar_y: float = roundf((target.size.y - bar_height) / 2.0)
	var seconds_width: float = 30.0
	var track: Rect2 = Rect2(0.0, bar_y, maxf(target.size.x - seconds_width, 24.0), bar_height)
	var track_style: StyleBoxFlat = StyleBoxFlat.new()
	track_style.bg_color = UiStyle.NAVY_0
	track_style.border_color = UiStyle.STEEL
	track_style.set_border_width_all(1)
	track_style.set_corner_radius_all(5)
	track_style.anti_aliasing = false
	target.draw_style_box(track_style, track)
	if machine.fuel_remaining > 0.0 and machine.fuel_duration > 0.0:
		var ratio: float = clampf(machine.fuel_remaining / machine.fuel_duration, 0.0, 1.0)
		var fill_rect: Rect2 = Rect2(track.position + Vector2.ONE, Vector2(maxf((track.size.x - 2.0) * ratio, 1.0), track.size.y - 2.0))
		var fill_style: StyleBoxFlat = StyleBoxFlat.new()
		fill_style.bg_color = FURNACE_ACCENT
		fill_style.set_corner_radius_all(4)
		fill_style.anti_aliasing = false
		target.draw_style_box(fill_style, fill_rect)
		target.draw_rect(Rect2(fill_rect.position + Vector2(1, 0), Vector2(maxf(fill_rect.size.x - 2.0, 0.0), 1.0)), FURNACE_ACCENT_LIGHT)
	if machine.fuel_remaining > 0.0:
		target.draw_string(FONT, Vector2(track.end.x + 5.0, bar_y + bar_height - 1.0), "%d s" % ceili(machine.fuel_remaining), HORIZONTAL_ALIGNMENT_LEFT, seconds_width - 5.0, 9, UiStyle.LIGHT)

# Пока в поле числа печатают, панель не перестраивается — иначе набранное сбросится
func refresh() -> void:
	if amount_field and amount_field.has_focus():
		return
	if machine and get_shown_state() != shown_state:
		_rebuild()

# ---------- данные ----------

func get_recipes() -> Array[String]:
	var result: Array[String] = []
	if machine == null or machine.station == "":
		return result
	for recipe in Database.craftings:
		if Database.craftings[recipe]["Station"] == machine.station:
			if machine is StoneFurnace and Database.craftings[recipe]["Ingredients"].size() != 1:
				continue
			result.append(recipe)
	if machine is StoneFurnace:
		var ordered: Array[String] = []
		for wanted in FURNACE_RECIPE_ORDER:
			if result.has(wanted):
				ordered.append(wanted)
		for recipe in result:
			if not ordered.has(recipe):
				ordered.append(recipe)
		return ordered
	return result

# Короткое состояние рядом с огоньком: [текст, цвет]
func get_state() -> Array:
	if machine is StoneFurnace:
		var status: String = machine.get_status_text()
		var color: Color = UiStyle.GREEN if status == "Smelting" or status == "Ready to collect" else UiStyle.ORANGE if status == "Add fuel" or status == "Output full" or status.begins_with("Needs ") or status.begins_with("Add ") else UiStyle.LIGHT
		return [status, color]
	if machine.station == "":
		return [machine.get_status_text().get_slice("\n", 0), UiStyle.LIGHT]
	if machine.paused:
		return ["Paused", UiStyle.LIGHT]
	if machine.has_job():
		var ratio: float = machine.get_power_ratio()
		if ratio <= 0.0:
			return ["No power", UiStyle.RED]
		return ["Working", UiStyle.GREEN] if ratio >= 1.0 else ["Low power", UiStyle.ORANGE]
	if machine.is_output_full():
		return ["Output full", UiStyle.ORANGE]
	if machine.auto_recipe != "":
		return ["Waiting for input", UiStyle.ORANGE]
	return ["Idle", UiStyle.LIGHT]

func get_jobs_left() -> int:
	var left: int = 0
	for job in machine.queue:
		left += job["Count"]
	return left

# Ячейки входа: сырьё выбранного рецепта (даже если его нет), потом то, что осталось от прошлого рецепта
func get_input_items() -> Array[String]:
	var result: Array[String] = []
	if selected != "":
		result.assign(Database.craftings[selected]["Ingredients"].keys())
	for item in machine.input:
		if not result.has(item):
			result.append(item)
	return result

# Всё, что видно на панели, кроме огонька и стрелок прогресса (они обновляются каждый кадр)
func get_shown_state() -> Array:
	if machine is StoneFurnace:
		return [machine.input.duplicate(), machine.output.duplicate(), machine.fuel_item, machine.fuel_count,
			machine.burning_item, machine.progress_recipe, selected, grid_scroll]
	var state: Array = [get_state(), machine.auto_recipe, machine.paused, machine.output.duplicate(), machine.input.duplicate(), machine.upgrades.duplicate(),
		selected, amount, grid_scroll, Time.get_ticks_msec() < message_end, get_jobs_left()]
	if machine.station == "":
		state.append(machine.get_status_text())
	for recipe in get_recipes():
		state.append(logic.has_available(Database.craftings[recipe]["Ingredients"], 1))
	for item in get_input_items():
		state.append(_get_pocket_amount(item))
	for upgrade in Database.get_upgrades_for(machine.item_name):
		state.append(_get_pocket_amount(upgrade))
	return state

# Что выбрано при открытии: рецепт Loop, текущее задание или первый рецепт станции
func _get_default_recipe() -> String:
	if machine is StoneFurnace:
		var furnace_recipes: Array[String] = get_recipes()
		if furnace_recipes.has(machine.progress_recipe):
			return machine.progress_recipe
		if furnace_recipes.has(machine.auto_recipe):
			return machine.auto_recipe
		for item in machine.input:
			var input_recipe: String = machine._find_recipe_for(item)
			if furnace_recipes.has(input_recipe):
				return input_recipe
		return furnace_recipes[0] if not furnace_recipes.is_empty() else ""
	if machine.auto_recipe != "":
		return machine.auto_recipe
	if not machine.queue.is_empty() and Database.craftings.has(machine.queue[0]["Recipe"]):
		return machine.queue[0]["Recipe"]
	var recipes: Array[String] = get_recipes()
	return recipes[0] if not recipes.is_empty() else ""

func _recipe_icon_item(recipe: String) -> String:
	var result: String = Database.get_recipe_result(recipe)
	return result if result != "" else Database.craftings[recipe]["Ingredients"].keys()[0]

func _pocket() -> Node:
	return GameManager.player.inventory if GameManager.player else null

func _get_pocket_amount(item: String) -> int:
	return _pocket().get_amount(item) if _pocket() else 0

# ---------- вид ----------
# Панель — PanelContainer → отступы PAD → столбец (VBox). Строки — HBox, всё растянуто по ширине

func _rebuild() -> void:
	var had_focus: bool = amount_field != null and amount_field.has_focus()
	if window:
		window.queue_free()
		window = null
	led = null
	recipe_label = null
	flow = null
	fuel_flow = null
	furnace_display_recipe = ""
	amount_field = null
	shown_state = []
	if machine == null:
		return
	logic.machine = machine
	var panel_width: float = FURNACE_WIDTH if machine is StoneFurnace else WIDTH
	if machine is StoneFurnace:
		if selected == "" or not Database.craftings.has(selected) or Database.craftings[selected]["Station"] != machine.station:
			selected = _get_default_recipe()
		if selected != "" and machine.progress_recipe == "":
			machine.select_recipe(selected)
	elif selected == "" or not Database.craftings.has(selected) or Database.craftings[selected]["Station"] != machine.station:
		selected = _get_default_recipe()
	shown_state = get_shown_state()
	window = PanelContainer.new()
	var panel_style: StyleBoxFlat = UiStyle.floating_style()
	if machine is StoneFurnace:
		# Референс: крупная почти непрозрачная плашка с тонкой светлой рамкой и мягкой тенью
		panel_style = UiStyle.floating_style(Color("1a2133"), 0.97, UiStyle.STEEL)
		panel_style.set_corner_radius_all(6)
		panel_style.shadow_size = 6
		panel_style.shadow_color = Color(0, 0, 0, 0.38)
		panel_style.shadow_offset = Vector2(0, 3)
	window.add_theme_stylebox_override("panel", panel_style)
	window.custom_minimum_size = Vector2(panel_width, 0.0)
	add_child(window)
	var margin: MarginContainer = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(FURNACE_MARGIN) if machine is StoneFurnace else int(PAD))
	window.add_child(margin)
	var column: VBoxContainer = _vbox(margin, 6 if machine is StoneFurnace else 8)
	_build_header(column)
	var header_line: ColorRect = _divider(column)
	if machine is StoneFurnace:
		header_line.color = Color(UiStyle.DIVIDER, 0.45)
	if machine.station == "":
		_build_status(column)
		var no_inputs: Array[String] = []
		_build_flow(column, no_inputs)
	elif machine is StoneFurnace:
		_build_stone_furnace(column)
	elif selected != "":
		_build_recipes(column)
		_build_selected(column)
		_build_controls(column)
	if Time.get_ticks_msec() < message_end:
		_label(column, message[0], message[1]).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var upgrades: Array[String] = Database.get_upgrades_for(machine.item_name)
	if not upgrades.is_empty():
		_divider(column)
		_build_upgrades(column, upgrades)
	# Печь открывается компактно в правом нижнем углу; прочие станции остаются боковыми панелями.
	var height: float = window.get_combined_minimum_size().y
	window.size = Vector2(panel_width, height)
	var panel_x: float = size.x - panel_width - MARGIN
	var panel_y: float = roundf(size.y * 0.5) if machine is StoneFurnace else clampf(roundf((size.y - height) / 2.0), TOP_LIMIT, maxf(size.y - BOTTOM_LIMIT - height, TOP_LIMIT))
	window.position = Vector2(panel_x, panel_y)
	if had_focus:
		amount_field.grab_focus()
		amount_field.caret_column = amount_field.text.length()
	pressed_key = ""
	shake_key = ""
	flash_items.clear()
	if animate_open:
		animate_open = false
		var target_x: float = window.position.x
		window.position.x += SLIDE
		window.modulate.a = 0.0
		var tween: Tween = window.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(window, "position:x", target_x, 0.12)
		tween.tween_property(window, "modulate:a", 1.0, 0.12)

# Шапка печи как на референсе: крупная иконка, название и крестик в углу.
# Остальные станции сохраняют прежнюю строку состояния.
func _build_header(column: VBoxContainer) -> void:
	if machine is StoneFurnace:
		_build_furnace_header(column)
		return
	var row: HBoxContainer = _hbox(column, 8)
	var titles: VBoxContainer = _vbox(row, 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title: Label = UiStyle.make_label(titles, machine.item_name, Vector2.ZERO, UiStyle.WHITE, true)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var state_row: HBoxContainer = _hbox(titles, 5)
	var state: Array = get_state()
	var led_box: CenterContainer = CenterContainer.new()
	state_row.add_child(led_box)
	led = ColorRect.new()
	led.custom_minimum_size = Vector2(5, 5)
	led.color = machine.get_led_color()
	led_box.add_child(led)
	_label(state_row, state[0], state[1])
	if machine.station != "" and get_jobs_left() > 0:
		_label(state_row, "%d left" % get_jobs_left(), UiStyle.STEEL)
	var esc: Label = _label(row, "Esc", UiStyle.STEEL)
	esc.size_flags_horizontal = Control.SIZE_SHRINK_END
	esc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

func _build_furnace_header(column: VBoxContainer) -> void:
	var row: HBoxContainer = _hbox(column, 8)
	row.custom_minimum_size.y = 34.0
	var icon: TextureRect = TextureRect.new()
	icon.texture = Database.get_item_icon(machine.item_name)
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var title: Label = UiStyle.make_label(row, machine.item_name, Vector2.ZERO, UiStyle.WHITE, true)
	title.label_settings.font_size = 16
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_furnace_close_button(row)

func _furnace_close_button(row: HBoxContainer) -> void:
	var button: Button = _button(row, "×", UiStyle.NAVY_2, true, close, Vector2(22, 22), "furnace_close")
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "hover", "pressed"]:
		var bg: Color = UiStyle.NAVY_2 if state == "normal" else UiStyle.NAVY_3 if state == "hover" else UiStyle.NAVY_1
		var style: StyleBoxFlat = UiStyle.panel_style(bg, UiStyle.STEEL)
		style.set_corner_radius_all(4)
		style.set_content_margin_all(0)
		button.add_theme_stylebox_override(state, style)

# Бур: его состояние строками
func _build_status(column: VBoxContainer) -> void:
	var lines: VBoxContainer = _vbox(column, 4)
	for line in machine.get_status_text().split("\n").slice(0, 5):
		_label(lines, line, UiStyle.LIGHT)

# Плитки рецептов; больше GRID_ROWS рядов — прокрутка колесом. Бледная плитка — сырья сейчас нет
func _build_recipes(column: VBoxContainer) -> void:
	var recipes: Array[String] = get_recipes()
	var rows: int = maxi(ceili(recipes.size() / float(GRID_COLUMNS)), 1)
	var shown_rows: int = mini(rows, GRID_ROWS)
	grid_scroll = clampi(grid_scroll, 0, rows - shown_rows)
	var grid_size: Vector2 = Vector2(GRID_COLUMNS * (TILE + TILE_GAP) - TILE_GAP, shown_rows * (TILE + TILE_GAP) - TILE_GAP)
	var grid: Control = Control.new()
	grid.custom_minimum_size = grid_size + Vector2(8, 0)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(grid)
	grid.gui_input.connect(_on_grid_wheel.bind(rows - shown_rows))
	# Один результат из разного сырья (слиток из руды и из пыли) — в углу маленькое сырьё
	var result_count: Dictionary = {}
	for recipe in recipes:
		result_count[_recipe_icon_item(recipe)] = result_count.get(_recipe_icon_item(recipe), 0) + 1
	for index in recipes.size():
		var row: int = floori(index / float(GRID_COLUMNS)) - grid_scroll
		if row < 0 or row >= shown_rows:
			continue
		var recipe: String = recipes[index]
		var at: Vector2 = Vector2((index % GRID_COLUMNS) * (TILE + TILE_GAP), row * (TILE + TILE_GAP))
		var tile: Panel = UiStyle.make_slot(grid, Rect2(at, Vector2(TILE, TILE)))
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		tile.tooltip_text = Database.get_recipe_title(recipe)
		var is_ready: bool = logic.has_available(Database.craftings[recipe]["Ingredients"], 1)
		UiStyle.make_icon(tile, _recipe_icon_item(recipe), Rect2(4, 4, 32, 32), not is_ready)
		if result_count[_recipe_icon_item(recipe)] > 1:
			UiStyle.make_icon(tile, Database.craftings[recipe]["Ingredients"].keys()[0], Rect2(2, 22, 16, 16))
		if recipe == machine.auto_recipe:
			_fill(tile, Rect2(TILE - 8, 3, 5, 5), UiStyle.STEEL if machine.paused else UiStyle.ORANGE)
		if recipe == selected:
			UiStyle.make_frame(grid, Rect2(at - Vector2(2, 2), Vector2(TILE + 4, TILE + 4)))
		var hover: Panel = UiJuice.make_hover_frame(grid, Rect2(at - Vector2(1, 1), Vector2(TILE + 2, TILE + 2)))
		tile.gui_input.connect(_on_click.bind(_pick.bind(recipe), "tile:" + recipe))
		tile.mouse_entered.connect(_on_tile_hover.bind(tile, hover, Database.get_recipe_title(recipe)))
		tile.mouse_exited.connect(_on_tile_hover.bind(tile, hover, ""))
		_play_effects(tile, "tile:" + recipe)
	if rows > shown_rows:
		_fill(grid, Rect2(grid_size.x + 5, 0, 2, grid_size.y), UiStyle.NAVY_0)
		_fill(grid, Rect2(grid_size.x + 5, grid_size.y * grid_scroll / rows, 2, grid_size.y * shown_rows / rows), UiStyle.STEEL)

# Выбранный рецепт: «название — время» и поток вход → стрелки → выход
func _build_selected(column: VBoxContainer) -> void:
	var head: HBoxContainer = _hbox(column, 6)
	recipe_label = _label(head, Database.get_recipe_title(selected), UiStyle.WHITE)
	recipe_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipe_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label(head, "%s s" % String.num(Database.craftings[selected].get("Time", 1.0)), UiStyle.STEEL)
	_build_flow(column, get_input_items())

# Поток: ячейки входа, полоска прогресса, ячейки выхода. Ячейки ужимаются, если их много.
# Предметы между ячейками и карманом носит перенос мышью (UI/Inventory/item_transfer.gd): щелчок по ячейке
# забирает в карман, щелчок по сырью в кармане кладёт во вход — как с ящиком
func _build_flow(column: VBoxContainer, inputs: Array[String]) -> void:
	transfer_cells.clear()
	var outputs: Array[String] = []
	outputs.assign(machine.output.keys())
	var placeholder: String = Database.get_recipe_result(selected) if selected != "" and outputs.is_empty() else ""
	var cells: int = inputs.size() + maxi(outputs.size(), 1)
	var inner: float = WIDTH - PAD * 2.0
	var side: float = clampf(floorf((inner - FLOW_MIN - CELL_GAP * (cells + 1)) / cells), CELL_MIN, CELL)
	var row: HBoxContainer = _hbox(column, int(CELL_GAP))
	for item in inputs:
		_add_input_cell(row, item, side)
	flow = Control.new()
	flow.custom_minimum_size = Vector2(FLOW_MIN, side)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.draw.connect(_draw_flow.bind(flow))
	row.add_child(flow)
	for item in outputs:
		_add_output_cell(row, item, side, false)
	if outputs.is_empty():
		_add_output_cell(row, placeholder, side, true)
	if outputs.size() > 1:
		var take_all: Button = _button(column, "Take all", UiStyle.NAVY_3, true, _take, Vector2(0, 22), "all")
		take_all.size_flags_horizontal = Control.SIZE_SHRINK_END
		take_all.tooltip_text = "Take everything ready"

# Ячейка входа: сколько в машине (справа внизу), сколько нужно на крафт (слева вверху, ×2).
# Красная рамка — на N крафтов не хватает ни во входе, ни в кармане
func _add_input_cell(row: HBoxContainer, item: String, side: float) -> void:
	var ingredients: Dictionary = Database.craftings[selected]["Ingredients"] if selected != "" else {}
	var inside: int = machine.get_stock(item)
	var cell: Panel = _make_cell(row, item, side, inside, inside == 0 and ingredients.has(item))
	var need: int = ingredients.get(item, 0)
	if need > 0:
		var per_craft: Label = UiStyle.make_label(cell, "x%d" % need, Vector2(2, 0), UiStyle.LIGHT)
		per_craft.label_settings.font_size = 10
		if logic.get_available(item) < need * amount:
			UiStyle.make_frame(cell, Rect2(Vector2.ZERO, Vector2(side, side)), UiStyle.RED, 1)
	var usage: String = "per craft: %d" % need if need > 0 else "not used by this recipe"
	cell.tooltip_text = "%s\nIn machine: %d    %s\nPocket: %d\nClick: take    Click in pocket: put in" % [item, inside, usage, _get_pocket_amount(item)]
	transfer_cells.append({Control = cell, Item = item, Kind = "in"})
	_play_effects(cell, "in:" + item)
	if flash_items.has(item):
		_flash.call_deferred(cell)

# Ячейка выхода: готовое; щелчок — забрать в карман. Пусто — бледный результат рецепта
func _add_output_cell(row: HBoxContainer, item: String, side: float, is_placeholder: bool) -> void:
	var cell: Panel = _make_cell(row, item, side, 0 if is_placeholder else machine.output.get(item, 0), is_placeholder)
	if is_placeholder:
		cell.tooltip_text = "Nothing ready"
		return
	cell.tooltip_text = "%s: %d ready\nClick: take" % [item, machine.output[item]]
	transfer_cells.append({Control = cell, Item = item, Kind = "out"})
	_play_effects(cell, "out:" + item)

func _make_cell(row: HBoxContainer, item: String, side: float, count: int, faded: bool) -> Panel:
	var cell: Panel = UiStyle.make_slot(row, Rect2(Vector2.ZERO, Vector2(side, side)))
	cell.custom_minimum_size = Vector2(side, side)
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon_side: float = roundf(side * 0.7)
	if item != "":
		UiStyle.make_icon(cell, item, Rect2(Vector2.ONE * roundf((side - icon_side) / 2.0), Vector2.ONE * icon_side), faded)
	if count > 0:
		var label: Label = UiStyle.make_label(cell, UiStyle.format_count(count), Vector2(1, side - 16))
		label.size = Vector2(side - 3, 16)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hover: Panel = UiJuice.make_hover_frame(cell, Rect2(Vector2.ZERO, Vector2(side, side)))
	cell.mouse_entered.connect(func() -> void:
		hover.visible = true
		UiJuice.hover(cell, true))
	cell.mouse_exited.connect(func() -> void:
		hover.visible = false
		UiJuice.hover(cell, false))
	return cell

# Полоска прогресса текущего крафта между входом и выходом. Над ней — значок Loop или паузы
func _draw_flow(target: Control) -> void:
	if not is_instance_valid(machine):
		return
	var track: Rect2 = Rect2(0, roundf(target.size.y / 2.0) - 2.0, target.size.x, 6)
	target.draw_rect(track, UiStyle.NAVY_0)
	target.draw_rect(track, UiStyle.NAVY_3, false, 1.0)
	var progress: float = clampf(machine.get_progress_ratio(), 0.0, 1.0)
	if progress > 0.0:
		var fill: Color = UiStyle.STEEL if machine.paused else UiStyle.ORANGE
		target.draw_rect(Rect2(track.position + Vector2.ONE, Vector2(roundf((track.size.x - 2.0) * progress), track.size.y - 2.0)), fill)
	var mark: Texture2D = null
	if machine.paused:
		mark = icons["pause"]
	elif machine.auto_recipe != "":
		mark = icons["loop"]
	if mark:
		var mark_size: Vector2 = mark.get_size() / 2.0
		target.draw_texture_rect(mark, Rect2(Vector2(roundf((target.size.x - mark_size.x) / 2.0), track.position.y - 6.0 - mark_size.y), mark_size), false, UiStyle.LIGHT)

# Сколько: [-] [число] [+] [Max]; ниже ▶ N, ∞ (у ручной станции его нет) и ■
func _build_controls(column: VBoxContainer) -> void:
	var amount_row: HBoxContainer = _hbox(column, 6)
	_button(amount_row, "-", UiStyle.NAVY_3, amount > 1, _change_amount.bind(-1), Vector2(32, CONTROL_HEIGHT), "minus")
	amount_field = LineEdit.new()
	amount_field.text = str(amount)
	amount_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount_field.max_length = 4
	amount_field.custom_minimum_size = Vector2(0, CONTROL_HEIGHT)
	amount_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	amount_field.add_theme_stylebox_override("normal", UiStyle.panel_style(UiStyle.NAVY_0, UiStyle.NAVY_3))
	amount_field.add_theme_stylebox_override("focus", UiStyle.panel_style(UiStyle.NAVY_0, UiStyle.STEEL))
	amount_field.add_theme_font_override("font", FONT)
	amount_field.add_theme_font_size_override("font_size", 12)
	amount_field.text_changed.connect(_on_amount_typed)
	amount_field.text_submitted.connect(func(_text: String) -> void: amount_field.release_focus())
	amount_row.add_child(amount_field)
	_button(amount_row, "+", UiStyle.NAVY_3, true, _change_amount.bind(1), Vector2(32, CONTROL_HEIGHT), "plus")
	_button(amount_row, "Max", UiStyle.NAVY_3, true, _set_max, Vector2(52, CONTROL_HEIGHT), "max")
	var mode_row: HBoxContainer = _hbox(column, 6)
	# Craft не гаснет, а бледнеет: нажатие без сырья покачивает кнопку и подсвечивает, чего не хватает
	var block_reason: String = logic.get_block_reason(selected, amount)
	var craft: Button = _button(mode_row, str(amount), ACCENT if block_reason == "" else ACCENT.darkened(0.5), true, _make, Vector2(0, CONTROL_HEIGHT), "craft")
	craft.icon = icons["play"]
	craft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	craft.tooltip_text = "Craft %d" % amount if block_reason == "" else block_reason
	if block_reason != "":
		craft.add_theme_color_override("font_color", UiStyle.LIGHT)
	if not machine.is_manual():
		var is_loop: bool = machine.auto_recipe == selected
		var loop: Button = _button(mode_row, "", LOOP_ON if is_loop and not machine.paused else UiStyle.NAVY_3, true, _toggle_endless, Vector2(0, CONTROL_HEIGHT), "loop", is_loop)
		loop.icon = icons["pause"] if is_loop and machine.paused else icons["loop"]
		loop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not is_loop:
			loop.tooltip_text = "Loop: keep making this from what arms bring"
		else:
			loop.tooltip_text = "Paused: click to go on" if machine.paused else "Loop on: click to pause"
	var can_stop: bool = machine.has_job() or machine.auto_recipe != "" or machine.paused
	var stop: Button = _button(mode_row, "", UiStyle.NAVY_3, can_stop, _stop, Vector2(36, CONTROL_HEIGHT), "stop")
	stop.icon = icons["stop"]
	stop.tooltip_text = "Stop: cancel crafts and Loop"

func _build_upgrades(column: VBoxContainer, upgrades: Array[String]) -> void:
	for upgrade in upgrades:
		var level: int = machine.get_upgrade_level(upgrade)
		var stats: Dictionary = Database.upgrades[upgrade]
		var row: HBoxContainer = _hbox(column, 6)
		_icon(row, upgrade, 24).modulate.a = 0.5 if level == 0 else 1.0
		var text: VBoxContainer = _vbox(row, 0)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(text, "%s  %d/%d" % [upgrade, level, stats["Max"]], UiStyle.WHITE)
		_label(text, "+%d%% speed" % roundi(stats.get("Speed", 0.0) * 100.0), UiStyle.STEEL)
		_button(row, "-", UiStyle.NAVY_3, level > 0, _remove_upgrade.bind(upgrade), Vector2(28, 26), "up-:" + upgrade).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_button(row, "+", UiStyle.NAVY_3, machine.can_install(upgrade) and _get_pocket_amount(upgrade) > 0, _install_upgrade.bind(upgrade), Vector2(28, 26), "up+:" + upgrade).size_flags_vertical = Control.SIZE_SHRINK_CENTER

# ---------- кирпичики ----------

func _vbox(parent: Control, separation: int) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _hbox(parent: Control, separation: int) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _label(parent: Control, text: String, color: Color) -> Label:
	var label: Label = UiStyle.make_label(parent, text, Vector2.ZERO, color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _icon(parent: Control, item: String, side: float) -> TextureRect:
	var icon: TextureRect = UiStyle.make_icon(parent, item, Rect2(0, 0, side, side))
	icon.custom_minimum_size = Vector2(side, side)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon

func _divider(parent: Control) -> ColorRect:
	var line: ColorRect = UiStyle.make_divider(parent, Rect2(0, 0, 0, 1))
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line

func _fill(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var fill: ColorRect = ColorRect.new()
	fill.position = rect.position
	fill.size = rect.size
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fill)
	return fill

# Кнопка: цвет фона, под курсором светлее, нажатая темнее; неактивная — серая.
# Включённый Loop (glow) — с яркой рамкой: видно, что режим «зажат». key — для отклика после перестройки
func _button(parent: Control, text: String, color: Color, enabled: bool, action: Callable, min_size: Vector2, key: String, glow: bool = false) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = min_size
	button.disabled = not enabled
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text == "" else HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_constant_override("outline_size", 4)
	button.add_theme_constant_override("h_separation", 6)
	button.add_theme_color_override("font_outline_color", Color.BLACK)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, UiStyle.WHITE)
	button.add_theme_color_override("font_disabled_color", UiStyle.STEEL)
	button.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.3))
	var looks: Dictionary = {"normal": color, "hover": color.lightened(0.18), "pressed": color.darkened(0.15), "disabled": UiStyle.NAVY_2}
	for state in looks:
		var style: StyleBoxFlat = UiStyle.panel_style(looks[state], UiStyle.WHITE if glow and state != "disabled" else Color(looks[state]).darkened(0.55))
		style.set_corner_radius_all(3)
		if glow:
			style.set_border_width_all(2)
		style.set_content_margin_all(2)
		style.content_margin_left = 6
		style.content_margin_right = 6
		button.add_theme_stylebox_override(state, style)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(func() -> void: _press(action, key))
	parent.add_child(button)
	_play_effects(button, key)
	return button

# Действие, потом перестройка; нажатие (или ошибку) доиграет новая кнопка с тем же ключом
func _press(action: Callable, key: String) -> void:
	pressed_key = key
	action.call()
	_rebuild()

func _play_effects(control: Control, key: String) -> void:
	if key == "":
		return
	# После раскладки контейнером: у кнопки уже есть размер и место
	if key == shake_key:
		(func() -> void: UiJuice.shake(control)).call_deferred()
	elif key == pressed_key:
		(func() -> void: UiJuice.press(control)).call_deferred()

func _flash(control: Control) -> void:
	control.modulate = UiJuice.ERROR_FLASH
	control.create_tween().tween_property(control, "modulate", Color.WHITE, UiJuice.SHAKE_TIME * 1.5)

# Плитка под курсором: светлая рамка и подсветка, название рецепта — в строке выбранного
func _on_tile_hover(tile: Control, hover: Panel, title: String) -> void:
	hover.visible = title != ""
	UiJuice.hover(tile, title != "")
	if recipe_label:
		recipe_label.text = title if title != "" else Database.get_recipe_title(selected)

func _on_click(event: InputEvent, action: Callable, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_press(action, key)

func _on_grid_wheel(event: InputEvent, max_scroll: int) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		grid_scroll = maxi(grid_scroll - 1, 0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		grid_scroll = mini(grid_scroll + 1, max_scroll)
	else:
		return
	accept_event()
	_rebuild()

# Число вписано руками: только цифры, не меньше 1. Панель перестроится, когда поле отпустят
func _on_amount_typed(text: String) -> void:
	var digits: String = ""
	for character in text:
		if character >= "0" and character <= "9":
			digits += character
	if digits != text:
		amount_field.text = digits
		amount_field.caret_column = digits.length()
	amount = maxi(digits.to_int(), 1)

# ---------- перенос мышью (UI/Inventory/item_transfer.gd) ----------
# Для переноса панель — как окно ящика: get_drop_rect, get_hovered_item, deposit, withdraw и storage
# (get_items, get_free_space, remove). Положить можно только сырьё станции — во вход; забрать — из выхода
# или входа (из той ячейки, над которой курсор)

func get_drop_rect() -> Rect2:
	return window.get_global_rect() if window else Rect2()

# Куда прилетает предмет из кармана: ячейка входа (запомнена до перестройки панели)
func get_drop_point(_item: String) -> Vector2:
	return last_drop_point if last_drop_point != Vector2.ZERO else get_drop_rect().get_center()

func get_hovered_item() -> String:
	if machine == null or not GameManager.is_mouse_in_window:
		return ""
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for cell in transfer_cells:
		if is_instance_valid(cell["Control"]) and cell["Control"].get_global_rect().has_point(mouse_pos):
			if not cell.get("Available", true):
				return ""
			hovered_kind = cell["Kind"]
			return cell["Item"]
	return ""

func get_items() -> Dictionary:
	var items: Dictionary = machine.output.duplicate() if machine else {}
	if machine:
		for item in machine.input:
			items[item] = items.get(item, 0) + machine.input[item]
		if machine is StoneFurnace and machine.fuel_item != "":
			items[machine.fuel_item] = items.get(machine.fuel_item, 0) + machine.fuel_count
	return items

func get_free_space(item: String) -> int:
	if machine is StoneFurnace:
		return machine.get_insert_space(item)
	return 9999 if machine and machine.accepts_input(item) else 0

# Убрать из машины (стопку бросили в мир): сначала из ячейки под курсором
func remove(item: String, count: int) -> void:
	var taken: int = _take_from_machine(item, count)
	if taken > 0:
		_after_transfer(item, "")

# Из кармана во вход: сколько легло. Не сырьё этой станции — покачивание панели
func deposit(item: String, count: int = -1) -> int:
	var have: int = _get_pocket_amount(item)
	var amount_to_move: int = have if count < 0 else mini(count, have)
	var moved: int = 0
	if machine:
		if machine is StoneFurnace and Database.items.get(item, {}).get("Fuel_Time", 0.0) > 0.0:
			moved = machine.put_fuel(item, amount_to_move)
		else:
			moved = machine.put_input(item, amount_to_move)
	if moved <= 0:
		if machine and not machine.accepts_input(item) and not (machine is StoneFurnace and Database.items.get(item, {}).get("Fuel_Time", 0.0) > 0.0):
			GameManager.show_text("Not used here", machine.global_position, GameManager.TEXT_BAD)
		return 0
	EventBus.remove_item_from_inventory.emit(item, moved)
	# Куда прилетит иконка (UI/Inventory/item_transfer.gd) — ячейка входа, пока панель не перестроилась
	var kind: String = "fuel" if machine is StoneFurnace and Database.items.get(item, {}).get("Fuel_Time", 0.0) > 0.0 else "in"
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

# Забрать из ячейки, над которой курсор (вход или выход), остальное — из другой
func _take_from_machine(item: String, count: int) -> int:
	var taken: int = 0
	if machine is StoneFurnace and hovered_kind == "fuel":
		taken = machine.take_fuel(item, count)
	elif hovered_kind == "in":
		taken = machine.take_input(item, count)
		taken += machine.extract_item(item, count - taken)
	else:
		taken = machine.extract_item(item, count)
		taken += machine.take_input(item, count - taken)
	return taken

# После переноса — пружинка на ячейке и сразу новая панель
func _after_transfer(item: String, kind: String) -> void:
	pressed_key = "%s:%s" % [kind if kind != "" else hovered_kind, item]
	_rebuild()

func _get_cell_center(kind: String, item: String) -> Vector2:
	for cell in transfer_cells:
		var matches_item: bool = cell["Item"] == item or (kind == "fuel" and cell["Item"] == "")
		if cell["Kind"] == kind and matches_item and is_instance_valid(cell["Control"]):
			return cell["Control"].get_global_rect().get_center()
	return get_drop_rect().get_center()

# ---------- действия ----------

func _show_message(text: String, color: Color) -> void:
	message = [text, color]
	message_end = Time.get_ticks_msec() + roundi(MESSAGE_TIME * 1000.0)

func _pick(recipe: String) -> void:
	selected = recipe
	amount = 1
	if machine is StoneFurnace:
		machine.select_recipe(recipe)

# Shift — по 10, Ctrl — сразу максимум / минимум
func _change_amount(direction: int) -> void:
	if Input.is_key_pressed(KEY_CTRL):
		amount = maxi(logic.get_max_amount(selected), 1) if direction > 0 else 1
	else:
		amount = maxi(amount + direction * (10 if Input.is_key_pressed(KEY_SHIFT) else 1), 1)

func _set_max() -> void:
	amount = maxi(logic.get_max_amount(selected), 1)

# Ровно N: заказ на N крафтов, чего не хватает во входе — докладывается туда из кармана. Loop не трогается:
# заказ идёт первым, потом машина продолжит Loop. Не хватает — покачивание и вспышка ячеек
func _make() -> void:
	if logic.get_block_reason(selected, amount) != "":
		shake_key = "craft"
		pressed_key = ""
		var ingredients: Dictionary = Database.craftings[selected]["Ingredients"]
		for item in ingredients:
			if logic.get_available(item) < ingredients[item] * amount:
				flash_items.append(item)
		return
	var result: Array = logic.craft(selected, amount)
	if not result.is_empty():
		_show_message(result[0], result[1])

# Loop: включить на выбранном рецепте (рецепт меняется всегда); на нём же — пауза и снова дальше
func _toggle_endless() -> void:
	if machine.auto_recipe != selected:
		machine.select_recipe(selected)
	else:
		machine.set_paused(not machine.paused)

func _take() -> void:
	machine.collect_output()

func _stop() -> void:
	machine.stop()

# Деталь улучшения — из кармана
func _install_upgrade(upgrade: String) -> void:
	if not machine.can_install(upgrade) or _get_pocket_amount(upgrade) <= 0:
		return
	EventBus.remove_item_from_inventory.emit(upgrade, 1)
	machine.install_upgrade(upgrade)
	GameManager.show_text("%s installed" % upgrade, machine.global_position, GameManager.TEXT_GOOD)

func _remove_upgrade(upgrade: String) -> void:
	if machine.get_upgrade_level(upgrade) <= 0:
		return
	if _pocket().get_free_space(upgrade) < 1:
		_show_message("Inventory full", UiStyle.RED)
		return
	machine.remove_upgrade(upgrade)
	EventBus.add_item_to_inventory.emit(upgrade, 1)
	GameManager.show_text("+1 %s" % upgrade, machine.global_position)
