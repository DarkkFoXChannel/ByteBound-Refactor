extends Control

# Небольшая вывеска над контуром ресурса. Один сегмент — один удар.
const FONT: Font = preload("res://Core/Fonts/Monocraft.ttf")
const FONT_SIZE: int = 18
const OUTLINE: Color = Color("101321")
const FACE: Color = Color("202436")
const INSET: Color = Color("141724")
const SEGMENT_GAP: int = 2
const FLASH_TIME: float = 0.13

var title: String = ""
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
	var hp: int = data.Health
	if key == target and hp == health and full == data.Full:
		return
	flash = FLASH_TIME if key == target and hp < health else 0.0
	set_process(flash > 0.0)
	target = key
	health = hp
	maximum = data.MaxHealth
	icon = data.Icon
	title = data.Title
	full = data.Full
	var name_width: float = FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	custom_minimum_size = Vector2(maxf(96.0, name_width + 48.0 + (26.0 if full else 0.0)), 52)
	queue_redraw()

func _process(delta: float) -> void:
	flash = maxf(0.0, flash - delta)
	queue_redraw()
	if flash <= 0.0:
		set_process(false)

func _draw() -> void:
	var w: float = size.x
	var mid: float = floorf(w / 2.0)
	# Ступенчатый край и указатель привязывают табличку к клетке.
	draw_rect(Rect2(4, 0, w - 8, 46), OUTLINE)
	draw_rect(Rect2(0, 4, w, 38), OUTLINE)
	draw_rect(Rect2(2, 2, w - 4, 42), OUTLINE)
	for i in 3:
		draw_rect(Rect2(mid - 6 + 2 * i, 46 + i * 2, 12 - i * 4, 2), OUTLINE)
	draw_rect(Rect2(4, 2, w - 8, 40), FACE)
	draw_rect(Rect2(2, 4, w - 4, 36), FACE)
	draw_rect(Rect2(6, 2, w - 12, 2), Color("454b63"))
	draw_texture_rect(icon, Rect2(6, 5, 24, 24), false)
	draw_string(FONT, Vector2(34, 23), title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color("fff7de"))
	if full:
		draw_texture_rect(Database.get_item_icon("Backpack"), Rect2(w - 30, 5, 22, 22), false)
		draw_rect(Rect2(w - 20, 14, 14, 14), OUTLINE)
		draw_rect(Rect2(w - 19, 15, 12, 12), Color("dc4454"))
		draw_rect(Rect2(w - 17, 20, 8, 2), Color.WHITE)
	draw_rect(Rect2(6, 29, w - 12, 12), INSET)
	var step: float = (w - 16 + SEGMENT_GAP) / maximum
	for i in maximum:
		var left: float = 8.0 + roundf(i * step)
		var width: float = 8.0 + roundf((i + 1) * step) - SEGMENT_GAP - left
		var filled: bool = i < health
		var color: Color = Color("51cd70") if filled else Color("b74751")
		if i == health and flash > 0.0:
			color = color.lerp(Color("ffdf98"), flash / FLASH_TIME)
		draw_rect(Rect2(left, 31, width, 8), color.darkened(0.3))
		draw_rect(Rect2(left, 31, width, 6), color)
		draw_rect(Rect2(left, 31, width, 2), Color("a6f783") if filled else color.lightened(0.18))
