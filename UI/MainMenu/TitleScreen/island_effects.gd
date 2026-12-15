extends Control

# Координаты анимаций из макета. Слой масштабируется и обрезается вместе с фоном.
const GRID := Vector2(836, 470)
const CHIMNEYS: Array[Vector2] = [Vector2(691, 347), Vector2(752, 365), Vector2(582, 384), Vector2(653, 403)]
const FIRES: Array[Vector2] = [Vector2(678, 379), Vector2(737, 392), Vector2(576, 420), Vector2(641, 441)]
const LIGHTS: Array[Vector2] = [Vector2(765, 134), Vector2(123, 327)]

@onready var background: TextureRect = get_parent() as TextureRect
var _time: float = 0.0
var _last_frame: float = 0.0

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	if _time - _last_frame >= 0.065:
		_last_frame = _time
		queue_redraw()

func _draw() -> void:
	var image_size: Vector2 = background.texture.get_size()
	var cover: Vector2 = image_size * maxf(size.x / image_size.x, size.y / image_size.y)
	draw_set_transform((size - cover) * 0.5, 0.0, cover / GRID)
	_draw_sea()
	_draw_factory()
	_draw_lights()

func _noise(index: float) -> float:
	return fposmod(sin(index * 134.3 + 87.18) * 13428.534, 1.0)

func _blink(phase: float) -> float:
	return 0.5 + 0.5 * sin(phase)

func _pixel(x: float, y: float, w: int, h: int, color: Color, opacity: float) -> void:
	draw_rect(Rect2(floorf(x), floorf(y), w, h), Color(color, opacity))

func _draw_sea() -> void:
	for i in 80:
		var y: float = 234 + _noise(i) * 114
		var x: float = 166 + _noise(i + 90) * 370
		# Исключаем островки и выступы берега.
		if (x < 199 and y > 264) or (x > 225 and x < 334 and y > 249 and y < 297) or (x > 459 and y > 298):
			continue
		var flash: float = pow(_blink(_time * 2.7 + i * 58), 6)
		var tint := Color("fff5b4") if x < 254 else Color("b0faff")
		_pixel(x + sin(_time + i) * 4, y, 2 + floori(_noise(i + 42) * 6), 1, tint, flash * 0.75)

func _draw_factory() -> void:
	for pipe in CHIMNEYS:
		for i in 5:
			var age: float = fposmod(_time * 0.29 + _noise(i + pipe.x), 1.0)
			var r: int = 1 + floori(age * 3)
			var x: float = pipe.x + 10 * age + 2 * sin(age * 7 + i) - r
			_pixel(x, pipe.y - 2 - age * 26, r * 2, r * 2, Color("d7e8f4"), 0.32 * (1 - age))
	for fire in FIRES:
		_pixel(fire.x - 5, fire.y - 2, 10, 5, Color("ffb134"), _blink(_time * 7 + fire.x) * 0.28)
		for j in 3:
			var age: float = fposmod(_time * 0.9 + _noise(fire.x + j), 1.0)
			_pixel(fire.x + j * 3 - 3, fire.y + 1 - age * 6, 2, 2, Color("fff789"), 1 - age)
	_draw_pulse(Vector2(660, 342), Vector2(726, 324), 0.0)
	_draw_pulse(Vector2(523, 418), Vector2(560, 426), 0.56)
	_draw_pulse(Vector2(637, 338), Vector2(660, 342), 0.71)

func _draw_pulse(start: Vector2, end: Vector2, phase: float) -> void:
	var progress: float = fposmod(_time * 0.46 + phase, 1.0)
	for i in 4:
		var fraction: float = progress - i * 0.021
		if fraction > 0:
			var p: Vector2 = start.lerp(end, fraction)
			_pixel(p.x, p.y, 3, 1, Color("e1ffff"), (0.94 - i * 0.2) * sin(progress * PI))

func _draw_lights() -> void:
	var glow: float = _blink(_time * 2.15)
	for light in LIGHTS:
		_pixel(light.x - 4, light.y - 4, 9, 9, Color("41fcff"), glow * 0.46)
		_pixel(light.x - 1, light.y - 1, 3, 3, Color("e1ffff"), 0.3 + glow * 0.6)
	for i in 6:
		var age: float = fposmod(_time * 0.14 + _noise(i), 1.0)
		_pixel(761 + _noise(i + 11) * 9, 80 - age * 78, 1, 3, Color("96fcff"), sin(age * PI) * 0.92)
	for j in 22:
		var age: float = fposmod(_time * 0.09 + _noise(j), 1.0)
		var x: float = _noise(j + 100) * 249 + 10 * sin(_time * 0.8 + j)
		var y: float = 400 - _noise(j + 150) * 54 - age * 75
		_pixel(x, y, 1 + j % 2, 1 + j % 2, Color("fff683"), sin(age * PI) * _blink(_time * 1.6 + j) * 0.85)
