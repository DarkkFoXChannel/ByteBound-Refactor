extends RefCounted

# Две строки Rubik 14 под значком, между ними разделитель в 1 px.
const ICON_TOP := 2
const NUMBER_HEIGHT := 18
const RATE_HEIGHT := NUMBER_HEIGHT + 1 # Верхнее поле AssemblerRate.
const MINUTE_Y := ICON_TOP + 32 + NUMBER_HEIGHT
const RATE_TOP := MINUTE_Y + 1
const CARD_HEIGHT := MINUTE_Y + RATE_HEIGHT + 1
const RATE_COLOR := Color("65ed8c")
const CLOCK_SIZE := 16
const CLOCK_GAP := 5
const TIME_PAD := 8

var time_width := 0

func frame(row: Button, active: bool) -> void:
	row.custom_minimum_size.y = CARD_HEIGHT
	for state in ["normal", "hover", "pressed"]:
		var style := row.get_theme_stylebox(state) as StyleBoxFlat
		style.set_border_width_all(1)
		if active:
			style.border_width_left = 3
		else:
			style.border_color = UiStyle.STEEL if state == "hover" else UiStyle.DIVIDER
	row.draw.connect(_draw_minute.bind(row, 3 if active else 1))

func _draw_minute(row: Button, left: int) -> void:
	var width := row.size.x - left - 1
	row.draw_rect(Rect2(left, MINUTE_Y, width, 1), Color(0.75, 0.81, 1.0, 0.22))
	row.draw_rect(Rect2(left, RATE_TOP, width, CARD_HEIGHT - RATE_TOP), Color(0, 0, 0, 0.16))

# Обе подписи растут от оси значка, не меняя шаг ингредиентов.
func add_amounts(icon: TextureRect, amount: int, seconds: float) -> void:
	var count := UiStyle.make_count(icon, str(amount), Color.WHITE, &"AssemblerQuantity")
	count.name = "Count"
	var rate := UiStyle.make_label(icon, String.num(amount * 60.0 / seconds, 1).trim_suffix(".0"), Vector2.ZERO, RATE_COLOR, &"AssemblerRate")
	rate.name = "PerMinute"
	for label: Label in [count, rate]:
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var number_width := maxf(32.0, ceilf(label.get_combined_minimum_size().x))
		label.anchor_left = 0.5
		label.anchor_right = 0.5
		label.offset_left = -number_width * 0.5
		label.offset_right = number_width * 0.5
		label.offset_top = 0 if label == count else NUMBER_HEIGHT + 1
		label.offset_bottom = label.offset_top + (NUMBER_HEIGHT if label == count else RATE_HEIGHT)

func _seconds_text(seconds: float) -> String:
	return String.num(seconds, 2).trim_suffix(".0")

# Сохраняем ширину колонки по обычным стилям, чтобы ось часов не сдвигалась.
func measure_times(recipes: Array[String], seconds: Callable) -> void:
	time_width = ceili(UiText.width(&"MinuteRate", "60"))
	for recipe in recipes:
		var text := _seconds_text(seconds.call(recipe))
		time_width = maxi(time_width, ceili(UiText.width(&"CycleTime", text)))

func add_time(row: Button, seconds: float, formula_height: int) -> void:
	_time_line(row, "Time", _seconds_text(seconds), Color.WHITE, 0, formula_height)
	_time_line(row, "Minute", "60", RATE_COLOR, RATE_TOP, CARD_HEIGHT - 1)

func _time_line(row: Button, key: String, text: String, color: Color, top: int, bottom: int) -> void:
	var dial := Control.new()
	dial.name = key + "Clock"
	dial.draw.connect(_draw_clock.bind(dial))
	dial.modulate = color
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dial)
	dial.anchor_left = 1.0
	dial.anchor_right = 1.0
	dial.offset_right = -TIME_PAD - time_width - CLOCK_GAP
	dial.offset_left = dial.offset_right - CLOCK_SIZE
	dial.offset_top = (top + bottom - CLOCK_SIZE) * 0.5
	dial.offset_bottom = dial.offset_top + CLOCK_SIZE
	var label := UiStyle.make_label(row, text, Vector2.ZERO, color, &"AssemblerTime" if key == "Time" else &"AssemblerRate")
	label.name = key
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.anchor_left = 1.0
	label.anchor_right = 1.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.offset_left = -TIME_PAD - time_width
	label.offset_right = -TIME_PAD
	label.offset_top = top
	label.offset_bottom = bottom

func _draw_clock(dial: Control) -> void:
	var center := dial.size * 0.5
	dial.draw_circle(center, 6.7, Color.WHITE, false, 1.4, true)
	dial.draw_polyline([center + Vector2(0, -4.5), center, center + Vector2(3.2, 2.0)], Color.WHITE, 1.4, true)
