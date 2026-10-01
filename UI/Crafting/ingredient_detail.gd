extends HBoxContainer

@onready var icon: TextureRect = get_node("MarginContainer2/HBoxContainer/Icon")
@onready var name_label: Label = get_node("MarginContainer2/HBoxContainer/MarginContainer/VBoxContainer/Name")
@onready var amount_label: Label = get_node("MarginContainer2/HBoxContainer/MarginContainer/VBoxContainer/Amount")

# have/need, красным — если не хватает
func set_ingredient(item: String, have: int, need: int) -> void:
	icon.texture = Database.get_item_icon(item)
	name_label.text = item
	amount_label.text = "%d/%d" % [have, need]
	amount_label.modulate = Color.WHITE if have >= need else GameManager.TEXT_BAD
