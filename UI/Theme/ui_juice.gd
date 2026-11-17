class_name UiJuice
extends RefCounted

# Отзывчивость интерфейса, как в рогаликах: наведение подсвечивает, нажатие сжимает и отпускает
# пружиной, ошибка — покачивание с красной вспышкой. Всё короткое (до 0,2 с) и не мешает щёлкать дальше

const HOVER_TIME: float = 0.08
const HOVER_LIGHT: Color = Color(1.18, 1.18, 1.22)
const HOVER_FRAME: Color = Color(1, 1, 1, 0.55)
const PRESS_SCALE: float = 0.9
const PRESS_TIME: float = 0.16
const SHAKE_TIME: float = 0.24
const SHAKE_PIXELS: float = 3.0
const ERROR_FLASH: Color = Color(1.6, 0.6, 0.55)
const RING_TIME: float = 0.4
const FLY_TIME: float = 0.35

# Подсветить при наведении (или снять подсветку)
static func hover(control: CanvasItem, is_on: bool) -> void:
	_tween_property(control, "modulate", HOVER_LIGHT if is_on else Color.WHITE, HOVER_TIME)

# Нажатие: сжаться и вернуться пружиной вокруг середины
static func press(control: Control) -> void:
	if not control.is_inside_tree():
		return
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2.ONE * PRESS_SCALE
	var tween: Tween = control.create_tween()
	tween.tween_property(control, "scale", Vector2.ONE, PRESS_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Нельзя: покачаться из стороны в сторону и вспыхнуть красным
static func shake(control: Control) -> void:
	# Повторное покачивание до конца прошлого начинается с исходного места, а не со сдвинутого
	if not control.has_meta("juice_x"):
		control.set_meta("juice_x", control.position.x)
	var start: float = control.get_meta("juice_x")
	control.position.x = start
	control.modulate = ERROR_FLASH
	var tween: Tween = control.create_tween()
	for offset in [SHAKE_PIXELS, -SHAKE_PIXELS, SHAKE_PIXELS * 0.5, 0.0]:
		tween.tween_property(control, "position:x", start + offset, SHAKE_TIME / 4.0)
	tween.parallel().tween_property(control, "modulate", Color.WHITE, SHAKE_TIME)

# Звонок колокольчика: качнуться вокруг верхней точки
static func ring(control: Control) -> void:
	control.pivot_offset = Vector2(control.size.x / 2.0, 0.0)
	var tween: Tween = control.create_tween()
	for angle in [0.35, -0.3, 0.2, -0.1, 0.0]:
		tween.tween_property(control, "rotation", angle, RING_TIME / 5.0)

# Отклик для любой кнопки или ячейки: под курсором светлеет, при нажатии ЛКМ — пружинка. Кнопка (Button)
# пружинит по pressed, остальное — по нажатию мыши (событие не съедается: щелчок работает как раньше).
# target — что анимировать, если это не сам control (подложка у пиксельной кнопки)
static func attach(control: Control, target: Control = null) -> void:
	var animated: Control = target if target else control
	control.mouse_entered.connect(func() -> void: hover(animated, true))
	control.mouse_exited.connect(func() -> void: hover(animated, false))
	var button: BaseButton = control as BaseButton
	if button:
		button.pressed.connect(func() -> void: press(animated))
	else:
		control.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				press(animated))

# Предмет летит из точки в точку (координаты окна) и тает: видно, куда он ушёл
static func fly(parent: Control, item: String, from: Vector2, to: Vector2) -> void:
	var icon: TextureRect = UiStyle.make_icon(parent, item, Rect2(from - Vector2(12, 12), Vector2(24, 24)))
	icon.z_index = 10
	icon.top_level = true
	icon.global_position = from - Vector2(12, 12)
	var tween: Tween = icon.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(icon, "global_position", to - Vector2(12, 12), FLY_TIME)
	tween.tween_property(icon, "scale", Vector2(0.6, 0.6), FLY_TIME)
	tween.tween_property(icon, "modulate:a", 0.4, FLY_TIME)
	tween.chain().tween_callback(icon.queue_free)

# Тонкая белая рамка наведения поверх control: показывать через set_visible
static func make_hover_frame(control: Control, rect: Rect2) -> Panel:
	var frame: Panel = UiStyle.make_frame(control, rect, HOVER_FRAME, 1)
	frame.visible = false
	return frame

# Вне дерева твин не идёт — значение ставится сразу
static func _tween_property(control: CanvasItem, property: String, value: Variant, time: float) -> void:
	if not control.is_inside_tree():
		control.set(property, value)
		return
	var tween: Tween = control.create_tween()
	tween.tween_property(control, property, value, time)
