extends Node

@export var max_item_types: int = 8
@export var default_stacksize: int = 100

var is_inventory_full: bool

var inventory_list: Dictionary[String, int] = {}

func _ready() -> void:
	EventBus.add_item_to_inventory.connect(_on_add_item_to_inventory)
	EventBus.remove_item_from_inventory.connect(_on_remove_item_from_inventory)
	_check_limit_reaching()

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
	var current_items_amount: int = 0
	var item_amount_overflow: int = 0

	for amount in inventory_list.values():
		current_items_amount += amount
		if amount > default_stacksize:
			item_amount_overflow += int((amount - 1) / default_stacksize)

	var current_types_amount: int = inventory_list.size() + item_amount_overflow
	if current_types_amount >= max_item_types || current_items_amount >= max_item_types * default_stacksize:
		is_inventory_full = true
	else: is_inventory_full = false
	EventBus.update_inventory_fullness.emit(current_items_amount, current_types_amount, default_stacksize, max_item_types)
