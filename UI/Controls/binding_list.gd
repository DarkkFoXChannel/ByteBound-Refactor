extends ScrollContainer

# Один список для вкладки настроек на стартовом экране и окна управления в паузе.
const UI = preload("res://UI/MainMenu/menu_ui.gd")
const SECTIONS := {"Movement": "Движение", "Actions": "Действия", "Interface": "Интерфейс", "Build Tabs": "Строительство"}
const ACTIONS := {
	"move_up": "Вверх", "move_down": "Вниз", "move_left": "Влево", "move_right": "Вправо",
	"interact": "Взаимодействие", "dismantle": "Разобрать", "drop_item": "Выбросить",
	"rotate": "Повернуть / отразить", "crafting_menu": "Книга рецептов",
	"open_network": "Сетевое хранилище", "map_view": "Карта",
}

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

const ROW_HEIGHT: float = 30.0
const KEY_WIDTH: float = 132.0
const RESET_WIDTH: float = 74.0

var _rows: VBoxContainer
var _key_buttons: Dictionary[String, Button] = {}
# Действие, для которого ждём нажатие; "" — ничего не слушаем
var _listening: String = ""


func _ready() -> void:
	name = "BindingList"
	size_flags_vertical = SIZE_EXPAND_FILL
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	follow_focus = true
	_rows = UI.column(self, 3)
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_build_rows()
	refresh()

func focus_first() -> void:
	if not _key_buttons.is_empty():
		_key_buttons.values().front().grab_focus()

func refresh() -> void:
	_listening = ""
	_refresh()

func _input(event: InputEvent) -> void:
	if _listening.is_empty() or not is_visible_in_tree():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if code != KEY_ESCAPE and code != KEY_NONE:
		GameManager.settings.set_binding(_listening, code)
	refresh()
	get_viewport().set_input_as_handled()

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
	var label: Label = UI.label(_rows, _t(SECTIONS.get(title, title), title), 15, UI.MINT)
	label.custom_minimum_size = Vector2(0, 22)
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

func _add_row(binding: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)
	var name_label: Label = UI.label(row, _row_label(binding), 14)
	name_label.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var key_button: Button = _make_button("", KEY_WIDTH, _on_key_pressed.bind(binding.Id))
	key_button.name = "Key_" + binding.Id
	_key_buttons[binding.Id] = key_button
	row.add_child(key_button)
	var reset_button: Button = _make_button(_t("Сброс", "Reset"), RESET_WIDTH, _on_reset.bind(binding.Id))
	reset_button.name = "Reset_" + binding.Id
	row.add_child(reset_button)

# Название вкладки построек — по её категории, а не «Build Tab 3»
func _row_label(binding: Dictionary) -> String:
	if not binding.Id.begins_with("build_tab_"):
		return _t(ACTIONS.get(binding.Id, binding.Label), binding.Label)
	var index: int = int(binding.Id.trim_prefix("build_tab_")) - 1
	if index < 0 or index >= Database.build_categories.size():
		return binding.Label
	return _t("Вкладка ", "Build: ") + String(Database.build_categories[index][0])

func _make_button(text: String, width: float, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, UI.MINT))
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
		button.text = _t("Нажмите клавишу", "Press a key...") if action == _listening else GameManager.settings.get_binding_text(action)

func _on_key_pressed(action: String) -> void:
	_listening = action
	_refresh()

func _on_reset(action: String) -> void:
	GameManager.settings.reset_binding(action)
	refresh()

func reset_all() -> void:
	GameManager.settings.reset_all_bindings()
	refresh()
