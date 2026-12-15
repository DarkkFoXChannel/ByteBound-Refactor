extends RefCounted

const ART: String = "res://UI/MainMenu/TitleScreen/Art/"
const FONT: Font = preload("res://Core/Fonts/Monocraft.ttf")
const MINT := Color("50ffd2")
const WHITE := Color("f8fbff")
const MUTED := Color("b6c4df")
const WARNING := Color("ff917f")
const INK := Color("090e22")
const FACE := Color("283754")
const EDGE := Color("657ba2")
const ACTIVE := Color("194854")

static func box(fill: Color, edge: Color, bottom: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_border_width_all(2)
	style.border_color = edge
	style.set_corner_radius_all(5)
	style.corner_detail = 1
	style.anti_aliasing = false
	style.shadow_offset = Vector2(0, bottom)
	style.shadow_color = INK
	style.shadow_size = 1 if bottom > 0 else 0
	return style

static func label(parent: Node, caption: String, font_size: int = 18, color: Color = WHITE) -> Label:
	var item := Label.new()
	item.text = caption
	item.add_theme_font_override("font", FONT)
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(item)
	return item

static func row(parent: Node, gap: int = 12) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line

static func column(parent: Node, gap: int = 12) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", gap)
	parent.add_child(stack)
	return stack

static func panel(parent: Node, heading: String, width: int = 628) -> VBoxContainer:
	var frame := PanelContainer.new()
	var style := box(Color("19243d"), EDGE, 5)
	style.set_content_margin_all(26)
	frame.add_theme_stylebox_override("panel", style)
	frame.custom_minimum_size.x = width
	parent.add_child(frame)
	var stack: VBoxContainer = column(frame, 19)
	var header: HBoxContainer = row(stack, 12)
	for i in 2:
		if i == 1:
			var title: Label = label(header, heading, 24)
			title.add_theme_color_override("font_shadow_color", INK)
			title.add_theme_constant_override("shadow_offset_y", 2)
		var bar := ColorRect.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 2
		bar.color = Color("53698f")
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(bar)
	return stack

static func button(parent: Node, id: String, caption: String, callback: Callable, symbol: String = "", fill: Color = FACE, edge: Color = EDGE) -> Button:
	var item := Button.new()
	item.name = id
	item.accessibility_name = caption
	style_button(item, fill, edge)
	if symbol == "":
		item.text = caption
	elif caption == "":
		item.icon = load(ART + symbol + ".svg")
		item.expand_icon = true
		item.add_theme_constant_override("icon_max_width", 22)
		item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		item.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		# Значок и текст центрируем вместе при любой ширине кнопки.
		var line: HBoxContainer = row(item, 10)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		var icon := TextureRect.new()
		icon.texture = load(ART + symbol + ".svg")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size.x = 22
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(icon)
		label(line, caption)
		item.custom_minimum_size.x = line.get_combined_minimum_size().x + 30
		line.modulate = WARNING if edge == WARNING else WHITE
		item.draw.connect(func() -> void:
			if item.disabled:
				line.modulate = Color("738097")
			elif edge == WARNING:
				line.modulate = Color("ffc7bb")
			else:
				line.modulate = MINT if item.has_focus() or item.is_hovered() else WHITE
		)
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

static func style_button(item: Button, fill: Color = FACE, edge: Color = EDGE) -> void:
	item.custom_minimum_size = Vector2(54, 54)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.add_theme_font_override("font", FONT)
	item.add_theme_font_size_override("font_size", 18)
	item.add_theme_constant_override("h_separation", 10)
	item.add_theme_stylebox_override("normal", box(fill, edge, 3))
	var accent: Color = WARNING if edge == WARNING else MINT
	item.add_theme_stylebox_override("hover", box(Color("823842") if edge == WARNING else Color("2e4661"), accent, 3))
	item.add_theme_stylebox_override("pressed", box(ACTIVE, accent))
	item.add_theme_stylebox_override("disabled", box(Color("182138"), Color("344159")))
	# У красной кнопки рамка уже яркая, поэтому фокус меняет и заливку.
	item.add_theme_stylebox_override("focus", item.get_theme_stylebox("hover") if edge == WARNING else box(Color.TRANSPARENT, accent))
	item.add_theme_color_override("font_color", WARNING if edge == WARNING else WHITE)
	item.add_theme_color_override("font_hover_color", accent)
	item.add_theme_color_override("font_focus_color", accent)
	item.add_theme_color_override("icon_focus_color", accent)

static func primary(parent: Node, id: String, caption: String, callback: Callable, symbol: String = "") -> Button:
	return button(parent, id, caption, callback, symbol, ACTIVE, MINT)

static func confirm_actions(parent: Control, cancel: Callable, accept: Callable, caption: String, symbol: String) -> void:
	var footer: HBoxContainer = row(parent)
	var left: Button = button(footer, "Cancel", GameManager.settings.menu_text("Отмена", "Cancel"), cancel)
	var right: Button = button(footer, "Confirm", caption, accept, symbol, Color("5c2c3b"), WARNING)
	for item: Button in [left, right]:
		# При смене устройства ввода неподвижный курсор не оставляет второй выбор.
		item.add_theme_stylebox_override("focus", item.get_theme_stylebox("hover"))
		item.add_theme_stylebox_override("hover", item.get_theme_stylebox("normal"))
		item.gui_input.connect(_confirm_input.bind(item, left, right))
	left.focus_entered.connect(left.add_theme_color_override.bind("font_hover_color", MINT))
	left.focus_exited.connect(left.add_theme_color_override.bind("font_hover_color", WHITE))
	left.grab_focus()

static func _confirm_input(event: InputEvent, item: Button, left: Button, right: Button) -> void:
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO:
		item.grab_focus()
	elif event is InputEventKey and event.pressed:
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if code in [KEY_A, KEY_D]:
			(left if code == KEY_A else right).grab_focus()
			item.accept_event()

static func field(parent: Node, id: String, caption: String, limit: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.name = id
	edit.max_length = limit
	edit.text = caption
	edit.custom_minimum_size.y = 53
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_override("font", FONT)
	edit.add_theme_font_size_override("font_size", 18)
	var normal := box(Color("0e192e"), Color("536886"))
	normal.set_content_margin_all(10)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, MINT))
	edit.add_theme_color_override("font_color", WHITE)
	edit.add_theme_color_override("caret_color", MINT)
	edit.add_theme_color_override("selection_color", Color("26646c"))
	parent.add_child(edit)
	return edit

static func preview(parent: Node, texture: Texture2D, width: float) -> TextureRect:
	var img := TextureRect.new()
	img.texture = texture
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	img.custom_minimum_size = Vector2(width, roundf(width * 0.76))
	img.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(img)
	return img
