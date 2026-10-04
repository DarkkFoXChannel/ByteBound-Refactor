extends Control

# Маяки поверх мира: у края экрана — стрелка к маяку за экраном и расстояние,
# на карте (M) — крупные значки маяков и игрока

const EDGE_MARGIN: float = 34.0
const BADGE_SIZE: float = 30.0
const ICON_SCALE: float = 2.0
const BADGE_BACKGROUND: Color = Color(0.075, 0.075, 0.15, 0.85)
const OUTLINE: Color = Color("131327")
# Шрифт и размер — как у обычного текста интерфейса (UI/Theme/text.tres)
const TEXT_SETTINGS: LabelSettings = preload("res://UI/Theme/text.tres")
# Игрок на карте — первый кадр персонажа пака лицом вниз
const PLAYER_SHEET: Texture2D = preload("res://Tiny Factory/Assets/Character/Character_Idle_Spritesheet.png")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(GameManager.world) or not GameManager.world.is_started:
		return
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	var screen_rect: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size)
	var is_map_view: bool = GameManager.camera.is_map_view
	var player_pos: Vector2 = GameManager.player.global_position

	var edge_rect: Rect2 = screen_rect.grow(-EDGE_MARGIN)
	var placed: Array[Vector2] = []
	for beacon in GameManager.buildings.get_beacons():
		var screen_pos: Vector2 = canvas_transform * beacon.global_position
		if is_map_view:
			_draw_badge(screen_pos, beacon)
			continue
		if not beacon.show_arrow or screen_rect.has_point(screen_pos):
			continue
		# Маяк за экраном: значок прижимается к краю по направлению на него
		var center: Vector2 = screen_rect.get_center()
		var direction: Vector2 = (screen_pos - center).normalized()
		var edge_pos: Vector2 = _avoid_overlap(_clamp_to_edge(center, screen_pos, edge_rect), edge_rect, placed)
		placed.append(edge_pos)
		_draw_arrow(edge_pos, direction, beacon.get_color())
		_draw_badge(edge_pos, beacon)
		var distance: int = roundi(player_pos.distance_to(beacon.global_position) / 16.0)
		_draw_text(edge_pos + Vector2(0, BADGE_SIZE / 2.0 + 14.0), str(distance))

	if is_map_view:
		var player_screen_pos: Vector2 = canvas_transform * player_pos
		draw_texture_rect_region(PLAYER_SHEET, Rect2(player_screen_pos - Vector2(16, 20), Vector2(32, 32)), Rect2(0, 0, 32, 32))

func _clamp_to_edge(center: Vector2, target: Vector2, rect: Rect2) -> Vector2:
	var offset: Vector2 = target - center
	var half: Vector2 = rect.size / 2.0
	var scale_x: float = half.x / absf(offset.x) if offset.x != 0.0 else INF
	var scale_y: float = half.y / absf(offset.y) if offset.y != 0.0 else INF
	return center + offset * minf(scale_x, scale_y)

# Несколько маяков в одной стороне: значки раздвигаются вдоль края экрана
func _avoid_overlap(pos: Vector2, rect: Rect2, placed: Array[Vector2]) -> Vector2:
	var is_side_edge: bool = is_equal_approx(pos.x, rect.position.x) or is_equal_approx(pos.x, rect.end.x)
	var step: Vector2 = Vector2(0, BADGE_SIZE + 22.0) if is_side_edge else Vector2(BADGE_SIZE + 8.0, 0)
	var result: Vector2 = pos
	for attempt in 8:
		var is_free: bool = true
		for other in placed:
			if absf(other.x - result.x) < step.x + 1.0 and absf(other.y - result.y) < BADGE_SIZE + 22.0:
				is_free = false
		if is_free:
			break
		# По очереди в обе стороны от исходной точки: +1, -1, +2, -2...
		var shift: int = (floori(attempt / 2.0) + 1) * (1 if attempt % 2 == 0 else -1)
		result = (pos + step * shift).clamp(rect.position, rect.end)
	return result

func _draw_badge(pos: Vector2, beacon: Beacon) -> void:
	var badge: Rect2 = Rect2(pos - Vector2.ONE * BADGE_SIZE / 2.0, Vector2.ONE * BADGE_SIZE)
	draw_rect(badge, BADGE_BACKGROUND)
	draw_rect(badge, beacon.get_color(), false, 2.0)
	var icon_size: Vector2 = Vector2.ONE * Beacon.ICON_SIZE * ICON_SCALE
	draw_texture_rect_region(Beacon.ICONS, Rect2(pos - icon_size / 2.0, icon_size), Beacon.get_icon_region(beacon.icon_index), beacon.get_color())

func _draw_arrow(pos: Vector2, direction: Vector2, color: Color) -> void:
	var side: Vector2 = direction.orthogonal()
	var base: Vector2 = pos + direction * (BADGE_SIZE / 2.0 + 3.0)
	var points: PackedVector2Array = [base + direction * 9.0, base + side * 7.0, base - side * 7.0]
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, OUTLINE, 2.0)

func _draw_text(pos: Vector2, text: String) -> void:
	var width: float = 80.0
	var origin: Vector2 = pos - Vector2(width / 2.0, 0)
	var font: Font = TEXT_SETTINGS.font
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, TEXT_SETTINGS.font_size, 4, OUTLINE)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, TEXT_SETTINGS.font_size, Color.WHITE)
