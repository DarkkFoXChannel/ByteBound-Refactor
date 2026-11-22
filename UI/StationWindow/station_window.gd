extends Control

# Окно машины (F) — одно для всех станций, как в Captain of Industry (макет B3, docs/DESIGN.md). Слева —
# продукты с названиями, справа — способы сделать выбранный продукт, под ними — производство: ячейки
# входа с названиями, полоска прогресса, выход; у печи ниже топка, у электрических машин — энергия.
# У способа каждый ингредиент — своей строкой «иконка, название ×N», а стрелка, результат и время стоят
# в постоянных колонках. Щелчок по способу выбирает рецепт, повторный — снимает выбор (машина стоит).
# Сменить рецепт можно, когда в машине нет сырья и готового другого рецепта. Кнопок заказа нет: машина
# сама делает, сколько хватает сырья. Предметы носит перенос мышью (UI/Inventory/item_transfer.gd):
# щелчок по ячейке — в карман, по сырью в кармане — во вход. Состояния без слов: красная рамка — чего
# не хватает, жёлтая — выход полон. У бура рецептов нет — строки состояния. Окно собирается кодом
# заново, только когда меняется видимое; полоски и огонёк перерисовываются каждый кадр

const WIDTH: float = 500.0
const STATUS_WIDTH: float = 300.0
const MARGIN: float = 10.0
const PAD: float = 10.0
const GAP: float = 10.0
const RADIUS: int = 8
const SECTION_RADIUS: int = 7
const ROW_RADIUS: int = 5
const LIST_WIDTH: float = 150.0
const LIST_ROW: float = 30.0
const LIST_GAP: float = 3.0
const LIST_VISIBLE: int = 9
const ICON: float = 20.0
const LINE: float = 22.0
const LINE_GAP: float = 4.0
const METHOD_PAD: float = 7.0
const METHOD_SEPARATION: float = 6.0
const ARROW_WIDTH: float = 14.0
const OUT_WIDTH: float = 48.0
const TIME_WIDTH: float = 50.0
const SLOT: float = 36.0
const OUT_SLOT: float = 44.0
const TRACK_HEIGHT: float = 10.0
const BAR_HEIGHT: float = 6.0
const FONT: Font = preload("res://Core/Fonts/Monocraft.ttf")
const FONT_SIZE: int = 12
const REFRESH_TIME: float = 0.25
const MESSAGE_TIME: float = 3.0
# Сколько места окно оставляет сверху (верхняя панель) и снизу (вкладки построек)
const TOP_LIMIT: float = 44.0
const BOTTOM_LIMIT: float = 60.0
const SLIDE: float = 24.0
# Продукт рецептов без результата (топливо генератора и котла)
const POWER: String = "#power"
const OTHER_PANELS: Array[String] = ["storage_panel", "beacon_panel", "network_panel", "robot_arm_panel", "disk_workbench_panel", "network_io_panel"]
# Значки рисуются вдвое крупнее, как буквы шрифта
const ARROW: PackedStringArray = ["....X..", ".....X.", "XXXXXXX", ".....X.", "....X.."]
const CLOCK: PackedStringArray = ["..XXX..", ".X...X.", "X..X..X", "X..XX.X", "X.....X", ".X...X.", "..XXX.."]
const CROSS: PackedStringArray = ["X.....X", ".X...X.", "..X.X..", "...X...", "..X.X..", ".X...X.", "X.....X"]
const FLAME: PackedStringArray = ["....X....", "...XX....", "...XXX...", "..XXXX.X.", "..XXXXXX.", ".XXXXXXX.", ".XXX.XXX.", ".XX...XX.", "..XXXXX.."]

var machine: Machine = null
# Выбранный рецепт машины (её auto_recipe), "" — не выбран: машина стоит
var selected: String = ""
# Продукт, способы которого видны справа
var viewed_product: String = ""
var message: Array = []
var message_end: int = 0
var refresh_timer: float = 0.0
var shown_state: Array = []
var window: PanelContainer = null
var led: Control = null
# Полоски прогресса, топлива и энергии — перерисовываются каждый кадр
var bars: Array[Control] = []
var list_scroll: ScrollContainer = null
var list_offset: int = 0
var animate_open: bool = false
# Отклик на последнее действие — доигрывается на элементе с этим ключом после перестройки:
# пружинка нажатия, покачивание (нельзя) и красная вспышка ячеек, которые мешают
var pressed_key: String = ""
var shake_key: String = ""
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
var bar_style: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameManager.station_window = self
	storage = self
	EventBus.station_opened.connect(open)
	for entry: Array in [["arrow", ARROW], ["clock", CLOCK], ["cross", CROSS], ["flame", FLAME]]:
		icons[entry[0]] = UiStyle.make_pixel_texture(entry[1], Color.WHITE)
	icons["empty_fuel"] = load("res://UI/StationWindow/fuel_flame_silhouette.png")
	var shader: Shader = Shader.new()
	# Силуэт пустой ячейки: один цвет без светотени — подсказка, что сюда кладут
	shader.code = "shader_type canvas_item; uniform vec4 silhouette_color : source_color = vec4(0.62, 0.67, 0.77, 0.55); void fragment() { vec4 source = texture(TEXTURE, UV); COLOR = vec4(silhouette_color.rgb, source.a * silhouette_color.a); }"
	silhouette_material = ShaderMaterial.new()
	silhouette_material.shader = shader
	bar_style.anti_aliasing = false

func _exit_tree() -> void:
	if GameManager.station_window == self:
		GameManager.station_window = null

func _input(event: InputEvent) -> void:
	if machine != null and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_play_pending_effects()
	if machine == null:
		return
	if not is_instance_valid(machine) or machine.is_queued_for_deletion() or not GameManager.is_in_reach(machine.global_position) or _is_other_panel_open():
		close()
		return
	if led:
		led.queue_redraw()
	for bar in bars:
		if is_instance_valid(bar):
			bar.queue_redraw()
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
	viewed_product = ""
	list_offset = 0
	list_scroll = null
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

func refresh() -> void:
	if machine and get_shown_state() != shown_state:
		_rebuild()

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
		# Результат из закрытой эры (Network Link до цифровой) не показываем
		var product: String = Database.get_recipe_result(recipe)
		if product != "" and not Database.is_item_open(product):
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

# Состояние машины: [текст, цвет]. В окне не пишется — по нему окно понимает, что пора перестроиться
func get_state() -> Array:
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

# Всё, что видно в окне, кроме огонька и полосок (они рисуются каждый кадр)
func get_shown_state() -> Array:
	var state: Array = [machine.auto_recipe, viewed_product, machine.input.duplicate(), machine.output.duplicate(),
		machine.upgrades.duplicate(), get_state(), Time.get_ticks_msec() < message_end]
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace:
		state.append_array([furnace.fuel_item, furnace.fuel_count, furnace.fuel_remaining > 0.0])
	for upgrade in Database.get_upgrades_for(machine.item_name):
		state.append(_get_pocket_amount(upgrade))
	return state

# Выбранный рецепт — тот, что держит машина. Новая машина выбирает его сама по первому сырью —
# тогда справа сразу видны его способы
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
	if is_instance_valid(list_scroll):
		list_offset = list_scroll.scroll_vertical
	if window:
		window.queue_free()
		window = null
	led = null
	list_scroll = null
	bars.clear()
	transfer_cells.clear()
	shown_state = []
	if machine == null:
		return
	_sync_selected()
	shown_state = get_shown_state()
	var panel_width: float = WIDTH if machine.station != "" else STATUS_WIDTH
	window = PanelContainer.new()
	var style: StyleBoxFlat = UiStyle.soft_style(UiStyle.SOFT_WINDOW, RADIUS, UiStyle.SOFT_EDGE, 2)
	style.set_content_margin_all(PAD)
	style.shadow_color = Color(0, 0, 0, 0.28)
	style.shadow_size = 2
	style.shadow_offset = Vector2(0, 4)
	window.add_theme_stylebox_override("panel", style)
	window.custom_minimum_size = Vector2(panel_width, 0.0)
	window.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(window)
	var column: VBoxContainer = _vbox(window, 8)
	_build_header(column)
	if machine.station == "":
		_build_status(column)
	else:
		var body: HBoxContainer = _hbox(column, int(GAP))
		_build_product_list(body)
		var right: VBoxContainer = _vbox(body, 8)
		right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_build_methods(right)
		_build_production(right)
	var upgrades: Array[String] = Database.get_upgrades_for(machine.item_name)
	if not upgrades.is_empty():
		_build_upgrades(column, upgrades)
	if Time.get_ticks_msec() < message_end:
		_label(column, message[0], message[1])
	var height: float = window.get_combined_minimum_size().y
	window.size = Vector2(panel_width, height)
	window.position = Vector2(size.x - panel_width - MARGIN, clampf(roundf((size.y - height) / 2.0), TOP_LIMIT, maxf(size.y - BOTTOM_LIMIT - height, TOP_LIMIT)))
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

# Шапка: значок постройки, название, огонёк состояния, крестик
func _build_header(column: VBoxContainer) -> void:
	var row: HBoxContainer = _hbox(column, 8)
	row.custom_minimum_size.y = 28.0
	_texture(row, Database.get_item_icon(machine.item_name), 24.0)
	var title: Label = UiStyle.make_label(row, machine.item_name, Vector2.ZERO, UiStyle.WHITE, true)
	title.label_settings.font_size = 16
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	led = Control.new()
	led.custom_minimum_size = Vector2(8, 8)
	led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	led.mouse_filter = Control.MOUSE_FILTER_IGNORE
	led.draw.connect(_draw_led.bind(led))
	row.add_child(led)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var close_button: Button = _soft_button(row, "close", close, Vector2(26, 26))
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_center_icon(close_button, icons["cross"], Vector2(14, 14), UiStyle.LIGHT)

# Бур: его состояние строками
func _build_status(column: VBoxContainer) -> void:
	var lines: VBoxContainer = _vbox(_section(column, 8), 4)
	for line in machine.get_status_text().split("\n").slice(0, 5):
		_label(lines, line, UiStyle.LIGHT)

# Продукты станции: щелчок показывает справа способы. Оранжевая рамка — продукт выбранного рецепта
func _build_product_list(body: HBoxContainer) -> void:
	var products: Array[String] = get_products()
	var box: PanelContainer = _section(body, 5)
	box.custom_minimum_size.x = LIST_WIDTH
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var shown_rows: int = clampi(products.size(), 1, LIST_VISIBLE)
	list_scroll = ScrollContainer.new()
	list_scroll.custom_minimum_size.y = shown_rows * LIST_ROW + (shown_rows - 1) * LIST_GAP
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var scrollbar: VScrollBar = list_scroll.get_v_scroll_bar()
	scrollbar.custom_minimum_size.x = 4.0
	scrollbar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	scrollbar.add_theme_stylebox_override("grabber", UiStyle.soft_style(UiStyle.STEEL, 2))
	scrollbar.add_theme_stylebox_override("grabber_highlight", UiStyle.soft_style(UiStyle.LIGHT, 2))
	scrollbar.add_theme_stylebox_override("grabber_pressed", UiStyle.soft_style(UiStyle.ORANGE, 2))
	box.add_child(list_scroll)
	var rows: VBoxContainer = _vbox(list_scroll, int(LIST_GAP))
	var selected_row: Control = null
	for product in products:
		var is_selected: bool = selected != "" and get_product(selected) == product
		var is_viewed: bool = product == viewed_product
		var bg: Color = UiStyle.NAVY_3 if is_selected else UiStyle.NAVY_2 if is_viewed else Color(UiStyle.NAVY_2, 0.0)
		var button: Button = _row_button(rows, "product:" + product, _view.bind(product), bg, is_selected)
		button.custom_minimum_size.y = LIST_ROW
		# Колесо над строкой прокручивает список
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		var content: HBoxContainer = _content(button, Vector2(7, 0), 8)
		_texture(content, _get_product_icon(product), ICON)
		var product_label: Label = _label(content, get_product_name(product), UiStyle.WHITE if is_selected or is_viewed else UiStyle.LIGHT)
		product_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		product_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if is_selected:
			selected_row = button
	# Прокрутка переживает перестройку; при открытии выбранный продукт — на виду
	if products.size() > LIST_VISIBLE:
		_restore_scroll(list_scroll, list_offset, selected_row if animate_open else null)

func _restore_scroll(scroll: ScrollContainer, offset: int, show_row: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(scroll):
		return
	if show_row and is_instance_valid(show_row):
		scroll.ensure_control_visible(show_row)
	else:
		scroll.scroll_vertical = offset

# Способы сделать продукт: ингредиенты строками, стрелка, результат, время
func _build_methods(right: VBoxContainer) -> void:
	for recipe in get_methods(viewed_product):
		_build_method(right, recipe)

func _build_method(right: VBoxContainer, recipe: String) -> void:
	var data: Dictionary = Database.craftings[recipe]
	var ingredients: Dictionary = data["Ingredients"]
	var is_selected: bool = recipe == selected
	var button: Button = _row_button(right, "method:" + recipe, _pick.bind(recipe), UiStyle.NAVY_3 if is_selected else UiStyle.NAVY_2, is_selected)
	button.custom_minimum_size.y = ingredients.size() * LINE + (ingredients.size() - 1) * LINE_GAP + METHOD_PAD * 2.0
	if shake_key == "methods":
		pending_effects.append([button, "shake"])
	var content: HBoxContainer = _content(button, Vector2(METHOD_PAD + 1.0, METHOD_PAD), int(METHOD_SEPARATION))
	var ingredient_column: VBoxContainer = _vbox(content, int(LINE_GAP))
	ingredient_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Ширина колонки ингредиентов постоянная: стрелка, результат и время не сдвигаются
	var column_width: float = _get_right_width() - METHOD_PAD * 2.0 - 2.0 - ARROW_WIDTH - OUT_WIDTH - TIME_WIDTH - METHOD_SEPARATION * 3.0
	for item: String in ingredients:
		var line: HBoxContainer = _hbox(ingredient_column, 6)
		line.custom_minimum_size.y = LINE
		_item_icon(line, item, ICON)
		var count_text: String = "×%d" % int(ingredients[item])
		_fit_label(line, item, UiStyle.WHITE, column_width - ICON - 6.0 - 5.0 - _text_width(count_text))
		_label(line, count_text, UiStyle.LIGHT)
	var arrow: TextureRect = _texture(content, icons["arrow"], ARROW_WIDTH)
	arrow.custom_minimum_size = Vector2(ARROW_WIDTH, 10)
	arrow.modulate = UiStyle.LIGHT
	var out: HBoxContainer = _hbox(content, 3)
	out.custom_minimum_size.x = OUT_WIDTH
	out.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_texture(out, _get_product_icon(get_product(recipe)), ICON)
	if get_product(recipe) == POWER:
		_label(out, "%dW" % roundi(float(data.get("Power", 0.0))), UiStyle.LIGHT)
	else:
		_label(out, "×%d" % Database.get_recipe_amount(recipe), UiStyle.LIGHT)
	var time_box: HBoxContainer = _hbox(content, 4)
	time_box.custom_minimum_size.x = TIME_WIDTH
	time_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	time_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	time_box.alignment = BoxContainer.ALIGNMENT_END
	var clock: TextureRect = _texture(time_box, icons["clock"], 14.0)
	clock.modulate = UiStyle.LIGHT
	var seconds: float = float(data.get("Time", 1.0))
	_label(time_box, "%ss" % (str(roundi(seconds)) if is_equal_approx(seconds, roundf(seconds)) else String.num(seconds, 1)), UiStyle.LIGHT)

# Производство: вход → прогресс → выход; у печи топка, у электрических машин энергия
func _build_production(right: VBoxContainer) -> void:
	var column: VBoxContainer = _vbox(_section(right, 8), 8)
	var flow: HBoxContainer = _hbox(column, 10)
	var inputs: VBoxContainer = _vbox(flow, 6)
	inputs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	inputs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ingredients: Dictionary = Database.craftings[selected]["Ingredients"] if selected != "" else {}
	for item: String in ingredients:
		var count: int = machine.get_stock(item)
		_add_input_row(inputs, item, count, count < int(ingredients[item]))
	# Сырьё прошлого рецепта не прячем: его забирают щелчком, иначе рецепт не сменить
	for item: String in machine.input:
		if not ingredients.has(item):
			_add_input_row(inputs, item, machine.input[item], false)
	if inputs.get_child_count() == 0:
		_slot(inputs, SLOT)
	var track: Control = Control.new()
	track.custom_minimum_size = Vector2(40, TRACK_HEIGHT)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.draw.connect(_draw_progress.bind(track))
	flow.add_child(track)
	bars.append(track)
	var outputs: VBoxContainer = _vbox(flow, 6)
	outputs.size_flags_horizontal = Control.SIZE_SHRINK_END
	outputs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_build_outputs(outputs)
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace:
		_build_fuel(column, furnace)
	elif machine.power_use > 0.0:
		var power_row: HBoxContainer = _hbox(column, 8)
		var bolt: TextureRect = _texture(power_row, UiIcons.get_texture("energy"), 16.0)
		bolt.modulate = UiStyle.LIGHT
		_add_bar(power_row, _draw_power)

func _add_input_row(parent: VBoxContainer, item: String, count: int, missing: bool) -> void:
	var row: HBoxContainer = _hbox(parent, 8)
	_add_cell(row, item, count, "in", SLOT, missing)
	_fit_label(row, item, UiStyle.RED if missing else UiStyle.LIGHT, 110.0)

# Выход: результат выбранного рецепта (пустой — силуэт), готовое других рецептов, у топлива — энергия
func _build_outputs(outputs: VBoxContainer) -> void:
	var result: String = Database.get_recipe_result(selected) if selected != "" else ""
	if selected != "" and result == "":
		var power_slot: Panel = _slot(outputs, OUT_SLOT)
		power_slot.tooltip_text = machine.get_status_text()
		var bolt: TextureRect = _center_icon(power_slot, UiIcons.get_texture("energy"), Vector2(24, 24), UiStyle.YELLOW if machine.is_working else UiStyle.STEEL)
		bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif result != "":
		_add_cell(outputs, result, machine.output.get(result, 0), "out", OUT_SLOT, false, machine.get_alert() == "Output full")
	for item: String in machine.output:
		if item != result:
			_add_cell(outputs, item, machine.output[item], "out", OUT_SLOT)
	if outputs.get_child_count() == 0:
		_slot(outputs, OUT_SLOT)

# Топка печи: запас угля, огонёк и сколько горит текущий уголь. Нет топлива, а сырьё есть — красная рамка
func _build_fuel(column: VBoxContainer, furnace: StoneFurnace) -> void:
	var row: HBoxContainer = _hbox(column, 8)
	var recipe: String = furnace.get_current_recipe()
	var no_fuel: bool = furnace.fuel_count <= 0 and furnace.fuel_remaining <= 0.0 and recipe != "" and furnace.has_ingredients(recipe)
	_add_cell(row, furnace.fuel_item, furnace.fuel_count, "fuel", SLOT, no_fuel)
	var flame: TextureRect = _texture(row, icons["flame"], 18.0)
	flame.modulate = UiStyle.FIRE if furnace.fuel_remaining > 0.0 else UiStyle.STEEL
	_add_bar(row, _draw_fuel)

func _add_bar(row: HBoxContainer, draw_method: Callable) -> void:
	var bar: Control = Control.new()
	bar.custom_minimum_size = Vector2(40, BAR_HEIGHT)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(draw_method.bind(bar))
	row.add_child(bar)
	bars.append(bar)

func _build_upgrades(column: VBoxContainer, upgrades: Array[String]) -> void:
	var lines: VBoxContainer = _vbox(_section(column, 8), 6)
	for upgrade in upgrades:
		var level: int = machine.get_upgrade_level(upgrade)
		var stats: Dictionary = Database.upgrades[upgrade]
		var row: HBoxContainer = _hbox(lines, 8)
		var upgrade_icon: TextureRect = _item_icon(row, upgrade, ICON)
		upgrade_icon.modulate.a = 0.5 if level == 0 else 1.0
		var upgrade_label: Label = _label(row, "%s %d/%d" % [upgrade, level, int(stats["Max"])], UiStyle.WHITE if level > 0 else UiStyle.LIGHT)
		upgrade_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		upgrade_label.tooltip_text = "+%d%% speed" % roundi(float(stats.get("Speed", 0.0)) * 100.0)
		upgrade_label.mouse_filter = Control.MOUSE_FILTER_PASS
		var minus: Button = _soft_button(row, "up-:" + upgrade, _remove_upgrade.bind(upgrade), Vector2(24, 24), level > 0)
		minus.text = "-"
		var plus: Button = _soft_button(row, "up+:" + upgrade, _install_upgrade.bind(upgrade), Vector2(24, 24), machine.can_install(upgrade) and _get_pocket_amount(upgrade) > 0)
		plus.text = "+"

# Ячейка предмета. Пустая — силуэт того, что сюда кладут; красная рамка — не хватает, жёлтая — полна
func _add_cell(parent: Control, item: String, count: int, kind: String, side: float, missing: bool = false, full: bool = false) -> Panel:
	var cell: Panel = _slot(parent, side, UiStyle.RED if missing else UiStyle.YELLOW if full else Color.TRANSPARENT)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon_side: float = roundf(side * 0.6)
	if item != "":
		var item_icon: TextureRect = _center_icon(cell, Database.get_item_icon(item), Vector2.ONE * icon_side, Color.WHITE)
		if count <= 0:
			item_icon.material = silhouette_material
	elif kind == "fuel":
		_center_icon(cell, icons["empty_fuel"], Vector2.ONE * icon_side, Color.WHITE).material = silhouette_material
	if count > 0:
		var count_label: Label = UiStyle.make_label(cell, UiStyle.format_count(count), Vector2.ZERO)
		count_label.size = Vector2(side - 4.0, 16.0)
		count_label.position = Vector2(1.0, side - 16.0)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hover: Panel = UiJuice.make_hover_frame(cell, Rect2(Vector2.ZERO, Vector2(side, side)))
	cell.mouse_entered.connect(func() -> void:
		hover.visible = true
		UiJuice.hover(cell, true))
	cell.mouse_exited.connect(func() -> void:
		hover.visible = false
		UiJuice.hover(cell, false))
	transfer_cells.append({Control = cell, Item = item, Kind = kind, Available = item != "" and count > 0})
	_play_effects(cell, "%s:%s" % [kind, item])
	if flash_items.has(item):
		pending_effects.append([cell, "flash"])
	return cell

func _slot(parent: Control, side: float, border: Color = Color.TRANSPARENT) -> Panel:
	var cell: Panel = Panel.new()
	cell.custom_minimum_size = Vector2(side, side)
	cell.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = UiStyle.soft_style(UiStyle.SOFT_SLOT, ROW_RADIUS, border, 2 if border.a > 0.0 else 0)
	if border.a <= 0.0:
		# Вдавленная ячейка: тень по верху
		style.border_width_top = 2
		style.border_color = Color(0, 0, 0, 0.35)
	cell.add_theme_stylebox_override("panel", style)
	parent.add_child(cell)
	return cell

# ---------- рисование каждый кадр ----------

func _draw_led(target: Control) -> void:
	if is_instance_valid(machine):
		target.draw_circle(target.size / 2.0, 4.0, machine.get_led_color())

func _draw_bar(target: Control, ratio: float, color: Color, height: float) -> void:
	var rect: Rect2 = Rect2(0.0, roundf((target.size.y - height) / 2.0), target.size.x, height)
	bar_style.set_corner_radius_all(int(height / 2.0))
	bar_style.bg_color = UiStyle.SOFT_SLOT
	target.draw_style_box(bar_style, rect)
	if ratio > 0.0:
		bar_style.bg_color = color
		target.draw_style_box(bar_style, Rect2(rect.position, Vector2(maxf(roundf(rect.size.x * minf(ratio, 1.0)), height), height)))

func _draw_progress(target: Control) -> void:
	if is_instance_valid(machine):
		_draw_bar(target, machine.get_progress_ratio(), UiStyle.ORANGE, TRACK_HEIGHT)

func _draw_fuel(target: Control) -> void:
	var furnace: StoneFurnace = machine as StoneFurnace
	if furnace and is_instance_valid(furnace):
		_draw_bar(target, furnace.fuel_remaining / furnace.fuel_duration if furnace.fuel_duration > 0.0 else 0.0, UiStyle.FIRE, BAR_HEIGHT)

func _draw_power(target: Control) -> void:
	if not is_instance_valid(machine):
		return
	var ratio: float = machine.get_power_ratio()
	_draw_bar(target, maxf(ratio, 0.0), UiStyle.GREEN if ratio >= 1.0 else UiStyle.YELLOW, BAR_HEIGHT)

# ---------- кирпичики ----------

func _get_right_width() -> float:
	return WIDTH - PAD * 2.0 - LIST_WIDTH - GAP

func _get_product_icon(product: String) -> Texture2D:
	return UiIcons.get_texture("energy") if product == POWER else Database.get_item_icon(product)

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

# Группа на тёмном фоне со скруглением (список, производство, улучшения)
func _section(parent: Control, padding: float) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = UiStyle.soft_style(UiStyle.SOFT_SECTION, SECTION_RADIUS)
	style.set_content_margin_all(padding)
	box.add_theme_stylebox_override("panel", style)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

# Содержимое кнопки-строки: растянуто по кнопке с отступами, щелчки не перехватывает
func _content(button: Button, padding: Vector2, separation: int) -> HBoxContainer:
	var content: HBoxContainer = HBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = padding.x
	content.offset_right = -padding.x
	content.offset_top = padding.y
	content.offset_bottom = -padding.y
	content.add_theme_constant_override("separation", separation)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	return content

func _label(parent: Control, text: String, color: Color) -> Label:
	var label: Label = UiStyle.make_label(parent, text, Vector2.ZERO, color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _text_width(text: String) -> float:
	return FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x

# Название во всю длину, а если не влезает в max_width — с многоточием
func _fit_label(parent: Control, text: String, color: Color, max_width: float) -> Label:
	var label: Label = _label(parent, text, color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = minf(_text_width(text) + 4.0, maxf(max_width, 16.0))
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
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

func _item_icon(parent: Control, item: String, side: float) -> TextureRect:
	return _texture(parent, Database.get_item_icon(item), side)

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

# Строка-кнопка (продукт или способ): фон, под курсором светлее; выбранная — с оранжевой рамкой
func _row_button(parent: Control, key: String, action: Callable, bg: Color, is_selected: bool) -> Button:
	var button: Button = Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border: Color = UiStyle.ORANGE if is_selected else Color.TRANSPARENT
	var width: int = 2 if is_selected else 0
	button.add_theme_stylebox_override("normal", UiStyle.soft_style(bg, ROW_RADIUS, border, width))
	button.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.NAVY_3 if is_selected else UiStyle.NAVY_3.darkened(0.12), ROW_RADIUS, border, width))
	button.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.SOFT_SECTION, ROW_RADIUS, border, width))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(func() -> void: _press(action, key))
	parent.add_child(button)
	_play_effects(button, key)
	return button

# Небольшая кнопка (крестик, улучшения): мягкий фон, неактивная — бледная
func _soft_button(parent: Control, key: String, action: Callable, min_size: Vector2, enabled: bool = true) -> Button:
	var button: Button = Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = min_size
	button.disabled = not enabled
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	button.add_theme_color_override("font_color", UiStyle.WHITE)
	button.add_theme_color_override("font_hover_color", UiStyle.WHITE)
	button.add_theme_color_override("font_disabled_color", UiStyle.STEEL)
	button.add_theme_stylebox_override("normal", UiStyle.soft_style(UiStyle.NAVY_2, ROW_RADIUS))
	button.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.NAVY_3, ROW_RADIUS))
	button.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.SOFT_SECTION, ROW_RADIUS))
	button.add_theme_stylebox_override("disabled", UiStyle.soft_style(Color(UiStyle.NAVY_2, 0.5), ROW_RADIUS))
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
	if key == shake_key:
		pending_effects.append([control, "shake"])
	elif key == pressed_key:
		pending_effects.append([control, "press"])

func _play_pending_effects() -> void:
	for effect in pending_effects:
		var target: Variant = effect[0]
		if not is_instance_valid(target) or not target.is_inside_tree():
			continue
		if effect[1] == "shake":
			UiJuice.shake(target)
		elif effect[1] == "press":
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
	return window.get_global_rect() if window else Rect2()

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

# Из кармана во вход (уголь печи — в топку): сколько легло. Не подходит — покачивание и надпись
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
			GameManager.show_text("Not used here", machine.global_position, GameManager.TEXT_BAD)
			# Рецепт не выбран — покачиваются способы: выбери, что делать
			if selected == "" and not machine.auto_pick:
				shake_key = "methods"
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

# После переноса — пружинка на ячейке и сразу новое окно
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

func _view(product: String) -> void:
	viewed_product = product

# Щелчок по способу: выбрать рецепт; по выбранному — снять выбор, машина встаёт. Сменить нельзя, пока
# во входе чужое сырьё или в выходе другой продукт: способ покачивается, мешающие ячейки вспыхивают
func _pick(recipe: String) -> void:
	if recipe == selected:
		machine.stop()
		selected = ""
		return
	var blockers: Array[String] = _get_blockers(recipe)
	if not blockers.is_empty():
		shake_key = "method:" + recipe
		flash_items = blockers
		return
	if machine.progress_recipe != recipe:
		machine.progress = 0.0
		machine.progress_recipe = ""
	machine.select_recipe(recipe)
	selected = recipe
	viewed_product = get_product(recipe)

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
