extends Node2D

# Значки над машинами в мире, как в Forager и Nova Lands: маленькое кольцо прогресса над корпусом,
# внутри — полупрозрачная иконка того, что машина делает, цвет кольца — состояние, рядом — сколько
# готового внутри. Выход полон — кольцо и уголки вокруг машины мигают оранжевым.
# Что показать, решает сама постройка (Building.get_badge, {} — ничего); модуль только рисует,
# пикселями мира. Иконки — отдельным слоем со сглаживанием: уменьшенные, они без него рвутся

const RING_OUTER: float = 9.5
const RING_INNER: float = 7.5
const ICON_SIZE: float = 12.0
# Monocraft ровный на 7 (как 21 в окнах): пиксель шрифта совпадает с пикселем мира
const COUNT_FONT_SIZE: int = 7
const FONT: Font = preload("res://Core/Fonts/Monocraft.ttf")
const STATE_COLORS: Dictionary = {
	"working": Color("5ee05e"), "low_power": Color("f2c224"), "no_power": Color("ff4a4a"),
	"waiting": Color("5d6c93"), "idle": Color("5d6c93"), "full": Color("ff9a3c"), "paused": Color("8a96b8"),
}
const DISC_COLOR: Color = Color(0.06, 0.07, 0.12, 0.82)
const TRACK_COLOR: Color = Color(0.17, 0.2, 0.3, 0.95)
const OUTLINE_COLOR: Color = Color(0, 0, 0, 0.55)
const COUNT_COLOR: Color = Color("fff6e8")

# Подложка значка (обводка, круг, пустое кольцо) — одна картинка; поверх рисуется заполненная часть кольца
var base_texture: ImageTexture = null
var base_offset: Vector2 = Vector2.ZERO
# Пиксели кольца: [смещение, доля круга от верха по часовой стрелке]
var ring_pixels: Array = []
# Что рисовать в этом кадре: [центр, данные значка, постройка]
var entries: Array = []
var icons: Node2D = null
var show_all := false

func _unhandled_input(event: InputEvent) -> void:
	if visible and not GameManager.is_typing() and not GameManager.is_modal_ui_open() and event.is_action_pressed("machine_overlay"):
		show_all = not show_all
		get_viewport().set_input_as_handled()

func _ready() -> void:
	z_index = 100
	_build_base()
	icons = Node2D.new()
	icons.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	icons.draw.connect(_draw_icons)
	add_child(icons)
	EventBus.map_view_changed.connect(func(is_map: bool) -> void: visible = not is_map)

func _build_base() -> void:
	var reach: int = ceili(RING_OUTER) + 1
	var image: Image = Image.create(reach * 2, reach * 2, false, Image.FORMAT_RGBA8)
	base_offset = -Vector2(reach, reach)
	for y in range(-reach, reach):
		for x in range(-reach, reach):
			var distance: float = Vector2(x + 0.5, y + 0.5).length()
			var color: Color = Color.TRANSPARENT
			if distance < RING_INNER:
				color = DISC_COLOR
			elif distance < RING_OUTER:
				color = TRACK_COLOR
				ring_pixels.append([Vector2(x, y), fposmod(atan2(x + 0.5, -(y + 0.5)) / TAU, 1.0)])
			elif distance < RING_OUTER + 1.0:
				color = OUTLINE_COLOR
			image.set_pixel(x + reach, y + reach, color)
	base_texture = ImageTexture.create_from_image(image)

func _process(_delta: float) -> void:
	entries.clear()
	if GameManager.buildings == null:
		return
	var view: Rect2 = (get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(48.0)
	var buildings: Array = []
	if show_all:
		buildings = GameManager.buildings.get_placed_buildings()
	elif is_instance_valid(GameManager.station_window) and GameManager.station_window.is_open() and is_instance_valid(GameManager.station_window.machine):
		buildings.append(GameManager.station_window.machine)
	elif is_instance_valid(GameManager.buildings.hovered):
		buildings.append(GameManager.buildings.hovered)
	for building: Building in buildings:
		if not view.has_point(building.global_position):
			continue
		var badge: Dictionary = building.get_badge()
		if not badge.is_empty():
			entries.append([_get_anchor(building), badge, building])
	queue_redraw()
	icons.queue_redraw()

# Над серединой верхней грани постройки. Машины пака на 16 пикселей выше своей клетки; выше этого
# в кадре бывает пустое место под дым (каменная печь) — его не считаем
func _get_anchor(building: Building) -> Vector2:
	return Vector2(roundf(building.global_position.x), roundf(_get_body_top(building)) - 5.0)

func _get_body_top(building: Building) -> float:
	var cell_top: float = building.global_position.y - building.size.y * 8.0
	var sprite: Variant = building.get("sprite")
	if sprite is Sprite2D:
		return clampf((sprite.get_global_transform() * sprite.get_rect()).position.y, cell_top - 16.0, cell_top)
	return cell_top

func _draw() -> void:
	var blink: float = 0.55 + 0.45 * sin(Time.get_ticks_msec() / 150.0)
	for entry in entries:
		var center: Vector2 = entry[0]
		var badge: Dictionary = entry[1]
		var state: String = badge.get("State", "working")
		var color: Color = STATE_COLORS.get(state, STATE_COLORS["working"])
		draw_texture(base_texture, center + base_offset)
		if state == "full":
			color.a = blink
			_draw_corners(entry[2], color)
		if state != "waiting" and state != "idle":
			# При нулевом прогрессе без питания иначе виден лишь один красный пиксель.
			var progress: float = 1.0 if state in ["full", "no_power"] else clampf(badge.get("Progress", 0.0), 0.0, 1.0)
			for pixel in ring_pixels:
				if pixel[1] <= progress:
					draw_rect(Rect2(center + pixel[0], Vector2.ONE), color)
		# Пауза: прогресс застыл серым, справа сверху от кольца — две чёрточки
		if state == "paused":
			var at: Vector2 = center + Vector2(RING_OUTER - 1.0, -RING_OUTER - 1.0)
			draw_rect(Rect2(at - Vector2.ONE, Vector2(5, 6)), Color.BLACK)
			draw_rect(Rect2(at, Vector2(1, 4)), color)
			draw_rect(Rect2(at + Vector2(2, 0), Vector2(1, 4)), color)
		var count: int = badge.get("Count", 0)
		if count > 0:
			var text: String = "x%d" % count
			var at: Vector2 = center + Vector2(RING_OUTER - 2.0, RING_OUTER + 2.0)
			draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT_SIZE, 2, Color.BLACK)
			draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT_SIZE, color if state == "full" else COUNT_COLOR)

func _draw_icons() -> void:
	for entry in entries:
		var badge: Dictionary = entry[1]
		var state: String = badge.get("State", "working")
		var alpha: float = 0.5 if state in ["waiting", "idle", "paused"] else 0.9
		var rect: Rect2 = Rect2(entry[0] - Vector2(ICON_SIZE, ICON_SIZE) / 2.0, Vector2(ICON_SIZE, ICON_SIZE))
		icons.draw_texture_rect(Database.get_item_icon(badge.get("Item", "")), rect, false, Color(1, 1, 1, alpha))

# Выход полон: мигающие уголки вокруг машины (вместе с её спрайтом)
func _draw_corners(building: Building, color: Color) -> void:
	var half: Vector2 = Vector2(building.size) * 8.0
	var top: float = _get_body_top(building)
	var rect: Rect2 = Rect2(Vector2(building.global_position.x - half.x, top), Vector2(half.x * 2.0, building.global_position.y + half.y - top)).grow(1.0)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var inward: Vector2 = (rect.get_center() - corner).sign()
		draw_rect(Rect2(Vector2(minf(corner.x, corner.x + inward.x * 4.0), corner.y - (1.0 if inward.y < 0 else 0.0)), Vector2(4, 1)), color)
		draw_rect(Rect2(Vector2(corner.x - (1.0 if inward.x < 0 else 0.0), minf(corner.y, corner.y + inward.y * 4.0)), Vector2(1, 4)), color)
