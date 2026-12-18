extends Control

# Две колонки на интервал. Неполную историю прижимаем к правому краю.
const FONT := preload("res://Core/Fonts/Monocraft.ttf")
const BLUE := Color("71c7ff")
const COLUMNS := 60
var points: Array[Vector2] = []
var period := 60
var unit := ""
var seconds := 0
var cursor := -1

func _ready() -> void:
	mouse_exited.connect(func() -> void:
		cursor = -1
		queue_redraw())

func update_series(history: RefCounted, key: String, window: int, duration: int, suffix: String, power: bool) -> void:
	period = window
	seconds = duration
	unit = suffix
	points = history.series(key, period, COLUMNS, "power" if power else "items")
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		cursor = int(event.position.x)
		queue_redraw()

func _number(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0")

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.SOFT_SLOT)
	var high := 0.0
	for pair in points:
		high = maxf(high, maxf(pair.x, pair.y))
	var width := size.x - 16
	var height := size.y - 39
	var baseline := height + 20
	var count := mini(COLUMNS, period)
	var step := width / count
	var left := size.x - 8 - step * points.size()
	for i in 5:
		draw_rect(Rect2(8, roundf(20 + height * i / 4), width, 1), UiStyle.NAVY_3)
	var hovered := floori((cursor - left) / step) if cursor >= 0 else -1
	if hovered >= 0 and hovered < points.size():
		draw_rect(Rect2(left + step * hovered, 19, step, height + 1), UiStyle.NAVY_3)
		var sample := points[hovered]
		var age := maxi(0, seconds - hovered * ceili(float(period) / COLUMNS))
		_text("−%d" % age + _seconds(), 8, 14)
		_text(_number(sample.x) + unit, 114, 14, BLUE)
		_text(_number(sample.y) + unit, 251, 14, UiStyle.ORANGE)
	elif high > 0:
		_text(_number(high) + unit, 8, 14)
	else:
		_text(GameManager.settings.menu_text("Нет данных за период", "No data in this interval"), 8, 14)
	for i in points.size():
		for j in 2:
			if points[i][j] <= 0.0:
				continue
			var h := maxf(1, roundf(height * points[i][j] / high))
			var x := roundf(left + i * step + j * step * 0.5)
			draw_rect(Rect2(x, baseline - h, floorf(step * 0.5) - 1, h), BLUE if j == 0 else UiStyle.ORANGE)
	var divisions := 3 if period == 30 else 4
	for i in divisions + 1:
		var age := roundi(period * (divisions - i) / float(divisions))
		var caption := ("−%d" % age if age else "0") + _seconds()
		var extent := FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_text(caption, 8 + (width - extent) * i / divisions, size.y - 4)

func _seconds() -> String:
	return GameManager.settings.menu_text(" с", " s")

func _text(caption: String, x: float, y: float, tint := UiStyle.LIGHT) -> void:
	draw_string(FONT, Vector2(roundf(x), y), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
