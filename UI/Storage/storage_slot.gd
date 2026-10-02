extends PanelContainer

signal pressed(item: String)

@onready var button: Button = get_node("Button")
@onready var icon: TextureRect = get_node("MarginContainer/HBoxContainer/Icon")
@onready var amount_label: Label = get_node("MarginContainer/HBoxContainer/Amount")

var item: String = ""

func setup(new_item: String, amount: int) -> void:
	item = new_item
	icon.texture = Database.get_item_icon(item)
	set_amount(amount)
	button.pressed.connect(func() -> void: pressed.emit(item))
	# Новая ячейка проявляется, а не выскакивает
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0 if amount > 0 else 0.45, 0.15)

# Закончившийся предмет остаётся на месте бледным нулём, чтобы ячейки не прыгали
func set_amount(amount: int) -> void:
	amount_label.text = str(amount)
	modulate.a = 1.0 if amount > 0 else 0.45
