@tool
extends BaseButton

const IDLE: Texture2D = preload("Art/idle.png")
const ACTIVE: Texture2D = preload("Art/active.png")
const FONT_SIZE: int = 23
static var _font: FontFile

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

var _lift: float = 0.0
var _motion: Tween

static func _static_init() -> void:
	# Сглаживание, как у текста в макете, только для заглавной сцены.
	_font = preload("res://Core/Fonts/Monocraft.ttf").duplicate() as FontFile
	_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER

func _ready() -> void:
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
	if icon:
		var center := Vector2(size.x * (0.18 if size.x < 300 else 0.11), size.y * 0.48 + lift)
		var bounds := Rect2(center - Vector2(16.5, 16.5), Vector2(33, 33))
		draw_texture_rect(icon, Rect2(bounds.position + Vector2(0, 2), bounds.size), false, Color("0a1125"))
		draw_texture_rect(icon, bounds, false, Color("50ffd2") if active else Color("becfeb"))
	var baseline: float = (size.y + _font.get_ascent(FONT_SIZE) - _font.get_descent(FONT_SIZE)) * 0.5 - 2
	var pos := Vector2(0, baseline + lift)
	if subtitle != "":
		pos.y -= 9
		draw_string(_font, pos + Vector2(0, 20), subtitle, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color("c2d7ec"))
	var shade := Color("091c2f") if active else Color("0e1435")
	draw_string(_font, pos + Vector2(0, 2), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, shade)
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, Color("f8fbff"))
