class_name PixelButton

# Кнопка в стиле проекта: пиксельная подложка, надпись и прозрачная кнопка поверх.
# Подсвечивается при наведении. Используют окна, которые собирают кнопки в коде

const TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Increase&Decrease_Block.png")
const LABEL_SETTINGS: LabelSettings = preload("res://UI/Theme/text.tres")

static func make(text: String, action: Callable, min_size: Vector2 = Vector2(84, 28)) -> NinePatchRect:
	var background: NinePatchRect = NinePatchRect.new()
	background.texture = TEXTURE
	background.patch_margin_left = 4
	background.patch_margin_top = 4
	background.patch_margin_right = 4
	background.patch_margin_bottom = 4
	background.custom_minimum_size = min_size
	background.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label: Label = Label.new()
	label.text = text
	label.label_settings = LABEL_SETTINGS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_top = -3
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(label)
	var button: Button = Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(action)
	button.mouse_entered.connect(func() -> void: background.self_modulate = Color(1.25, 1.25, 1.25))
	button.mouse_exited.connect(func() -> void: background.self_modulate = Color.WHITE)
	background.add_child(button)
	return background
