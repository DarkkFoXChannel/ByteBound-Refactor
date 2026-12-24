@tool
extends BaseButton

const IDLE: Texture2D = preload("Art/idle.png")
const ACTIVE: Texture2D = preload("Art/active.png")

@export var text: String:
	set(value):
		text = value
		accessibility_name = text
		queue_redraw()
var subtitle: String = ""
var animated: bool = true
@export var icon: Texture2D:
	set(value):
		icon = value
		queue_redraw()
@export var symbol := ""

var _symbol: TextureRect
var _shadow: TextureRect
var _lift: float = 0.0
var _motion: Tween

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	# Сглаживание только на знаке и его тени. Рамка и Rubik рисуются самой кнопкой.
	if not symbol.is_empty():
		_shadow = UiIcons.make_icon(self, symbol, Vector2.ZERO, Color("0a1125"), 33)
		_symbol = UiIcons.make_icon(self, symbol, Vector2.ZERO, Color.WHITE, 33)
	if Engine.is_editor_hint():
		return
	accessibility_name = text
	focus_entered.connect(_animate)
	focus_exited.connect(_animate)
	button_down.connect(_animate)
	button_up.connect(_animate)

func _gui_input(event: InputEvent) -> void:
	# Неподвижный курсор не перехватывает выбор при навигации с клавиатуры.
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO and not has_focus():
		grab_focus()

func _animate() -> void:
	var target: float = -1.0 if has_focus() else 0.0
	if get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]:
		target = 2.0
	if _motion:
		_motion.kill()
	if not animated:
		_set_lift(target)
		return
	_motion = create_tween()
	# Два шага за 90 мс, как в макете. Зона нажатия остаётся на месте.
	_motion.tween_interval(0.045)
	_motion.tween_callback(_set_lift.bind(lerpf(_lift, target, 0.5)))
	_motion.tween_interval(0.045)
	_motion.tween_callback(_set_lift.bind(target))
	queue_redraw()

func _set_lift(value: float) -> void:
	_lift = value
	queue_redraw()

func _draw() -> void:
	var active: bool = get_index() == 0 if Engine.is_editor_hint() else has_focus()
	var lift: float = -1.0 if Engine.is_editor_hint() and active else _lift
	# Поля текстуры содержат боковые стрелки и нижнюю тень.
	var frame := Rect2(-26, lift, size.x + 52, size.y + 3)
	draw_texture_rect(ACTIVE if active else IDLE, frame, false)
	if icon or _symbol:
		var center := Vector2(size.x * (0.18 if size.x < 300 else 0.11), size.y * 0.48 + lift)
		var bounds := Rect2(center - Vector2(16.5, 16.5), Vector2(33, 33))
		var tint := Color("50ffd2") if active else Color("becfeb")
		if _symbol:
			_shadow.position = bounds.position + Vector2(0, 2)
			_symbol.position = bounds.position
			_symbol.modulate = tint
		else:
			draw_texture_rect(icon, Rect2(bounds.position + Vector2(0, 2), bounds.size), false, Color("0a1125"))
			draw_texture_rect(icon, bounds, false, tint)
	var font := UiText.face(&"MenuAction")
	var px := UiText.pixels(&"MenuAction")
	var baseline: float = (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	var pos := Vector2(0, baseline + lift)
	if subtitle != "":
		pos.y -= 9
		UiText.draw(self, &"Label", pos + Vector2(0, 20), subtitle, Color("c2d7ec"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var shade := Color("091c2f") if active else Color("0e1435")
	UiText.draw(self, &"MenuAction", pos + Vector2(0, 2), text, shade, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	UiText.draw(self, &"MenuAction", pos, text, Color("f8fbff"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
