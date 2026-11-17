extends ColorRect

# Лёгкое затемнение мира, пока открыто какое-нибудь окно. Окна сами входят в группу WINDOWS_GROUP,
# этот модуль только смотрит, открыто ли одно из них. Стоит первым в UI: темнеет мир, а карман,
# вкладки и окна остаются яркими. Мышь проходит насквозь — в мир можно щёлкать и бросать предметы

const WINDOWS_GROUP: StringName = &"ui_windows"
const DIM_ALPHA: float = 0.3
# За сколько секунд затемнение появляется и уходит
const FADE_TIME: float = 0.12

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(0, 0, 0, 0)
	visible = false

func _process(delta: float) -> void:
	var target: float = DIM_ALPHA if is_any_window_open() else 0.0
	color.a = move_toward(color.a, target, delta * DIM_ALPHA / FADE_TIME)
	visible = color.a > 0.0

func is_any_window_open() -> bool:
	for window in get_tree().get_nodes_in_group(WINDOWS_GROUP):
		if is_window_open(window):
			return true
	return false

# Окна открываются по-разному: метод is_open(), поле is_open или просто видимость
static func is_window_open(window: Node) -> bool:
	if window is CanvasItem and not window.is_visible_in_tree():
		return false
	if window.has_method("is_open"):
		return window.is_open()
	var flag: Variant = window.get("is_open")
	return flag if flag is bool else true
