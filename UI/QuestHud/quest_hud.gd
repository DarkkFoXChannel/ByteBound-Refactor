extends Control

# Панель сверху слева: кнопка заданий открывает квестбук. При наведении под
# кнопкой раскрывается быстрый список активных заданий с требованиями и прогрессом.
# Выполненное задание на несколько секунд показывается плашкой рядом с кнопкой.

signal questbook_requested

const BUTTON_POSITION: Vector2 = UiStyle.HUD_CORNER
const BUTTON_SIZE: float = UiStyle.HUD_BUTTON_SIZE
const PANEL_WIDTH: float = 320.0
const PANEL_GAP: float = 4.0
const HIDE_DELAY: float = 0.2
const REFRESH_TIME: float = 0.25
const TOAST_GAP: float = 8.0
const TOAST_TIME: float = 3.2
const TOAST_FADE: float = 0.22

var _button: Panel
var _button_icon: TextureRect
var _button_hover: ColorRect
var _panel: PanelContainer
var _rows: VBoxContainer
var _toast: PanelContainer
var _toast_mark: Label
var _toast_title: Label
var _toast_tween: Tween = null

var _is_button_hovered: bool = false
var _is_panel_hovered: bool = false
var _is_open: bool = false
var _is_map_view: bool = false
var _hide_timer: float = 0.0
var _refresh_timer: float = 0.0
var _signature: String = ""
var _rewards_available: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_button()
	_build_panel()
	_build_toast()
	EventBus.map_view_changed.connect(_on_map_view_changed)
	EventBus.quest_ready.connect(_on_quest_ready)
	EventBus.quest_completed.connect(_on_quest_completed)
	visible = false

func _process(delta: float) -> void:
	var running: bool = is_instance_valid(GameManager.world) and GameManager.world.is_started
	visible = running and not _is_map_view
	if not visible:
		_close_panel()
		return

	_refresh_timer += delta
	if _refresh_timer >= REFRESH_TIME:
		_refresh_timer = 0.0
		_refresh()
	if not _is_open or _is_button_hovered or _is_panel_hovered:
		return
	_hide_timer -= delta
	if _hide_timer <= 0.0:
		_close_panel()

# Кнопка: значок книги в такой же парящей плашке, как верхняя панель
func _build_button() -> void:
	_button = Panel.new()
	_button.position = BUTTON_POSITION
	_button.size = Vector2.ONE * BUTTON_SIZE
	_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.add_theme_stylebox_override("panel", UiStyle.floating_style())
	add_child(_button)

	_button_hover = ColorRect.new()
	_button_hover.color = Color(1, 1, 1, 0)
	_button_hover.position = Vector2.ONE
	_button_hover.size = Vector2.ONE * (BUTTON_SIZE - 2.0)
	_button_hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button.add_child(_button_hover)

	_button_icon = UiIcons.make_icon(_button, "questbook", Vector2((BUTTON_SIZE - UiIcons.SIZE) / 2.0, (BUTTON_SIZE - UiIcons.SIZE) / 2.0))
	_button.mouse_entered.connect(_on_button_entered)
	_button.mouse_exited.connect(_on_button_exited)
	_button.gui_input.connect(_on_button_input)

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(BUTTON_POSITION.x, BUTTON_POSITION.y + BUTTON_SIZE + PANEL_GAP)
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", UiStyle.floating_style())
	_panel.mouse_entered.connect(_on_panel_entered)
	_panel.mouse_exited.connect(_on_panel_exited)
	_panel.gui_input.connect(_on_panel_input)
	_panel.visible = false
	add_child(_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)

	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 4)
	margin.add_child(_rows)

func _build_toast() -> void:
	# Уведомление о выполненном задании — рядом с кнопкой, поверх мира,
	# само уходит через несколько секунд
	_toast = PanelContainer.new()
	_toast.position = Vector2(BUTTON_POSITION.x + 2 * UiStyle.HUD_BUTTON_STEP + BUTTON_SIZE + TOAST_GAP, BUTTON_POSITION.y)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_stylebox_override("panel", UiStyle.floating_style())
	_toast.visible = false
	add_child(_toast)

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_toast.add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	_toast_mark = _label("", 12, UiStyle.GREEN)
	row.add_child(_toast_mark)
	_toast_title = _label("", 12, UiStyle.WHITE)
	row.add_child(_toast_title)

func _on_quest_ready(quest: Dictionary) -> void:
	_show_toast("!", UiStyle.ORANGE, "Условия выполнены: %s" % QuestbookData.translated(quest, "Title"))

func _on_quest_completed(quest: Dictionary) -> void:
	_show_toast("✓", UiStyle.GREEN, "Задание завершено: %s" % QuestbookData.translated(quest, "Title"))

func _show_toast(mark: String, color: Color, text: String) -> void:
	if not visible or not is_instance_valid(_toast):
		return
	_toast_mark.text = mark
	_toast_mark.add_theme_color_override("font_color", color)
	_toast_title.text = text
	_toast.modulate.a = 0.0
	_toast.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, TOAST_FADE)
	_toast_tween.tween_interval(TOAST_TIME)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, TOAST_FADE)
	_toast_tween.tween_callback(_hide_toast)

func _hide_toast() -> void:
	if is_instance_valid(_toast):
		_toast.visible = false

func _on_button_entered() -> void:
	_is_button_hovered = true
	_hide_timer = 0.0
	_tween_hover(Color(1, 1, 1, 0.08))
	_open_panel()

func _on_button_exited() -> void:
	_is_button_hovered = false
	_tween_hover(Color(1, 1, 1, 0))
	_hide_timer = HIDE_DELAY

func _on_panel_entered() -> void:
	_is_panel_hovered = true
	_hide_timer = 0.0

func _on_panel_exited() -> void:
	_is_panel_hovered = false
	_hide_timer = HIDE_DELAY

func _on_button_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		UiJuice.press(_button_icon)
		_close_panel()
		questbook_requested.emit()
		# Щелчок по интерфейсу не должен ставить постройку в мире за кнопкой
		accept_event()

# Панель сейчас только показывает задания: щелчки по ней тоже не пропускаем в мир
func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()

func _tween_hover(color: Color) -> void:
	_button_hover.create_tween().tween_property(_button_hover, "color", color, UiJuice.HOVER_TIME)

func _on_map_view_changed(is_map: bool) -> void:
	_is_map_view = is_map
	if is_map:
		_close_panel()

func _open_panel() -> void:
	if not visible:
		return
	_is_open = true
	_panel.visible = true
	_signature = ""
	_refresh()

func _close_panel() -> void:
	_is_open = false
	_panel.visible = false

func is_panel_open() -> bool:
	return _is_open

func _refresh() -> void:
	# Оранжевая книга — есть задание с неполученной наградой
	if is_instance_valid(GameManager.tutorial):
		_rewards_available = GameManager.tutorial.has_rewards_ready()
	_button_icon.modulate = UiStyle.ORANGE if _rewards_available else UiStyle.WHITE
	if not _is_open:
		return
	var signature: String = _make_signature()
	if signature != _signature:
		_signature = signature
		_rebuild()

func _make_signature() -> String:
	if not is_instance_valid(GameManager.tutorial):
		return "none"
	var parts: PackedStringArray = []
	for goal in GameManager.tutorial.get_active_goals():
		var quest_id: String = String(goal.get("Id", ""))
		parts.append("%s:%s" % [quest_id, "ready" if GameManager.tutorial.is_quest_ready(quest_id) else "active"])
		for requirement in GameManager.tutorial.get_goal_requirements(goal):
			parts.append("%s:%d/%d" % [requirement.Label, requirement.Current, requirement.Amount])
	parts.append("rewards:%s" % str(_rewards_available))
	return "|".join(parts)

func _rebuild() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()

	_rows.add_child(_label("Задания", 13, UiStyle.WHITE))
	_rows.add_child(_divider())

	var goals: Array[Dictionary] = []
	if is_instance_valid(GameManager.tutorial):
		goals = GameManager.tutorial.get_active_goals()
	for goal in goals:
		_add_goal(goal)
	if goals.is_empty() and not _rewards_available:
		_rows.add_child(_label("Все задания завершены", 12, UiStyle.STEEL))
	if _rewards_available:
		_rows.add_child(_divider())
		_add_rewards()

func _add_goal(goal: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	var quest_id: String = String(goal.get("Id", ""))
	var is_ready: bool = is_instance_valid(GameManager.tutorial) and GameManager.tutorial.is_quest_ready(quest_id)
	var dot: ColorRect = ColorRect.new()
	dot.color = UiStyle.ORANGE
	dot.custom_minimum_size = Vector2(4, 4)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var title: Label = _label(QuestbookData.translated(goal, "Title"), 13, UiStyle.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	if is_ready:
		row.add_child(_label("награда", 11, UiStyle.ORANGE))
	_rows.add_child(row)
	for requirement in GameManager.tutorial.get_goal_requirements(goal):
		_add_requirement(requirement)

func _add_requirement(requirement: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)

	var indent: Control = Control.new()
	indent.custom_minimum_size = Vector2(12, 0)
	indent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(indent)

	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var item: String = String(requirement.get("Item", ""))
	if item != "":
		icon.texture = Database.get_item_icon(item)
	row.add_child(icon)

	var met: bool = bool(requirement.get("Met", false))
	var name_label: Label = _label(String(requirement.get("Label", "")), 12, Color(UiStyle.GREEN, 0.8) if met else UiStyle.LIGHT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	var check: Label = _label("✓" if met else "", 12, UiStyle.GREEN)
	check.custom_minimum_size = Vector2(10, 0)
	check.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(check)

	var progress: Label = _label("%d / %d" % [int(requirement.get("Current", 0)), int(requirement.get("Amount", 0))], 12, UiStyle.GREEN if met else UiStyle.WHITE)
	progress.custom_minimum_size = Vector2(66, 0)
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(progress)
	_rows.add_child(row)

func _add_rewards() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	var dot: ColorRect = ColorRect.new()
	dot.color = UiStyle.ORANGE
	dot.custom_minimum_size = Vector2(6, 6)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var label: Label = _label("Есть неполученные награды", 11, UiStyle.ORANGE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	_rows.add_child(row)

func _label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _divider() -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.color = UiStyle.DIVIDER
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line
