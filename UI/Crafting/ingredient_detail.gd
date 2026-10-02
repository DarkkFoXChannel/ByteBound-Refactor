extends HBoxContainer

# Ингредиент в меню крафта. Щелчок — открыть его рецепт (проваливание по цепочке)
signal pressed(item: String)

@onready var background: NinePatchRect = get_node("MarginContainer2/Background")
@onready var icon: TextureRect = get_node("MarginContainer2/HBoxContainer/Icon")
@onready var name_label: Label = get_node("MarginContainer2/HBoxContainer/MarginContainer/VBoxContainer/Name")
@onready var amount_label: Label = get_node("MarginContainer2/HBoxContainer/MarginContainer/VBoxContainer/Amount")

var item: String = ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: background.self_modulate = Color(1.3, 1.3, 1.3))
	mouse_exited.connect(func() -> void: background.self_modulate = Color.WHITE)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(item)
		accept_event()

# have/need: хватает — белым, нет, но сеть скрафтит — жёлтым, нет совсем — красным.
# Неизученный предмет — «???» и тёмный силуэт
func set_ingredient(new_item: String, have: int, need: int, is_craftable: bool = false, is_known: bool = true) -> void:
	item = new_item
	icon.texture = Database.get_item_icon(item)
	icon.self_modulate = Color.WHITE if is_known else Color(0, 0, 0, 0.85)
	name_label.text = item if is_known else "???"
	amount_label.text = "%d/%d" % [have, need]
	if have >= need:
		amount_label.modulate = Color.WHITE
	else:
		amount_label.modulate = GameManager.TEXT_CRAFTABLE if is_craftable else GameManager.TEXT_BAD
		if is_craftable:
			amount_label.text += "  craft"
