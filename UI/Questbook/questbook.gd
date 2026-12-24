extends Control

# Полноэкранный квестбук: слева оглавление — эпохи и главы, справа карта заданий
# выбранной главы. Данные лежат в Questbook/questbook_data.gd, состояние — в Tutorial.
# Узлы: серый замок — закрыто, жёлтый — доступно, жёлтый с «!» — награда ждёт,
# зелёный — завершено. Клик по доступному узлу открывает панель задания.
# Закрывается Esc; на карте мира тоже прячется.

const Data = preload("res://Questbook/questbook_data.gd")
const MARGIN: float = 0.0
const HEADER_HEIGHT: float = 42.0
const SIDEBAR_WIDTH: float = 246.0
const CONTENT_PAD: float = 18.0
const GROUP_HEIGHT: float = 28.0
const CHAPTER_HEIGHT: float = 30.0
const NODE_WIDTH: float = 116.0
const NODE_HEIGHT: float = 86.0
const NODE_GAP_X: float = 150.0
const NODE_GAP_Y: float = 125.0
const TILE_SIZE: float = 56.0
const TILE_ICON: float = 36.0
const DETAIL_WIDTH: float = 300.0
const DETAIL_GAP: float = 14.0
var DETAIL_TOP: float = 60.0
# Состояние задания: закрыто, доступно, условия выполнены (ждёт награду), завершено
const STATE_LOCKED: int = 0
const STATE_AVAILABLE: int = 1
const STATE_READY: int = 2
const STATE_COMPLETED: int = 3

var is_open: bool = false
var selected_chapter_id: String = ""
var selected_quest_id: String = ""

var _window: Panel
var _content: Control
var _detail: Panel = null
var _chapter_rows: Dictionary = {}
var _map: QuestMap = null
var _map_viewport: Control = null
var _map_views: Dictionary = {}

# Карта главы: рисует фон-сетку и связи под узлами. Узлы — обычные Control,
# поэтому их можно двигать и наполнять содержимым независимо от линий.
class QuestMap extends Control:
	signal view_changed(zoom_value: float, pan_value: Vector2)

	const GRID_STEP: float = 32.0
	const MIN_ZOOM: float = 0.55
	const MAX_ZOOM: float = 1.8
	const ZOOM_STEP: float = 1.12
	const DRAG_THRESHOLD: float = 6.0
	const GRID_COLOR: Color = Color(1, 1, 1, 0.025)
	const LINK_LOCKED: Color = Color("252c44")
	const LINK_ACTIVE: Color = Color("ff9a3c")
	const LINK_ACTIVE_DARK: Color = Color("7a4c1e")
	const LINK_OPTIONAL: Color = Color("64708a")
	const LINK_DONE: Color = Color("8fdc6a")
	const LINK_DONE_DARK: Color = Color("3d6b2f")

	var links: Array = []
	var zoom_value: float = 1.0
	var is_dragging: bool = false
	var was_dragged: bool = false
	var _drag_start: Vector2 = Vector2.ZERO
	var _pan_start: Vector2 = Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = false

	func fit_graph(graph_origin: Vector2, graph_size: Vector2) -> void:
		var available: Vector2 = get_parent_control().size - Vector2(56.0, 56.0)
		var fit_zoom: float = minf(available.x / maxf(graph_size.x, 1.0), available.y / maxf(graph_size.y, 1.0))
		zoom_value = clampf(minf(fit_zoom, 1.0), MIN_ZOOM, MAX_ZOOM)
		scale = Vector2.ONE * zoom_value
		position = (get_parent_control().size - graph_size * zoom_value) * 0.5 - graph_origin * zoom_value
		view_changed.emit(zoom_value, position)

	func set_view(new_zoom: float, new_position: Vector2) -> void:
		zoom_value = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
		scale = Vector2.ONE * zoom_value
		position = new_position
		view_changed.emit(zoom_value, position)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					is_dragging = true
					was_dragged = false
					_drag_start = get_parent_control().get_global_transform().affine_inverse() * event.global_position
					_pan_start = position
				else:
					is_dragging = false
				if was_dragged:
					accept_event()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var multiplier: float = ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
				_zoom_at(event.global_position, multiplier)
				accept_event()
		elif event is InputEventMouseMotion and is_dragging:
			var pointer: Vector2 = get_parent_control().get_global_transform().affine_inverse() * event.global_position
			if not was_dragged and pointer.distance_to(_drag_start) >= DRAG_THRESHOLD:
				was_dragged = true
			if was_dragged:
				position = _pan_start + pointer - _drag_start
				view_changed.emit(zoom_value, position)
				accept_event()

	func _zoom_at(global_pointer: Vector2, multiplier: float) -> void:
		var parent: Control = get_parent_control()
		var pointer: Vector2 = parent.get_global_transform().affine_inverse() * global_pointer
		var graph_point: Vector2 = (pointer - position) / zoom_value
		zoom_value = clampf(zoom_value * multiplier, MIN_ZOOM, MAX_ZOOM)
		scale = Vector2.ONE * zoom_value
		position = pointer - graph_point * zoom_value
		view_changed.emit(zoom_value, position)

	func _draw() -> void:
		var area: Vector2 = size
		var x: float = 0.0
		while x < area.x:
			draw_line(Vector2(x, 0), Vector2(x, area.y), GRID_COLOR, 1.0)
			x += GRID_STEP
		var y: float = 0.0
		while y < area.y:
			draw_line(Vector2(0, y), Vector2(area.x, y), GRID_COLOR, 1.0)
			y += GRID_STEP
		for link in links:
			_draw_link(link[0], link[1], int(link[2]) if link.size() > 2 else 0, bool(link[3]) if link.size() > 3 else false)

	func _draw_link(from: Rect2, to: Rect2, state: int, optional: bool = false) -> void:
		var from_center: Vector2 = from.get_center()
		var to_center: Vector2 = to.get_center()
		var start: Vector2
		var end: Vector2
		var points: PackedVector2Array
		if optional and absf(from_center.x - to_center.x) < 1.0:
			# Побочная ветка уходит вниз от отдельной стороны узла,
			# не занимая магистральные линии обязательных заданий.
			start = from.position + Vector2(from.size.x * 0.5, from.size.y)
			end = to.position + Vector2(to.size.x * 0.5, 0.0)
			points = PackedVector2Array([start, end])
		else:
			var forward: bool = to_center.x >= from_center.x
			start = from.position + Vector2(from.size.x if forward else 0.0, from.size.y * 0.5)
			end = to.position + Vector2(0.0 if forward else to.size.x, to.size.y * 0.5)
		if points.is_empty() and is_equal_approx(start.y, end.y):
			points = PackedVector2Array([start, end])
		elif points.is_empty():
			var mid_x: float = (start.x + end.x) * 0.5
			points = PackedVector2Array([start, Vector2(mid_x, start.y), Vector2(mid_x, end.y), end])
		var dark: Color = LINK_LOCKED
		var light: Color = LINK_LOCKED
		if state == 3:
			dark = LINK_DONE_DARK
			light = LINK_DONE
		elif state == 1 or state == 2:
			dark = LINK_ACTIVE_DARK
			light = LINK_ACTIVE
		if optional:
			for index in range(points.size() - 1):
				# Пунктир обозначает необязательную ветку; цвет всё равно отражает
				# состояние узла, как и у обычной связи.
				draw_dashed_line(points[index], points[index + 1], light, 2.0, 7.0, true)
		else:
			draw_polyline(points, dark, 3.0, true)
			draw_polyline(points, light, 1.0, true)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	add_to_group("modal_ui_windows")
	EventBus.map_view_changed.connect(_on_map_view_changed)
	EventBus.quest_ready.connect(_on_quest_state_changed)
	EventBus.quest_completed.connect(_on_quest_state_changed)
	resized.connect(_on_resized)
	visible = false

func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _on_resized() -> void:
	if is_open:
		_map_views.erase(selected_chapter_id)
		_build()

func _on_map_view_changed(is_map: bool) -> void:
	if is_map and is_open:
		close()

func open() -> void:
	is_open = true
	visible = true
	# Панель задания не тащим между открытиями: состояние могло измениться
	selected_quest_id = ""
	if selected_chapter_id == "" or _chapter_state(selected_chapter_id) != "current":
		for chapter in Data.all_chapters():
			if _chapter_state(chapter.Id) == "current":
				selected_chapter_id = chapter.Id
				break
	if selected_chapter_id == "" or Data.find_chapter(selected_chapter_id).is_empty():
		var first: Dictionary = Data.first_chapter()
		selected_chapter_id = String(first.get("Id", ""))
	_build()

func close() -> void:
	is_open = false
	visible = false
	_clear()

func toggle() -> void:
	if is_open:
		close()
	else:
		open()

func select_chapter(chapter_id: String) -> void:
	if Data.find_chapter(chapter_id).is_empty():
		return
	if _chapter_state(chapter_id) == "locked":
		return
	selected_chapter_id = chapter_id
	selected_quest_id = ""
	_map_views.erase(chapter_id)
	_update_chapter_rows()
	_build_content()

# Клик по узлу: открыть панель задания или закрыть её повторным кликом
func select_quest(quest_id: String) -> void:
	selected_quest_id = "" if selected_quest_id == quest_id else quest_id
	_map_views.erase(selected_chapter_id)
	_build_content()

func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_window = null
	_content = null
	_chapter_rows.clear()
	_map = null

func _build() -> void:
	_clear()
	var window_rect: Rect2 = Rect2(MARGIN, MARGIN, size.x - MARGIN * 2.0, size.y - MARGIN * 2.0)
	_window = UiStyle.make_window(self, window_rect)
	_build_header(window_rect)
	_build_sidebar(window_rect)
	_build_content_panel(window_rect)

func _build_header(rect: Rect2) -> void:
	_fill(_window, Rect2(2, 2, rect.size.x - 4, HEADER_HEIGHT), UiStyle.NAVY_2)
	UiStyle.make_window_title(_window, "Задания", Vector2(14, 6))
	var auto_button: Button = _header_button("Авто ✓" if is_instance_valid(GameManager.tutorial) and GameManager.tutorial.auto_claim else "Авто —", Vector2(rect.size.x - 154, 5), 72)
	auto_button.tooltip_text = "Автоматически получать награды по мере открытия заданий"
	auto_button.pressed.connect(_toggle_auto_claim)
	if is_instance_valid(GameManager.tutorial) and GameManager.tutorial.has_rewards_ready():
		var caption := "Забрать доступные"
		var width := UiText.width(&"SmallButton", caption) + 16
		var claim_button := _header_button(caption, Vector2(auto_button.position.x - width - 6, 5), width)
		claim_button.tooltip_text = "Получить награды всех открытых заданий по очереди"
		claim_button.pressed.connect(_claim_all_available)
	_label(_window, "Esc", Vector2(rect.size.x - 42, 15), UiStyle.STEEL, &"Caption")
	UiStyle.make_divider(_window, Rect2(2, HEADER_HEIGHT, rect.size.x - 4, 1))

func _header_button(text: String, at: Vector2, width: float) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = at
	button.size = Vector2(width, 26)
	button.focus_mode = Control.FOCUS_NONE
	UiText.apply(button, &"SmallButton")
	button.add_theme_color_override("font_color", UiStyle.LIGHT)
	button.add_theme_stylebox_override("normal", UiStyle.panel_style(UiStyle.NAVY_3, UiStyle.DIVIDER))
	button.add_theme_stylebox_override("hover", UiStyle.panel_style(UiStyle.NAVY_2, UiStyle.ORANGE))
	_window.add_child(button)
	return button

func _toggle_auto_claim() -> void:
	if not is_instance_valid(GameManager.tutorial):
		return
	GameManager.tutorial.set_auto_claim(not GameManager.tutorial.auto_claim)
	_build()

func _claim_all_available() -> void:
	if not is_instance_valid(GameManager.tutorial):
		return
	GameManager.tutorial.claim_all_available_rewards()
	_build()

func _build_sidebar(rect: Rect2) -> void:
	var sidebar_height: float = rect.size.y - HEADER_HEIGHT - 3.0
	_fill(_window, Rect2(2, HEADER_HEIGHT + 1, SIDEBAR_WIDTH, sidebar_height), UiStyle.NAVY_0)
	UiStyle.make_divider(_window, Rect2(SIDEBAR_WIDTH + 2, HEADER_HEIGHT + 1, 1, sidebar_height))

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(4, HEADER_HEIGHT + 5)
	scroll.size = Vector2(SIDEBAR_WIDTH - 2, sidebar_height - 8)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_window.add_child(scroll)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.custom_minimum_size = Vector2(scroll.size.x - 10, 0)
	scroll.add_child(box)

	_chapter_rows.clear()
	for group in Data.GROUPS:
		_add_group_header(box, String(group.Title))
		for chapter in group.Chapters:
			_add_chapter_row(box, chapter)

func _add_group_header(box: VBoxContainer, title: String) -> void:
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2(box.custom_minimum_size.x, GROUP_HEIGHT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)
	_label(holder, title, Vector2(10, 9), UiStyle.STEEL, &"CompactHeading")

func _add_chapter_row(box: VBoxContainer, chapter: Dictionary) -> void:
	var chapter_id: String = String(chapter.get("Id", ""))
	var chapter_state: String = _chapter_state(chapter_id)
	var chapter_locked: bool = chapter_state == "locked"
	var selected: bool = chapter_id == selected_chapter_id
	var row: Control = Control.new()
	row.custom_minimum_size = Vector2(box.custom_minimum_size.x, CHAPTER_HEIGHT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE if chapter_locked else Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_ARROW if chapter_locked else Control.CURSOR_POINTING_HAND
	box.add_child(row)

	var fill: ColorRect = _fill(row, Rect2(0, 1, row.custom_minimum_size.x, CHAPTER_HEIGHT - 2), UiStyle.NAVY_3 if selected else Color(1, 1, 1, 0))
	var bar: ColorRect = _fill(row, Rect2(0, 1, 3, CHAPTER_HEIGHT - 2), UiStyle.ORANGE if selected else Color(1, 1, 1, 0))
	var icon: TextureRect = UiIcons.make_icon(row, "lock" if chapter_locked else String(chapter.get("Icon", "questbook")), Vector2(12, 6), UiStyle.WHITE if selected else UiStyle.STEEL)
	var visible_title: String = "???" if chapter_locked else QuestbookData.translated(chapter, "Title")
	var label: Label = _label(row, visible_title, Vector2(36, 7), UiStyle.WHITE if selected else UiStyle.LIGHT, &"ListItem")
	var chapter_quests: Array = chapter.get("Quests", [])
	var counter: Label = null
	if chapter_state == "unknown":
		_label(row, "?", Vector2(row.custom_minimum_size.x - 30, 6), UiStyle.ORANGE, &"Heading")
	elif chapter_locked:
		_label(row, "скоро", Vector2(row.custom_minimum_size.x - 52, 9), UiStyle.STEEL, &"Caption")
	elif chapter_quests.is_empty():
		_label(row, "?", Vector2(row.custom_minimum_size.x - 30, 6), UiStyle.ORANGE, &"Heading")
	else:
		var progress: Dictionary = _chapter_progress(chapter)
		var done: int = int(progress.Done)
		var total: int = int(progress.Total)
		counter = _label(row, "%d / %d" % [done, total], Vector2(row.custom_minimum_size.x - 54, 9), UiStyle.GREEN if done >= total else UiStyle.STEEL, &"Caption")
		counter.size = Vector2(44, 16)
		counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_chapter_rows[chapter_id] = {Fill = fill, Bar = bar, Icon = icon, Label = label, Counter = counter, Chapter = chapter}
	row.gui_input.connect(_on_chapter_input.bind(chapter_id))
	row.mouse_entered.connect(_on_chapter_hover.bind(chapter_id, true))
	row.mouse_exited.connect(_on_chapter_hover.bind(chapter_id, false))

func _on_chapter_input(event: InputEvent, chapter_id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _chapter_state(chapter_id) != "locked":
		select_chapter(chapter_id)
		accept_event()

func _on_chapter_hover(chapter_id: String, is_on: bool) -> void:
	if chapter_id == selected_chapter_id or not _chapter_rows.has(chapter_id):
		return
	var row: Dictionary = _chapter_rows[chapter_id]
	var fill: ColorRect = row.Fill
	fill.create_tween().tween_property(fill, "color", Color(1, 1, 1, 0.06) if is_on else Color(1, 1, 1, 0), UiJuice.HOVER_TIME)

func _update_chapter_rows() -> void:
	for chapter_id in _chapter_rows:
		var selected: bool = chapter_id == selected_chapter_id
		var row: Dictionary = _chapter_rows[chapter_id]
		(row.Fill as ColorRect).color = UiStyle.NAVY_3 if selected else Color(1, 1, 1, 0)
		(row.Bar as ColorRect).color = UiStyle.ORANGE if selected else Color(1, 1, 1, 0)
		(row.Icon as TextureRect).modulate = UiStyle.WHITE if selected else UiStyle.STEEL
		(row.Label as Label).add_theme_color_override("font_color", UiStyle.WHITE if selected else UiStyle.LIGHT)
		var counter = row.get("Counter")
		if counter != null and is_instance_valid(counter):
			var progress: Dictionary = _chapter_progress(row.Chapter)
			var done: int = int(progress.Done)
			var total: int = int(progress.Total)
			(counter as Label).text = "%d / %d" % [done, total]
			(counter as Label).add_theme_color_override("font_color", UiStyle.GREEN if done >= total else UiStyle.STEEL)

func _quest_state(quest: Dictionary) -> int:
	if not is_instance_valid(GameManager.tutorial):
		return STATE_AVAILABLE
	match GameManager.tutorial.get_quest_state(quest):
		"completed":
			return STATE_COMPLETED
		"ready":
			return STATE_READY
		"locked":
			return STATE_LOCKED
	return STATE_AVAILABLE

func _chapter_progress(chapter: Dictionary) -> Dictionary:
	if is_instance_valid(GameManager.tutorial):
		return GameManager.tutorial.get_chapter_progress(chapter)
	return {Done = 0, Total = (chapter.get("Quests", []) as Array).size()}

func _chapter_state(chapter_id: String) -> String:
	if is_instance_valid(GameManager.tutorial):
		return GameManager.tutorial.get_chapter_state(chapter_id)
	return "current" if chapter_id == String(Data.first_chapter().get("Id", "")) else "locked"

func _on_quest_state_changed(_quest: Dictionary = {}) -> void:
	if is_open:
		_build()

func _build_content_panel(rect: Rect2) -> void:
	_content = Control.new()
	_content.position = Vector2(SIDEBAR_WIDTH + 3, HEADER_HEIGHT + 1)
	_content.size = Vector2(rect.size.x - SIDEBAR_WIDTH - 5, rect.size.y - HEADER_HEIGHT - 3)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_content)
	_build_content()

func _build_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_map = null
	_detail = null

	var chapter: Dictionary = Data.find_chapter(selected_chapter_id)
	if chapter.is_empty():
		return
	var chapter_state: String = _chapter_state(selected_chapter_id)

	UiIcons.make_icon(_content, "lock" if chapter_state == "locked" else String(chapter.get("Icon", "questbook")), Vector2(CONTENT_PAD, 12), UiStyle.WHITE)
	_label(_content, QuestbookData.translated(chapter, "Title"), Vector2(CONTENT_PAD + 26, 8), UiStyle.WHITE, &"Heading")
	var map_top: float = 46.0
	if chapter_state == "current" and String(chapter.get("Summary", "")) != "":
		var summary: Label = _label(_content, QuestbookData.translated(chapter, "Summary"), Vector2(CONTENT_PAD + 26, 32), UiStyle.LIGHT, &"Caption")
		summary.size = Vector2(_content.size.x - CONTENT_PAD * 3.0, 18)
		map_top = 62.0
	UiStyle.make_divider(_content, Rect2(CONTENT_PAD, map_top, _content.size.x - CONTENT_PAD * 2.0, 1))
	DETAIL_TOP = map_top + 12.0

	var quests: Array = chapter.get("Quests", [])
	if chapter_state == "unknown":
		var mystery_quests: Array = quests.duplicate()
		if mystery_quests.is_empty():
			mystery_quests.append({Id = "unknown_stage", Column = 0, Row = 0})
		_build_map(mystery_quests, _content.size.x - CONTENT_PAD * 2.0, true)
		return
	if quests.is_empty():
		var empty: Label = _label(_content, "Задания этой эпохи появятся позже.", Vector2(0, _content.size.y * 0.5 - 12), UiStyle.STEEL, &"Label")
		empty.size = Vector2(_content.size.x, 24)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	# Выбранное задание могло остаться от другой главы или от прошлого открытия книги
	var selected: Dictionary = _find_quest(quests, selected_quest_id)
	if selected.is_empty():
		selected_quest_id = ""
	var map_width: float = _content.size.x - CONTENT_PAD * 2.0
	if not selected.is_empty():
		map_width -= _detail_width() + DETAIL_GAP
	_build_map(quests, map_width)
	if not selected.is_empty():
		_build_detail(selected)

func _find_quest(quests: Array, quest_id: String) -> Dictionary:
	if quest_id == "":
		return {}
	for quest in quests:
		if String(quest.get("Id", "")) == quest_id:
			return quest
	return {}

func _build_map(quests: Array, map_width: float, unknown: bool = false) -> void:
	_map_viewport = Control.new()
	_map_viewport.position = Vector2(CONTENT_PAD, DETAIL_TOP)
	_map_viewport.size = Vector2(map_width, _content.size.y - DETAIL_TOP - CONTENT_PAD)
	_map_viewport.clip_contents = true
	_map_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_content.add_child(_map_viewport)

	_map = QuestMap.new()
	_map.size = _map_viewport.size
	_map_viewport.add_child(_map)
	_map.view_changed.connect(_store_map_view)

	# Размер холста: не меньше видимой области, но с запасом под узлы
	var max_column: int = 0
	var max_row: int = 0
	for quest in quests:
		max_column = maxi(max_column, int(quest.get("Column", 0)))
		max_row = maxi(max_row, int(quest.get("Row", 0)))
	var chain_width: float = float(max_column) * NODE_GAP_X + NODE_WIDTH
	var chain_height: float = float(max_row) * NODE_GAP_Y + NODE_HEIGHT
	var origin: Vector2 = Vector2(40.0, 40.0)

	var rects: Dictionary = {}
	for quest in quests:
		var cell: Vector2 = origin + Vector2(int(quest.get("Column", 0)) * NODE_GAP_X, int(quest.get("Row", 0)) * NODE_GAP_Y)
		rects[String(quest.get("Id", ""))] = _add_unknown_node(cell) if unknown else _add_quest_node(cell, quest)
	for quest in quests:
		if unknown:
			continue
		var to_id: String = String(quest.get("Id", ""))
		for required in quest.get("Requires", []):
			var from_id: String = String(required)
			if rects.has(from_id) and rects.has(to_id):
				# Цвет линии — по состоянию задания, к которому она ведёт
				_map.links.append([rects[from_id], rects[to_id], _quest_state(quest), bool(quest.get("Optional", false))])
	_map.queue_redraw()
	if _map_views.has(selected_chapter_id):
		var saved: Dictionary = _map_views[selected_chapter_id]
		_map.set_view(float(saved.Zoom), saved.Pan)
	else:
		_map.fit_graph(origin, Vector2(chain_width, chain_height))

func _store_map_view(zoom_value: float, pan_value: Vector2) -> void:
	_map_views[selected_chapter_id] = {Zoom = zoom_value, Pan = pan_value}

func _detail_width() -> float:
	return minf(DETAIL_WIDTH, _content.size.x * 0.42)

func _add_unknown_node(at: Vector2) -> Rect2:
	var node: Control = Control.new()
	node.position = at
	node.size = Vector2(NODE_WIDTH, NODE_HEIGHT)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(node)
	var tile: Panel = UiStyle.make_panel(node, Rect2((NODE_WIDTH - TILE_SIZE) * 0.5, 0, TILE_SIZE, TILE_SIZE), UiStyle.NAVY_1, UiStyle.NAVY_2)
	UiStyle.make_frame(tile, Rect2(Vector2.ZERO, Vector2.ONE * TILE_SIZE), UiStyle.DIVIDER, 1)
	var question: Label = _label(tile, "?", Vector2.ZERO, UiStyle.STEEL, &"QuestMark")
	question.size = Vector2(TILE_SIZE, TILE_SIZE)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return Rect2(node.position + Vector2((NODE_WIDTH - TILE_SIZE) * 0.5, 0), Vector2(TILE_SIZE, TILE_SIZE))

func _add_quest_node(at: Vector2, quest: Dictionary) -> Rect2:
	var state: int = _quest_state(quest)
	var quest_id: String = String(quest.get("Id", ""))
	var locked: bool = state == STATE_LOCKED
	var is_ready: bool = state == STATE_READY
	var done: bool = state == STATE_COMPLETED

	var node: Control = Control.new()
	node.position = at
	node.size = Vector2(NODE_WIDTH, NODE_HEIGHT)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_PASS
	if not locked:
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		node.mouse_entered.connect(_on_quest_hover.bind(node, true))
		node.mouse_exited.connect(_on_quest_hover.bind(node, false))
		node.gui_input.connect(_on_quest_input.bind(quest_id))
	_map.add_child(node)

	var tile_bg: Color = UiStyle.NAVY_1 if locked else UiStyle.NAVY_2
	var bevel: Color = UiStyle.NAVY_2 if locked else UiStyle.NAVY_3
	var tile: Panel = UiStyle.make_panel(node, Rect2((NODE_WIDTH - TILE_SIZE) * 0.5, 0, TILE_SIZE, TILE_SIZE), tile_bg, bevel)
	# Клик должен доходить до узла, а не съедаться плиткой
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Рамка: зелёная — завершено, жёлтая — доступно или ждёт награду, у закрытого рамки нет
	if done:
		UiStyle.make_frame(tile, Rect2(Vector2.ZERO, Vector2.ONE * TILE_SIZE), UiStyle.GREEN, 2)
	elif is_ready or state == STATE_AVAILABLE:
		UiStyle.make_frame(tile, Rect2(Vector2.ZERO, Vector2.ONE * TILE_SIZE), UiStyle.ORANGE, 2)
	if quest_id == selected_quest_id:
		UiStyle.make_frame(tile, Rect2(-3, -3, TILE_SIZE + 6, TILE_SIZE + 6), UiStyle.WHITE, 1)

	var icon_alpha: float = 0.35 if locked else (0.7 if done else 1.0)
	var item: String = "" if locked else _quest_item(quest)
	if locked:
		var question: Label = _label(tile, "?", Vector2.ZERO, UiStyle.STEEL, &"QuestMark")
		question.size = Vector2(TILE_SIZE, TILE_SIZE)
		question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	elif item == "":
		var glyph: TextureRect = UiIcons.make_icon(tile, "questbook", Vector2((TILE_SIZE - UiIcons.SIZE) * 0.5, (TILE_SIZE - UiIcons.SIZE) * 0.5))
		glyph.modulate.a = icon_alpha
	else:
		var icon: TextureRect = TextureRect.new()
		icon.texture = Database.get_item_icon(item)
		icon.position = Vector2((TILE_SIZE - TILE_ICON) * 0.5, (TILE_SIZE - TILE_ICON) * 0.5)
		icon.size = Vector2.ONE * TILE_ICON
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.modulate = Color(1, 1, 1, icon_alpha)
		tile.add_child(icon)

	# Значок состояния в углу плитки: замок, «!» или галочка
	if locked:
		UiIcons.make_icon(tile, "lock", Vector2(TILE_SIZE - 18, TILE_SIZE - 18), UiStyle.STEEL)
	elif is_ready:
		var badge_bg: Panel = Panel.new()
		badge_bg.position = Vector2(3, 3)
		badge_bg.size = Vector2(15, 15)
		badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.add_theme_stylebox_override("panel", UiStyle.panel_style(UiStyle.ORANGE))
		tile.add_child(badge_bg)
		var badge: Label = _label(badge_bg, "!", Vector2.ZERO, UiStyle.NAVY_0, &"Label")
		badge.size = Vector2(15, 15)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	elif done:
		var done_bg: Panel = Panel.new()
		done_bg.position = Vector2(TILE_SIZE - 18, 3)
		done_bg.size = Vector2(15, 15)
		done_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		done_bg.add_theme_stylebox_override("panel", UiStyle.panel_style(UiStyle.GREEN))
		tile.add_child(done_bg)
		var check: Label = _label(done_bg, "✓", Vector2.ZERO, UiStyle.NAVY_0, &"Label")
		check.size = Vector2(15, 15)
		check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		check.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# На карте остаются только значки и состояние; названия и условия — в выбранном задании.
	return Rect2(node.position + Vector2((NODE_WIDTH - TILE_SIZE) * 0.5, 0), Vector2(TILE_SIZE, TILE_SIZE))

func _on_quest_input(event: InputEvent, quest_id: String) -> void:
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _map != null and _map.was_dragged:
			return
		select_quest(quest_id)
		accept_event()

func _on_quest_hover(node: Control, is_on: bool) -> void:
	UiJuice.hover(node, is_on)

# Правая панель: описание, условия с прогрессом, награда и кнопка получения
func _build_detail(quest: Dictionary) -> void:
	var state: int = _quest_state(quest)
	var detail_width: float = _detail_width()
	var map_width: float = _content.size.x - CONTENT_PAD * 2.0 - detail_width - DETAIL_GAP
	var rect: Rect2 = Rect2(CONTENT_PAD + map_width + DETAIL_GAP, DETAIL_TOP, detail_width, _content.size.y - DETAIL_TOP - CONTENT_PAD)
	_detail = UiStyle.make_panel(_content, rect, UiStyle.NAVY_1, UiStyle.NAVY_3)
	_detail.clip_contents = true

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	_detail.add_child(margin)

	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	var header: HBoxContainer = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 4)
	box.add_child(header)
	var title: Label = _vbox_label(header, QuestbookData.translated(quest, "Title"), UiStyle.WHITE, &"Heading")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = 0.0
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_button := UiIcons.make_icon(header, "close", Vector2.ZERO, UiStyle.STEEL)
	close_button.custom_minimum_size = Vector2(20, 19)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_button.gui_input.connect(_on_detail_close_input)

	var state_text: String = "Доступно"
	var state_color: Color = UiStyle.LIGHT
	match state:
		STATE_READY:
			state_text = "Награда ждёт"
			state_color = UiStyle.ORANGE
		STATE_COMPLETED:
			state_text = "Завершено"
			state_color = UiStyle.GREEN
		STATE_LOCKED:
			state_text = "Закрыто"
			state_color = UiStyle.STEEL
	var state_label: Label = _vbox_label(box, state_text, state_color, &"Caption")
	state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if bool(quest.get("Optional", false)):
		var optional_label: Label = _vbox_label(box, "Побочное задание · не требуется для завершения главы", UiStyle.STEEL, &"Caption")
		optional_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if bool(quest.get("Key", false)):
		_vbox_label(box, "Ключевая цель", UiStyle.ORANGE, &"CompactHeading")
	box.add_child(_box_divider())

	var description: String = QuestbookData.translated(quest, "Description")
	if description != "":
		var description_label: Label = _vbox_label(box, description, UiStyle.LIGHT, &"Label")
		description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_vbox_label(box, "Условия", UiStyle.STEEL, &"CompactHeading")
	var requirements: Array[Dictionary] = _quest_requirements(quest)
	if requirements.is_empty():
		_vbox_label(box, "Особых условий нет", UiStyle.STEEL, &"Label")
	for requirement in requirements:
		_add_requirement_row(box, requirement)

	var rewards: Array = quest.get("Rewards", [])
	if not rewards.is_empty():
		_vbox_label(box, "Награда", UiStyle.STEEL, &"CompactHeading")
	for reward in rewards:
		_add_reward_row(box, reward)

	var spacer: Control = Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	if not rewards.is_empty():
		_add_claim_button(box, state)

func _quest_requirements(quest: Dictionary) -> Array[Dictionary]:
	if is_instance_valid(GameManager.tutorial):
		return GameManager.tutorial.get_quest_requirements(quest)
	# Без Tutorial (например, отдельная сцена книги) показываем хотя бы состав условий
	var result: Array[Dictionary] = []
	for requirement in quest.get("Requirements", []):
		var kind: String = String(requirement.get("Kind", ""))
		var amount: int = int(requirement.get("Amount", 1))
		var items: Array = requirement.get("Items", [])
		var item: String = String(requirement.get("Item", ""))
		var label: String = String(requirement.get("Label", "Any ingot")) if kind == "AnyInventory" else item
		if item == "" and not items.is_empty():
			item = String(items[0])
		result.append({Label = label, Item = item, Current = 0, Amount = amount, Met = false})
	return result

func _add_requirement_row(box: VBoxContainer, requirement: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var item: String = String(requirement.get("Item", ""))
	if item != "":
		var icon: TextureRect = UiStyle.make_icon(row, item, Rect2(Vector2.ZERO, Vector2(20, 20)))
		icon.custom_minimum_size = Vector2(20, 20)
	var met: bool = bool(requirement.get("Met", false))
	var label: Label = _label(row, String(requirement.get("Label", "")), Vector2.ZERO, UiStyle.WHITE if met else UiStyle.LIGHT, &"Label")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 0.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var progress: Label = _label(row, "%d / %d" % [int(requirement.get("Current", 0)), int(requirement.get("Amount", 1))], Vector2.ZERO, UiStyle.GREEN if met else UiStyle.STEEL, &"Label")
	progress.custom_minimum_size.x = 48.0
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _add_reward_row(box: VBoxContainer, reward: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var item: String = String(reward.get("Item", ""))
	if item != "":
		var icon: TextureRect = UiStyle.make_icon(row, item, Rect2(Vector2.ZERO, Vector2(20, 20)))
		icon.custom_minimum_size = Vector2(20, 20)
	var amount: int = int(reward.get("Amount", 1))
	var label: Label = _label(row, item if item != "" else "Награда", Vector2.ZERO, UiStyle.WHITE, &"Label")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(row, "x%d" % amount, Vector2.ZERO, UiStyle.ORANGE, &"Label")

func _add_claim_button(box: VBoxContainer, state: int) -> void:
	var button: Button = Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 32)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiText.apply(button, &"Button")
	if state == STATE_READY:
		button.text = "Получить награду"
		button.add_theme_color_override("font_color", UiStyle.NAVY_0)
		button.add_theme_color_override("font_hover_color", UiStyle.NAVY_0)
		button.add_theme_color_override("font_pressed_color", UiStyle.NAVY_0)
		button.add_theme_stylebox_override("normal", UiStyle.panel_style(UiStyle.ORANGE))
		button.add_theme_stylebox_override("hover", UiStyle.panel_style(UiStyle.ORANGE.lightened(0.12)))
		button.add_theme_stylebox_override("pressed", UiStyle.panel_style(UiStyle.ORANGE.darkened(0.12)))
		button.pressed.connect(_claim_selected_quest)
	else:
		button.disabled = true
		button.text = "Завершено" if state == STATE_COMPLETED else "Сначала выполните условия"
		button.add_theme_color_override("font_disabled_color", UiStyle.STEEL)
		button.add_theme_stylebox_override("disabled", UiStyle.panel_style(UiStyle.NAVY_2, UiStyle.DIVIDER))
	box.add_child(button)

func _claim_selected_quest() -> void:
	if selected_quest_id == "" or not is_instance_valid(GameManager.tutorial):
		return
	if not GameManager.tutorial.claim_reward(selected_quest_id):
		return
	# После награды задание зелёное, следующее открылось — обновляем карту и оглавление
	_update_chapter_rows()
	_build_content()

func _on_detail_close_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		selected_quest_id = ""
		_map_views.erase(selected_chapter_id)
		_build_content()
		accept_event()

func _box_divider() -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.color = UiStyle.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line

func _vbox_label(parent: Control, text: String, color: Color, role: StringName) -> Label:
	var label: Label = _label(parent, text, Vector2.ZERO, color, role)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 0.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

# Подпись требования: у открытых и выполненных заданий виден прогресс,
# у закрытых — только сколько нужно, чтобы не раскрывать лишнего
func _requirement_text(quest: Dictionary, state: int) -> String:
	var parts: PackedStringArray = []
	if state != STATE_LOCKED and is_instance_valid(GameManager.tutorial):
		for requirement in GameManager.tutorial.get_goal_requirements(quest):
			parts.append("%s %d / %d" % [String(requirement.Label), int(requirement.Current), int(requirement.Amount)])
		return " · ".join(parts)
	for requirement in quest.get("Requirements", []):
		var kind: String = String(requirement.get("Kind", ""))
		var amount: int = int(requirement.get("Amount", 1))
		if kind == "AnyInventory":
			parts.append("Any ingot %d" % amount)
		else:
			parts.append("%s %d" % [String(requirement.get("Item", "")), amount])
	return " · ".join(parts)

func _quest_item(quest: Dictionary) -> String:
	var requirements: Array = quest.get("Requirements", [])
	if requirements.is_empty():
		return ""
	var first: Dictionary = requirements[0]
	if first.has("Item"):
		return String(first.get("Item", ""))
	var items: Array = first.get("Items", [])
	return String(items[0]) if not items.is_empty() else ""

func _fill(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var fill: ColorRect = ColorRect.new()
	fill.position = rect.position
	fill.size = rect.size
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fill)
	return fill

func _label(parent: Control, text: String, at: Vector2, color: Color, role: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiText.apply(label, role)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
