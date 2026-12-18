extends RefCounted

# Общие детали окон построек. Склад и верстак дисков получают внешнюю рамку от инвентаря.
const FACE := Color("181e2e")
const SECTION := Color("1e263b")
const CROSS := ["X.....X", ".X...X.", "..X.X..", "...X...", "..X.X..", ".X...X.", "X.....X"]

static func column(parent: MarginContainer, width: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UiStyle.window_style(FACE)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = width
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	return body

static func button(parent: Control, dimensions: Vector2, action: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = dimensions
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", UiStyle.soft_style(UiStyle.NAVY_3, 2, UiStyle.DIVIDER, 1))
	btn.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.DIVIDER, 2, UiStyle.LIGHT, 1))
	btn.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.SOFT_SLOT, 2, UiStyle.ORANGE, 1))
	btn.add_theme_stylebox_override("disabled", UiStyle.soft_style(SECTION, 2))
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

static func caption(parent: Control, text: String) -> Label:
	var label := UiStyle.make_label(parent, text, Vector2.ZERO)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

static func header(parent: Control, item: String, close: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Header"
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	var title := UiStyle.make_label(row, "", Vector2.ZERO)
	title.name = "Title"
	title.label_settings.font_size = 14
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var dismiss := button(row, Vector2(24, 24), close)
	dismiss.name = "Close"
	dismiss.icon = UiStyle.make_pixel_texture(CROSS, UiStyle.LIGHT, 2)
	dismiss.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	set_title(row, item)
	return row

static func set_title(row: HBoxContainer, item: String) -> void:
	if item != "":
		row.get_node("Icon").texture = Database.get_item_icon(item)
		row.get_node("Title").text = UiStyle.item_title(item)

static func limits(summary: String) -> String:
	return GameManager.settings.menu_text(summary.replace(" types", " видов").replace(" items", " шт.").replace(" disks", " дисков"), summary)

static func network_storage(data: DataNetwork) -> String:
	if not data or not data.is_online:
		return GameManager.settings.menu_text("Сеть отключена", "Network offline")
	return limits(data.get_summary().trim_prefix("Storage: "))

static func item_title(item: String) -> String:
	var base: String = GameManager.disks.get_base(item) if GameManager.disks.is_disk(item) else item
	return UiStyle.item_title(base) + item.trim_prefix(base)

static func disk_info(item: String) -> String:
	var cell: StorageCell = GameManager.disks.get_cell(item)
	if not cell:
		return limits(GameManager.disks.get_info(item))
	var lines := PackedStringArray([limits(cell.get_limits_text())])
	if not cell.filter.is_empty():
		var names := PackedStringArray()
		for entry: String in cell.filter:
			names.append(item_title(entry))
		lines.append(GameManager.settings.menu_text("Фильтр: ", "Filter: ") + ", ".join(names))
	for entry: String in cell.contents:
		lines.append("%s × %d" % [item_title(entry), cell.contents[entry]])
	return "\n".join(lines)
