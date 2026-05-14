extends CanvasLayer

@onready var inventory: VBoxContainer = %ItemsList
@onready var inventory_item = preload("res://UI/Inventory/Item/inventory_item.tscn")

func _ready() -> void:
	EventBus.add_drop_to_inventory.connect(_on_add_drop_to_inventory) 

func _process(_delta: float) -> void:
	pass

func _on_add_drop_to_inventory(drop, amount):
	prints("Добавлено в инвентарь: ", drop, " в количестве: ", amount)
	
	var item_instance = inventory_item.instantiate()
	inventory.add_child(item_instance)
	item_instance.set_item(drop, amount)
