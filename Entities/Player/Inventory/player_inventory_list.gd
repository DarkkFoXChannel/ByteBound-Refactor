extends Node

@export var max_item_types: int = 8
@export var default_stacksize: int = 100

var inventory_list: Dictionary[String, int] = {}

func _ready() -> void:
	EventBus.add_item_to_inventory.connect(_on_add_item_to_inventory)
	EventBus.remove_item_from_inventory.connect(_on_remove_item_from_inventory)

func _on_add_item_to_inventory(item: String, amount: int):
	if inventory_list.has(item):
		inventory_list[item] += amount
		EventBus.add_item_to_existing_slot.emit(item, amount)
	else:
		inventory_list[item] = amount
		EventBus.add_item_to_new_slot.emit(item, amount)
	_check_limit_reaching()

func _on_remove_item_from_inventory(item: String, amount: int):
	if inventory_list.has(item):
		inventory_list[item] -= amount
		EventBus.remove_item_from_existing_slot.emit(item, amount)
		if inventory_list[item] <= 0:
			inventory_list.erase(item)
	else:
		return
	_check_limit_reaching()
	

func _check_limit_reaching() -> void:
	var total_amount: int = 0
	for amount in inventory_list.values():
		total_amount += amount
	
	var total_types: int = inventory_list.size()
	EventBus.update_inventory_fullness.emit(total_amount, total_types, default_stacksize, max_item_types)
	
