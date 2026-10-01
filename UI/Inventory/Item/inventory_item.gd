extends HBoxContainer

@onready var icon: TextureRect = get_node("VBoxContainerIcon/Icon")
@onready var placeholder_icon_path: String = "res://icon.svg"
@onready var amount_label: Label = get_node("VBoxContainerAmount/Amount")

@export var amount: int:
	get:
		return int(amount_label.text)

func set_item(item_name: String, item_amount: int) -> void:
	var item_icon_path: String = Database.items[item_name]["Icon_Path"]
	if item_icon_path:
		icon.texture = load(item_icon_path)
	else: icon.texture = load(placeholder_icon_path)
	amount_label.text = str(item_amount)

func add_item(added_amount: int) -> void:
	var current_amount: int = int(amount_label.text)
	amount_label.text = str(current_amount + added_amount)

func remove_item(removed_amount: int) -> void:
	var current_amount: int = int(amount_label.text)
	amount_label.text = str(current_amount - removed_amount)
	if amount <= 0:
		# Убрать из списка сразу: если предмет вернётся в этом же кадре,
		# новый слот должен получить то же имя
		get_parent().remove_child(self)
		queue_free()

