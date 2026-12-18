extends Control

# Пассивный индикатор потребителя. Данные берутся из той же нагрузки, что и у энергосети.
const WorldTag = preload("res://UI/Tooltip/resource_tag.gd")
var bolt := TextureRect.new()
var bar := ProgressBar.new()
var tip: Label

func _init() -> void:
	custom_minimum_size = Vector2(48, 38)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	var cell := Panel.new()
	cell.name = "PowerLamp"
	cell.size = Vector2(38, 38)
	cell.mouse_filter = MOUSE_FILTER_IGNORE
	cell.add_theme_stylebox_override("panel", UiStyle.soft_style(UiStyle.SOFT_SLOT, 3, UiStyle.STEEL, 1))
	add_child(cell)
	bolt.texture = UiIcons.get_texture("energy")
	bolt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bolt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bolt.texture_filter = TEXTURE_FILTER_NEAREST
	bolt.mouse_filter = MOUSE_FILTER_IGNORE
	bolt.position = Vector2(5.5, 5.5)
	bolt.size = Vector2(27, 27)
	cell.add_child(bolt)
	bar.name = "PowerBar"
	bar.position = Vector2(40, 0)
	bar.size = Vector2(8, 38)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	bar.step = 0.0
	bar.add_theme_stylebox_override("background", UiStyle.soft_style(UiStyle.SOFT_SLOT, 0))
	bar.add_theme_stylebox_override("fill", UiStyle.soft_style(UiStyle.YELLOW, 0))
	add_child(bar)
	tip = make_tip(bar)

func refresh(consumer: Building) -> void:
	var machine := consumer as Machine
	var actual := consumer.get_power_demand()
	if machine:
		actual *= 0.0 if machine.paused else machine.get_power_ratio()
		bar.max_value = machine.get_power_use()
	else:
		actual *= (consumer as RobotArm).get_power_ratio()
		bar.max_value = RobotArm.POWER_USE
	bolt.modulate = UiStyle.YELLOW if actual > 0.0 else UiStyle.STEEL
	bar.value = actual

func update_tip(left := true) -> void:
	if hovering(tip):
		show_reading(tip, "%s / %s%s" % [String.num(bar.value, 1).trim_suffix(".0"),
			String.num(bar.max_value, 1).trim_suffix(".0"), GameManager.settings.menu_text(" Вт", " W")], left)

static func make_tip(gauge: Control) -> Label:
	var label := UiStyle.make_label(gauge, "", Vector2.ZERO, Color("fff7de"))
	label.name = "GaugeTip"
	label.z_index = 2
	label.hide()
	var plate := UiStyle.soft_style(WorldTag.FACE, 2, WorldTag.OUTLINE, 2)
	plate.set_content_margin_all(5)
	plate.content_margin_left = 7
	plate.content_margin_right = 7
	label.add_theme_stylebox_override("normal", plate)
	return label

static func hovering(label: Label) -> bool:
	var gauge := label.get_parent_control()
	var over: bool = GameManager.is_mouse_in_window and gauge.get_global_rect().has_point(gauge.get_viewport().get_mouse_position()) \
			and not (GameManager.item_transfer and GameManager.item_transfer.is_busy()) and not GameManager.is_modal_ui_open()
	label.visible = over
	return over

static func show_reading(label: Label, reading: String, left := false) -> void:
	if label.text != reading:
		label.text = reading
		label.reset_size()
		var gauge := label.get_parent_control()
		var x := -gauge.position.x - label.size.x - 12 if left else gauge.size.x + 18
		label.position = Vector2(x, floorf((gauge.size.y - label.size.y) * 0.5))
