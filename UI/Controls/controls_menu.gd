extends Control

signal closed

const UI = preload("res://UI/MainMenu/menu_ui.gd")
const WIDTH: float = 520.0
const HEIGHT: float = 540.0

var bindings := preload("res://UI/Controls/binding_list.gd").new()
var _window: Panel

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_center)

func open() -> void:
	visible = true
	_center()
	bindings.refresh()
	bindings.focus_first()

func close() -> void:
	visible = false
	closed.emit()

func _center() -> void:
	if _window:
		_window.position = ((size - _window.size) / 2.0).round()

func _build() -> void:
	_window = UiStyle.make_window(self, Rect2(Vector2.ZERO, Vector2(WIDTH, HEIGHT)))
	_window.add_theme_stylebox_override("panel", UI.box(Color("19243d"), UI.EDGE, 5))
	var column: VBoxContainer = VBoxContainer.new()
	column.position = Vector2(18, 12)
	column.size = Vector2(WIDTH - 36, HEIGHT - 24)
	column.add_theme_constant_override("separation", 8)
	_window.add_child(column)
	var title: Label = UI.label(column, _t("Управление", "Controls"), &"WindowTitle")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var divider: ColorRect = UiStyle.make_divider(column, Rect2(0, 0, column.size.x, 2))
	divider.custom_minimum_size = Vector2(0, 2)

	column.add_child(bindings)
	var footer: HBoxContainer = UI.row(column, 8)
	footer.alignment = BoxContainer.ALIGNMENT_END
	for item: Button in [
		UI.button(footer, "ResetAll", _t("Сбросить всё", "Reset All"), bindings.reset_all),
		UI.primary(footer, "Done", _t("Готово", "Done"), close, "check")
	]:
		item.custom_minimum_size.y = 42
