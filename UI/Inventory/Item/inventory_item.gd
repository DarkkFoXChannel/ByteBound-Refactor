extends HBoxContainer

@onready var icon: TextureRect = get_node("VBoxContainerIcon/Icon")
@onready var amount: Label = get_node("VBoxContainerAmount/Amount")

func _ready() -> void:
	pass 

func _process(_delta: float) -> void:
	pass

func set_item(item_name: String, item_amount: int) -> void:
	var item_icon_path = Database.items[item_name]["Icon_Path"]

	icon.texture = load(item_icon_path)
	amount.text = str(item_amount)

	print(icon)
	print(amount)
