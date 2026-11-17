extends Control

# Панель принтера и сканера сети (F): справа, как панель машины. Выбрать предмет — любой, чтобы участок
# завода можно было собрать заранее, до сети: принтер печатает его со склада, сканер принимает только его
# (у сканера первая плитка — Any, любой предмет). Поиск по названию, на плитке — сколько этого в сети.
# Внизу — лоток принтера или очередь сканера и Take. Почему стоит — в шапке (get_problem)

const WIDTH: float = 296.0
const MARGIN: float = 10.0
const PAD: float = 14.0
const TILE: float = 40.0
const TILE_GAP: float = 4.0
const GRID_COLUMNS: int = 6
const GRID_ROWS: int = 4
const REFRESH_TIME: float = 0.25
const ACCENT: Color = Color("b8642a")
const TOP_LIMIT: float = 44.0
const BOTTOM_LIMIT: float = 60.0
const SLIDE: float = 24.0
const OTHER_PANELS: Array[String] = ["station_window", "crafting_menu", "storage_panel", "beacon_panel", "list_panel", "network_panel", "robot_arm_panel", "disk_workbench_panel"]

var building: Machine = null
var search: String = ""
var grid_scroll: int = 0
var refresh_timer: float = 0.0
var shown_state: Array = []
var window: Panel = null
var search_field: LineEdit = null
var led: ColorRect = null
var animate_open: bool = false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameManager.network_io_panel = self
	EventBus.network_io_opened.connect(open)

func _exit_tree() -> void:
	if GameManager.network_io_panel == self:
		GameManager.network_io_panel = null

func _input(event: InputEvent) -> void:
	if building == null:
		return
	# Поле поиска в фокусе: Esc и щелчок мимо поля снимают фокус
	if search_field and search_field.has_focus():
		if event.is_action_pressed("ui_cancel"):
			search_field.release_focus()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not search_field.get_global_rect().has_point(event.position):
			search_field.release_focus()
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if building == null:
		return
	if not is_instance_valid(building) or building.is_queued_for_deletion() or not GameManager.is_in_reach(building.global_position) or _is_other_panel_open():
		close()
		return
	if led:
		led.color = building.get_led_color()
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		if get_shown_state() != shown_state:
			_rebuild()

func is_open() -> bool:
	return building != null

func open(target: Node) -> void:
	if not (target is Printer or target is Scanner):
		return
	for panel_name in OTHER_PANELS:
		var panel: Variant = GameManager.get(panel_name)
		if panel and panel.has_method("close"):
			panel.close()
	building = target
	search = ""
	grid_scroll = 0
	animate_open = true
	_rebuild()

func close() -> void:
	building = null
	_rebuild()

# Открылось другое окно — это закрывается само
func _is_other_panel_open() -> bool:
	for panel_name in OTHER_PANELS:
		var panel: Variant = GameManager.get(panel_name)
		if panel and (panel.is_open() if panel.has_method("is_open") else panel.visible):
			return true
	return false

# ---------- данные ----------

func is_printer() -> bool:
	return building is Printer

func get_choice() -> String:
	return (building as Printer).print_item if is_printer() else (building as Scanner).filter_item

# Все предметы игры по порядку Database; поиск — по названию. У сканера первым — "" (Any)
func get_items() -> Array[String]:
	var result: Array[String] = []
	var query: String = search.strip_edges().to_lower()
	if not is_printer() and query == "":
		result.append("")
	for item in Database.items:
		if query == "" or item.to_lower().contains(query):
			result.append(item)
	return result

func get_network_amount(item: String) -> int:
	var network: DataNetwork = building.get_signal_network()
	return network.get_amount(item) if network and item != "" else 0

func get_shown_state() -> Array:
	var state: Array = [get_problem(), get_choice(), search, grid_scroll, building.output.duplicate(), building.input.duplicate(), building.get_signal_network() != null]
	for item in get_items().slice(grid_scroll * GRID_COLUMNS, (grid_scroll + GRID_ROWS) * GRID_COLUMNS):
		state.append(get_network_amount(item))
	return state

# ---------- вид ----------

func _rebuild() -> void:
	var had_focus: bool = search_field != null and search_field.has_focus()
	if window:
		window.queue_free()
		window = null
	search_field = null
	led = null
	shown_state = []
	if building == null:
		return
	shown_state = get_shown_state()
	window = Panel.new()
	window.add_theme_stylebox_override("panel", UiStyle.floating_style())
	add_child(window)
	var y: float = _build_header()
	y = _build_choice(y)
	y = _build_grid(y)
	y = _build_tray(y)
	var height: float = y + 6.0
	window.size = Vector2(WIDTH, height)
	window.position = Vector2(size.x - WIDTH - MARGIN, clampf(roundf((size.y - height) / 2.0), TOP_LIMIT, maxf(size.y - BOTTOM_LIMIT - height, TOP_LIMIT)))
	if had_focus:
		search_field.grab_focus()
		search_field.caret_column = search.length()
	if animate_open:
		animate_open = false
		var target_x: float = window.position.x
		window.position.x += SLIDE
		window.modulate.a = 0.0
		var tween: Tween = window.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(window, "position:x", target_x, 0.12)
		tween.tween_property(window, "modulate:a", 1.0, 0.12)

func _build_header() -> float:
	UiStyle.make_icon(window, building.item_name, Rect2(PAD - 4, 8, 28, 28))
	UiStyle.make_label(window, building.item_name, Vector2(PAD + 30, 3), UiStyle.WHITE, true)
	var problem: String = get_problem()
	var state: String = problem if problem != "" else ("Printing" if is_printer() else ("Scanning" if not building.input.is_empty() else "Ready"))
	led = _fill(window, Rect2(PAD + 31, 30, 5, 5), building.get_led_color())
	var state_label: Label = UiStyle.make_label(window, state, Vector2(PAD + 41, 24), UiStyle.ORANGE if problem != "" else UiStyle.GREEN)
	state_label.size = Vector2(WIDTH - PAD * 2.0 - 45.0, 16)
	state_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var esc: Label = UiStyle.make_label(window, "Esc", Vector2(WIDTH - PAD - 30, 6), UiStyle.STEEL)
	esc.size = Vector2(30, 16)
	esc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiStyle.make_divider(window, Rect2(1, 44, WIDTH - 2, 1))
	return 52.0

# Что выбрано: ячейка, название и сколько этого в сети
func _build_choice(y: float) -> float:
	var choice: String = get_choice()
	var slot: Panel = UiStyle.make_slot(window, Rect2(PAD, y, 34, 34))
	if choice != "":
		UiStyle.make_icon(slot, choice, Rect2(5, 5, 24, 24))
	else:
		_any_mark(slot, Vector2(34, 34))
	var title: String = choice if choice != "" else ("Pick an item to print" if is_printer() else "Any item")
	var name_label: Label = UiStyle.make_label(window, title, Vector2(PAD + 42, y), UiStyle.WHITE if choice != "" else UiStyle.LIGHT)
	name_label.size = Vector2(WIDTH - PAD * 2.0 - 42.0, 16)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var note: String = "Prints from network storage" if is_printer() else "Takes from arms into the network"
	if building.get_signal_network() == null:
		note = "No network signal yet"
	elif choice != "":
		note = "In network: %d" % get_network_amount(choice)
	UiStyle.make_label(window, note, Vector2(PAD + 42, y + 17), UiStyle.STEEL)
	return y + 44.0

# Поиск и сетка предметов; больше GRID_ROWS рядов — колесо
func _build_grid(y: float) -> float:
	UiStyle.make_magnifier(window, Vector2(PAD, y + 4), UiStyle.LIGHT)
	search_field = UiStyle.make_search_field(window, Rect2(PAD + 24, y, WIDTH - PAD * 2.0 - 24.0, 26), "Search")
	search_field.text = search
	search_field.text_changed.connect(_on_search_changed)
	y += 34.0
	var items: Array[String] = get_items()
	var rows: int = maxi(ceili(items.size() / float(GRID_COLUMNS)), 1)
	var shown_rows: int = mini(rows, GRID_ROWS)
	grid_scroll = clampi(grid_scroll, 0, rows - shown_rows)
	var grid: Control = Control.new()
	grid.position = Vector2(PAD, y)
	grid.size = Vector2(GRID_COLUMNS * (TILE + TILE_GAP) - TILE_GAP, shown_rows * (TILE + TILE_GAP) - TILE_GAP)
	window.add_child(grid)
	grid.gui_input.connect(_on_grid_wheel.bind(rows - shown_rows))
	var is_online: bool = building.get_signal_network() != null
	for index in items.size():
		var row: int = floori(index / float(GRID_COLUMNS)) - grid_scroll
		if row < 0 or row >= shown_rows:
			continue
		var item: String = items[index]
		var at: Vector2 = Vector2((index % GRID_COLUMNS) * (TILE + TILE_GAP), row * (TILE + TILE_GAP))
		var tile: Panel = UiStyle.make_slot(grid, Rect2(at, Vector2(TILE, TILE)))
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		if item == "":
			_any_mark(tile, Vector2(TILE, TILE))
		else:
			var amount: int = get_network_amount(item)
			UiStyle.make_icon(tile, item, Rect2(4, 4, 32, 32), is_printer() and is_online and amount == 0)
			if amount > 0:
				var count: Label = UiStyle.make_label(tile, UiStyle.format_count(amount), Vector2(1, 23))
				count.size = Vector2(TILE - 4.0, 16)
				count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if item == get_choice():
			UiStyle.make_frame(grid, Rect2(at - Vector2(2, 2), Vector2(TILE + 4, TILE + 4)))
		var hover: Panel = UiStyle.make_frame(grid, Rect2(at - Vector2(1, 1), Vector2(TILE + 2, TILE + 2)), UiStyle.LIGHT, 1)
		hover.visible = false
		tile.gui_input.connect(_on_click.bind(_pick.bind(item)))
		tile.mouse_entered.connect(func() -> void: hover.visible = true)
		tile.mouse_exited.connect(func() -> void: hover.visible = false)
		UiJuice.attach(tile)
	if items.is_empty():
		UiStyle.make_label(window, "Nothing found", Vector2(PAD, y + 4), UiStyle.STEEL)
		return y + 28.0
	if rows > shown_rows:
		var track: float = grid.size.y
		_fill(window, Rect2(WIDTH - PAD + 5, y, 2, track), UiStyle.NAVY_0)
		_fill(window, Rect2(WIDTH - PAD + 5, y + track * grid_scroll / rows, 2, track * shown_rows / rows), UiStyle.STEEL)
	return y + grid.size.y + 10.0

# Лоток принтера (что напечатано и ждёт руку) или очередь сканера; Take — забрать в карман
func _build_tray(y: float) -> float:
	UiStyle.make_divider(window, Rect2(1, y, WIDTH - 2, 1))
	y += 8.0
	var items: Dictionary = building.get_collectable()
	var x: float = PAD
	for item in items.keys().slice(0, 4):
		var slot: Panel = UiStyle.make_slot(window, Rect2(x, y, 34, 34))
		UiStyle.make_icon(slot, item, Rect2(5, 3, 24, 24))
		var count: Label = UiStyle.make_label(slot, UiStyle.format_count(items[item]), Vector2(1, 18))
		count.size = Vector2(31, 16)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		x += 38.0
	if items.is_empty():
		UiStyle.make_slot(window, Rect2(PAD, y, 34, 34))
		UiStyle.make_label(window, "Tray empty" if is_printer() else "Nothing to scan", Vector2(PAD + 42, y + 9), UiStyle.STEEL)
	_button(window, Rect2(WIDTH - PAD - 80, y + 4, 80, 26), "Take", not items.is_empty(), _take)
	return y + 44.0

# Плитка «любой предмет»: звёздочка
func _any_mark(parent: Control, cell: Vector2) -> void:
	var mark: Label = UiStyle.make_label(parent, "Any", Vector2(0, roundf(cell.y / 2.0) - 9.0), UiStyle.LIGHT)
	mark.size = Vector2(cell.x, 16)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _fill(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var fill: ColorRect = ColorRect.new()
	fill.position = rect.position
	fill.size = rect.size
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fill)
	return fill

func _button(parent: Control, rect: Rect2, text: String, enabled: bool, action: Callable) -> Panel:
	var style: StyleBoxFlat = UiStyle.panel_style(ACCENT, ACCENT.darkened(0.55))
	style.set_corner_radius_all(3)
	var button: Panel = Panel.new()
	button.position = rect.position
	button.size = rect.size
	button.add_theme_stylebox_override("panel", style)
	parent.add_child(button)
	var label: Label = UiStyle.make_label(button, text, Vector2(0, roundf((rect.size.y - 16.0) / 2.0) - 1.0), UiStyle.WHITE)
	label.size = Vector2(rect.size.x, 16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if enabled:
		button.gui_input.connect(_on_click.bind(action))
		button.mouse_entered.connect(func() -> void: style.bg_color = ACCENT.lightened(0.18))
		button.mouse_exited.connect(func() -> void: style.bg_color = ACCENT)
		UiJuice.attach(button)
	else:
		button.modulate = Color(1, 1, 1, 0.4)
	return button

func _on_click(event: InputEvent, action: Callable) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		action.call()
		accept_event()
		_rebuild()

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

func _on_search_changed(text: String) -> void:
	search = text
	grid_scroll = 0
	_rebuild()

# ---------- действия ----------

func _pick(item: String) -> void:
	if is_printer():
		(building as Printer).set_print_item(item)
	else:
		(building as Scanner).set_filter_item(item)

func _take() -> void:
	building.collect_output()

func get_problem() -> String:
	return (building as Printer).get_problem() if is_printer() else (building as Scanner).get_problem()
