extends Node

@export var max_item_types: int = 4
@export var default_stacksize: int = 100

var is_types_full: bool
var is_amount_full: bool

var inventory_list: Dictionary[String, int] = {}

func _ready() -> void:
	EventBus.add_item_to_inventory.connect(_on_add_item_to_inventory)
	EventBus.remove_item_from_inventory.connect(_on_remove_item_from_inventory)
	EventBus.request_limits_labels_info.connect(_on_request_limits_labels_info)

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
	var current_types_amount: int = inventory_list.size()
	is_types_full = false
	var current_items_amount: int = 0
	is_amount_full = false

	if current_types_amount >= max_item_types:
		is_types_full = true

	for amount in inventory_list.values():
		current_items_amount += amount
		if current_items_amount >= max_item_types * default_stacksize:
			is_amount_full = true
	
	EventBus.update_limits_data_label.emit(current_items_amount, current_types_amount, default_stacksize, max_item_types)

func _on_request_limits_labels_info() -> void:
	_check_limit_reaching()