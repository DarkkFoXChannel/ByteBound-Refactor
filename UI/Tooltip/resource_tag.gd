extends Control

# Общая вывеска мира. У ресурсов один сегмент соответствует одному удару.
const FONT: Font = preload("res://Core/Fonts/Monocraft.ttf")
const FONT_SIZE: int = 18
const OUTLINE: Color = Color("101321")
const FACE: Color = Color("202436")
const INSET: Color = Color("141724")
const SEGMENT_GAP: int = 2
const BAR_WIDTH := 120
const DETAIL_SIZE := 16
const FLASH_TIME: float = 0.13

var title: String = ""
var detail := ""
var progress := -1
var icon: Texture2D
var full: bool = false
var health: int = 0
var maximum: int = 0
var target: String = ""
var flash: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func update_tag(key: String, data: Dictionary) -> void:
	var hp: int = data.get("Health", 0)
	if (key == target and hp == health and maximum == data.get("MaxHealth", 0)
			and full == data.get("Full", false) and title == data.Title
			and detail == data.get("Body", "") and progress == data.get("Progress", -1)):
		return
	flash = FLASH_TIME if key == target and hp < health else 0.0
	set_process(flash > 0.0)
	target = key
	health = hp
	maximum = data.get("MaxHealth", 0)
	icon = data.Icon
	title = data.Title
	full = data.get("Full", false)
	detail = data.get("Body", "")
	progress = data.get("Progress", -1)
	var name_width: float = FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var width := name_width + 44.0 + (26.0 if full else 0.0)
	var height := 34.0
	if detail != "":
		width = maxf(width, FONT.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x + 20)
		height += 20
	if maximum > 0 or progress >= 0:
		width = maxf(width, BAR_WIDTH + 16)
		height += 14
	custom_minimum_size = Vector2(ceilf(width / 2.0) * 2.0, height + 6)
	queue_redraw()

func _process(delta: float) -> void:
	flash = maxf(0.0, flash - delta)
	queue_redraw()
	if flash <= 0.0:
		set_process(false)

func _draw() -> void:
	var w: float = size.x
	var mid: float = floorf(w / 2.0)
	var h := size.y - 6
	# Ступенчатый край и указатель привязывают табличку к клетке.
	draw_rect(Rect2(4, 0, w - 8, h), OUTLINE)
	draw_rect(Rect2(0, 4, w, h - 8), OUTLINE)
	draw_rect(Rect2(2, 2, w - 4, h - 4), OUTLINE)
	for i in 3:
		draw_rect(Rect2(mid - 6 + 2 * i, h + i * 2, 12 - i * 4, 2), OUTLINE)
	draw_rect(Rect2(4, 2, w - 8, h - 6), FACE)
	draw_rect(Rect2(2, 4, w - 4, h - 10), FACE)
	draw_rect(Rect2(6, 2, w - 12, 2), Color("454b63"))
	var title_width := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var x := floorf(mid - (title_width + 28 + (26 if full else 0)) * 0.5)
	draw_texture_rect(icon, Rect2(x, 5, 24, 24), false)
	draw_string(FONT, Vector2(x + 28, 23), title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color("fff7de"))
	if full:
		draw_texture_rect(Database.get_item_icon("Backpack"), Rect2(w - 30, 5, 22, 22), false)
		draw_rect(Rect2(w - 20, 14, 14, 14), OUTLINE)
		draw_rect(Rect2(w - 19, 15, 12, 12), Color("dc4454"))
		draw_rect(Rect2(w - 17, 20, 8, 2), Color.WHITE)
	if detail != "":
		draw_string(FONT, Vector2(0, 44), detail, HORIZONTAL_ALIGNMENT_CENTER, w, DETAIL_SIZE, Color("c3d6ee"))
	if maximum <= 0 and progress < 0:
		return
	var start := mid - BAR_WIDTH * 0.5
	var y := h - 15
	draw_rect(Rect2(start - 2, y - 2, BAR_WIDTH + 4, 12), INSET)
	if progress >= 0:
		var amount := roundf(BAR_WIDTH * progress / 100.0)
		draw_rect(Rect2(start, y, amount, 8), Color("3476ae"))
		draw_rect(Rect2(start, y, amount, 6), Color("71cafa"))
		return
	var step: float = float(BAR_WIDTH + SEGMENT_GAP) / maximum
	for i in maximum:
		var left: float = start + roundf(i * step)
		var width: float = start + roundf((i + 1) * step) - SEGMENT_GAP - left
		var filled: bool = i < health
		var color: Color = Color("51cd70") if filled else Color("b74751")
		if i == health and flash > 0.0:
			color = color.lerp(Color("ffdf98"), flash / FLASH_TIME)
		draw_rect(Rect2(left, y, width, 8), color.darkened(0.3))
		draw_rect(Rect2(left, y, width, 6), color)
		draw_rect(Rect2(left, y, width, 2), Color("a6f783") if filled else color.lightened(0.18))
