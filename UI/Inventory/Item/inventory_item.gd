class_name InventorySlot
extends PanelContainer

@onready var icon: TextureRect = get_node("Content/Icon")
@onready var amount_label: Label = get_node("Content/Amount")
var accepted := false

var item_name: String = ""
var amount: int = 0
var slot_index: int = -1
var is_hovered: bool = false
var is_selected: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amount_label.texture_filter = UiText.FILTER
	amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_style()

func set_accepted(value: bool) -> void:
	if accepted != value:
		accepted = value
		_update_style()

func set_layout(compact: bool, _centered: bool) -> void:
	var radius := 12 if compact else 16
	icon.offset_left = -radius
	icon.offset_right = radius
	icon.offset_top = -radius
	icon.offset_bottom = radius
	amount_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	amount_label.offset_left = 2
	amount_label.offset_top = 2
	amount_label.offset_right = -3 if compact else -4
	amount_label.offset_bottom = -2 if compact else -3
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

func get_item_name() -> String:
	return item_name

func set_slot(new_item: String, new_amount: int, animate: bool = true) -> void:
	var changed: bool = item_name != new_item or amount != new_amount
	var new_stack: bool = item_name == "" and new_item != ""
	item_name = new_item
	amount = new_amount
	icon.texture = Database.get_item_icon(item_name) if item_name != "" else null
	icon.visible = item_name != ""
	amount_label.text = str(amount) if item_name != "" else ""
	amount_label.offset_left = 2
	amount_label.offset_top = 2
	amount_label.offset_right = -3 if custom_minimum_size.x <= 38 else -4
	amount_label.offset_bottom = -2 if custom_minimum_size.x <= 38 else -3
	if animate and changed and item_name != "" and is_inside_tree():
		if new_stack:
			UiJuice.press(icon)
		else:
			amount_label.pivot_offset = amount_label.size / 2.0
			amount_label.scale = Vector2(0.78, 0.78)
			var tween: Tween = amount_label.create_tween()
			tween.tween_property(amount_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_update_style()

func set_hovered(value: bool) -> void:
	if value != is_hovered:
		is_hovered = value
		_update_style()

func set_selected(value: bool) -> void:
	if value != is_selected:
		is_selected = value
		_update_style()

func _update_style() -> void:
	var background := UiStyle.NAVY_0 if item_name != "" else UiStyle.SOFT_SECTION
	if is_selected or is_hovered:
		background = UiStyle.NAVY_3
	elif accepted:
		background = Color("252f49")
	add_theme_stylebox_override("panel", UiStyle.soft_style(background, 3, UiStyle.DIVIDER, 1))
