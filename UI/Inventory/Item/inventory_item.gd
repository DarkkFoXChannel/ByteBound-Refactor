class_name InventorySlot
extends PanelContainer

@onready var icon: TextureRect = get_node("Content/Icon")
@onready var amount_label: Label = get_node("Content/Amount")

var item_name: String = ""
var amount: int = 0
var slot_index: int = -1
var is_hovered: bool = false
var is_selected: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_style()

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
	if animate and changed and item_name != "" and is_inside_tree():
		if new_stack:
			UiJuice.press(self)
		else:
			amount_label.pivot_offset = amount_label.size / 2.0
			amount_label.scale = Vector2(0.78, 0.78)
			var tween: Tween = amount_label.create_tween()
			tween.tween_property(amount_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_update_style()

func set_hovered(value: bool) -> void:
	if value != is_hovered:
		is_hovered = value
		UiJuice.hover(self, value)
		_update_style()

func set_selected(value: bool) -> void:
	if value != is_selected:
		is_selected = value
		_update_style()

func _update_style() -> void:
	var background: Color = UiStyle.NAVY_0 if item_name != "" else Color(UiStyle.NAVY_0, 0.55)
	var border: Color = UiStyle.ORANGE if is_selected else UiStyle.STEEL if is_hovered else UiStyle.DIVIDER
	var style: StyleBoxFlat = UiStyle.panel_style(background, border)
	style.set_border_width_all(2 if is_selected or is_hovered else 1)
	style.set_corner_radius_all(2)
	add_theme_stylebox_override("panel", style)
