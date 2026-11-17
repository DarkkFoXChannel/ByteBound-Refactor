extends Control

# Экран управления из меню паузы (Esc -> Controls): список действий по разделам, как в Minecraft.
# Щелчок по клавише — «Press a key...», следующее нажатие назначает её действию; Esc отменяет.
# Reset возвращает клавишу по умолчанию, Reset All — всю раскладку. Клавиши хранит SettingsManager
# в user://settings.cfg, поэтому они переживают перезапуск и не зависят от сохранения мира

signal closed

const WIDTH: float = 520.0
const HEIGHT: float = 540.0
const ROW_HEIGHT: float = 30.0
const KEY_WIDTH: float = 132.0
const RESET_WIDTH: float = 74.0

var _window: Panel
var _rows: VBoxContainer
var _key_buttons: Dictionary[String, Button] = {}
# Действие, для которого ждём нажатие; "" — ничего не слушаем
var _listening: String = ""

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_center)

func open() -> void:
	visible = true
	_listening = ""
	_center()
	_refresh()

func close() -> void:
	visible = false
	_listening = ""
	closed.emit()

func _center() -> void:
	if _window:
		_window.position = ((size - _window.size) / 2.0).round()

# Пока слушаем клавишу, перехватываем первое нажатие: Esc отменяет выбор
func _input(event: InputEvent) -> void:
	if not visible or _listening == "":
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		_listening = ""
	else:
		GameManager.settings.set_binding(_listening, event.physical_keycode)
		_listening = ""
	_refresh()
	get_viewport().set_input_as_handled()

func _build() -> void:
	_window = UiStyle.make_window(self, Rect2(Vector2.ZERO, Vector2(WIDTH, HEIGHT)))
	var column: VBoxContainer = VBoxContainer.new()
	column.position = Vector2(18, 12)
	column.size = Vector2(WIDTH - 36, HEIGHT - 24)
	column.add_theme_constant_override("separation", 8)
	_window.add_child(column)
	var title: Label = UiStyle.make_label(column, "Controls", Vector2.ZERO, UiStyle.WHITE)
	title.label_settings = load("res://UI/Theme/window_title.tres").duplicate()
	var divider: ColorRect = UiStyle.make_divider(column, Rect2(0, 0, column.size.x, 2))
	divider.custom_minimum_size = Vector2(0, 2)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(_rows)

	_build_rows()

	var footer: HBoxContainer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)
	footer.add_child(_make_button("Reset All", 120, _on_reset_all))
	footer.add_child(_make_button("Done", 110, close))

func _build_rows() -> void:
	var section: String = ""
	for binding in GameManager.settings.BINDINGS:
		if not _is_visible(binding.Id):
			continue
		if binding.Section != section:
			section = binding.Section
			_add_section(section)
		_add_row(binding)

# Вкладки построек показываем только те, что сейчас есть в Database
func _is_visible(action: String) -> bool:
	if not action.begins_with("build_tab_"):
		return true
	var index: int = int(action.trim_prefix("build_tab_")) - 1
	return index >= 0 and index < Database.build_categories.size()

func _add_section(title: String) -> void:
	if _rows.get_child_count() > 0:
		var spacer: Control = Control.new()
		spacer.custom_minimum_size = Vector2(0, 8)
		_rows.add_child(spacer)
	var label: Label = UiStyle.make_label(_rows, title, Vector2.ZERO, UiStyle.STEEL)
	label.custom_minimum_size = Vector2(0, 22)
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

func _add_row(binding: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)
	var name_label: Label = UiStyle.make_label(row, _row_label(binding), Vector2.ZERO, UiStyle.WHITE)
	name_label.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var key_button: Button = _make_button("", KEY_WIDTH, _on_key_pressed.bind(binding.Id))
	key_button.custom_minimum_size.y = ROW_HEIGHT
	_key_buttons[binding.Id] = key_button
	row.add_child(key_button)
	var reset_button: Button = _make_button("Reset", RESET_WIDTH, _on_reset.bind(binding.Id))
	reset_button.custom_minimum_size.y = ROW_HEIGHT
	row.add_child(reset_button)

# Название вкладки построек — по её категории, а не «Build Tab 3»
func _row_label(binding: Dictionary) -> String:
	if not binding.Id.begins_with("build_tab_"):
		return binding.Label
	var index: int = int(binding.Id.trim_prefix("build_tab_")) - 1
	if index < 0 or index >= Database.build_categories.size():
		return binding.Label
	return "Build: " + String(Database.build_categories[index][0])

func _make_button(text: String, width: float, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", load("res://Core/Fonts/Monocraft.ttf"))
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", UiStyle.WHITE)
	button.add_theme_color_override("font_hover_color", UiStyle.WHITE)
	button.add_theme_stylebox_override("normal", _button_style(UiStyle.NAVY_2))
	button.add_theme_stylebox_override("hover", _button_style(UiStyle.NAVY_3))
	button.add_theme_stylebox_override("pressed", _button_style(UiStyle.NAVY_0))
	button.pressed.connect(action)
	return button

func _button_style(bg: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = Color.BLACK
	style.set_border_width_all(1)
	style.set_corner_radius_all(UiStyle.RADIUS)
	style.anti_aliasing = false
	style.content_margin_left = 6
	style.content_margin_right = 6
	return style

func _refresh() -> void:
	for action in _key_buttons:
		var button: Button = _key_buttons[action]
		button.text = "Press a key..." if action == _listening else GameManager.settings.get_binding_text(action)

func _on_key_pressed(action: String) -> void:
	_listening = action
	_refresh()

func _on_reset(action: String) -> void:
	GameManager.settings.reset_binding(action)
	_refresh()

func _on_reset_all() -> void:
	GameManager.settings.reset_all_bindings()
	_refresh()
