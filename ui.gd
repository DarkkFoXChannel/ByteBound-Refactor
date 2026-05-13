extends CanvasLayer

@onready var inventory: Control = get_node("Inventory/HBoxContainer")

func _ready() -> void:
	EventBus.add_drop_to_inventory.connect(_on_add_drop_to_inventory) 

func _process(_delta: float) -> void:
	pass

func _on_add_drop_to_inventory(drop, amount):
	prints("Добавлено в инвентарь: ", drop, " в количестве: ", amount)
	match drop:
		"Wood":
			inventory.get_node("WoodCount").text = "Wood: " + str(int(inventory.get_node("WoodCount").text) + amount)
		"Stone":
			inventory.get_node("StoneCount").text = "Stone: " + str(int(inventory.get_node("StoneCount").text) + amount)
		"Coal":
			inventory.get_node("CoalCount").text = "Coal: " + str(int(inventory.get_node("CoalCount").text) + amount)
		"Copper Scrap":
			inventory.get_node("CopperScrapCount").text = "Copper Scrap: " + str(int(inventory.get_node("CopperScrapCount").text) + amount)
		"Tin Scrap":
			inventory.get_node("TinScrapCount").text = "Tin Scrap: " + str(int(inventory.get_node("TinScrapCount").text) + amount)
		"Iron Scrap":
			inventory.get_node("IronScrapCount").text = "Iron Scrap: " + str(int(inventory.get_node("IronScrapCount").text) + amount)
		"Gold Scrap":
			inventory.get_node("GoldScrapCount").text = "Gold Scrap: " + str(int(inventory.get_node("GoldScrapCount").text) + amount)
