class_name UiText
extends LabelSettings

# Все роли и обе вариации шрифта определены в ui_theme.tres.
# 2003265652 — тег wght. Строковый ключ "wght" Godot 4.8 игнорирует.
const THEME: Theme = preload("res://UI/Theme/ui_theme.tres")
# Сглаживание выполняет растеризатор шрифта. Без повторной фильтрации на полуцелых координатах при ×1,5.
const FILTER := CanvasItem.TEXTURE_FILTER_NEAREST
static var digit_snap: ShaderMaterial

# Тем же стилем можно пользоваться в .tres, обычном Control и при рисовании.
@export var role: StringName = &"Label":
	set(value):
		role = value
		font = face(value)
		font_size = pixels(value)
		outline_size = THEME.get_constant("outline_size", value)
		outline_color = THEME.get_color("font_outline_color", value)

static func settings(style: StringName, color := Color.WHITE) -> LabelSettings:
	var result := UiText.new()
	result.role = style
	result.font_color = color
	return result

static func set_label(label: Label, label_style: LabelSettings) -> void:
	label.label_settings = label_style
	if label_style is UiText and label_style.role in [&"AssemblerQuantity", &"AssemblerTime", &"AssemblerRate"]:
		label.material = digit_snap
	elif label.material == digit_snap:
		label.material = null

static func apply(control: Control, style: StringName) -> void:
	control.texture_filter = FILTER
	if style != control.get_class():
		control.theme_type_variation = style

static func face(style: StringName) -> Font:
	return THEME.get_font("font", style) if THEME.has_font("font", style) else THEME.default_font

static func pixels(style: StringName) -> int:
	return THEME.get_font_size("font_size", style) if THEME.has_font_size("font_size", style) else THEME.default_font_size

static func width(style: StringName, text: String) -> float:
	return face(style).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels(style)).x

static func draw(canvas: CanvasItem, style: StringName, at: Vector2, text: String, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, span := -1.0) -> void:
	var typeface := face(style)
	var px := pixels(style)
	var stroke := THEME.get_constant("outline_size", style)
	if stroke > 0:
		canvas.draw_string_outline(typeface, at, text, align, span, px, stroke, THEME.get_color("font_outline_color", style))
	canvas.draw_string(typeface, at, text, align, span, px, color)

static func _static_init() -> void:
	# При ×1,5 границы глифов попадают на полпикселя. NEAREST из-за ошибок
	# округления может повторить или пропустить строку атласа. Привязываем
	# вершины к экранным пикселям, округляя ровно половину в одну сторону.
	var shader := Shader.new()
	shader.code = """
		shader_type canvas_item;
		void vertex() {
			mat4 to_screen = CANVAS_MATRIX * MODEL_MATRIX;
			vec2 pixel = (to_screen * vec4(VERTEX, 0.0, 1.0)).xy;
			vec2 snapped = floor(pixel + vec2(0.501));
			VERTEX += inverse(mat2(to_screen)) * (snapped - pixel);
		}
	"""
	digit_snap = ShaderMaterial.new()
	digit_snap.shader = shader
	# Встроенные знаки, отсутствующие в Rubik. Системные шрифты не нужны.
	const SIGNS := {
		"→": ["......XX...", ".......XX..", "........XX.", "XXXXXXXXXXX", "XXXXXXXXXXX", "........XX.", ".......XX..", "......XX..."],
		"✓": ["........XX", ".......XXX", "......XXX.", "XX...XXX..", "XXX.XXX...", ".XXXXX....", "..XXX.....", "...X......"],
		"✱": ["...XX...", "XX.XX.XX", ".XXXXXX.", "..XXXX..", ".XXXXXX.", "XX.XX.XX", "...XX..."],
	}
	var symbols := FontFile.new()
	symbols.allow_system_fallback = false
	symbols.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	symbols.fixed_size = 16
	symbols.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	symbols.set_cache_ascent(0, 16, THEME.default_font.get_ascent(16))
	symbols.set_cache_descent(0, 16, THEME.default_font.get_descent(16))
	var size := Vector2i(16, 0)
	var atlas := Image.create(16 * SIGNS.size(), 16, false, Image.FORMAT_RGBA8)
	var x := 1
	for mark: String in SIGNS:
		var rows := PackedStringArray(SIGNS[mark])
		var rect := Rect2i(x, 1, rows[0].length(), rows.size())
		for y in rows.size():
			for i in rows[y].length():
				if rows[y][i] == "X":
					atlas.set_pixel(x + i, y + 1, Color.WHITE)
		var code := mark.unicode_at(0)
		var top := -6 - (rows.size() >> 1)
		symbols.set_glyph_advance(0, 16, code, Vector2(rect.size.x + 2, 0))
		symbols.set_glyph_offset(0, size, code, Vector2(1, top))
		symbols.set_glyph_size(0, size, code, rect.size)
		symbols.set_glyph_uv_rect(0, size, code, rect)
		symbols.set_glyph_texture_idx(0, size, code, 0)
		x += 16
	symbols.set_texture_image(0, size, 0, atlas)
	var base := (THEME.default_font as FontVariation).base_font
	base.set_fallbacks([symbols])
