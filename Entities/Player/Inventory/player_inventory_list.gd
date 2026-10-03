extends Node

@export var max_item_types: int = 4
@export var default_stacksize: int = 100

var is_types_full: bool
var is_amount_full: bool

var inventory_list: Dictionary[String, int] = {}
# Всё, что игрок хоть раз получал. Рецепт виден, когда открыты все его ингредиенты
var discovered_items: Dictionary[String, bool] = {}

func _ready() -> void:
	EventBus.add_item_to_inventory.connect(_on_add_item_to_inventory)
	EventBus.remove_item_from_inventory.connect(_on_remove_item_from_inventory)
	EventBus.request_limits_labels_info.connect(_on_request_limits_labels_info)

func _on_add_item_to_inventory(item: String, amount: int):
	# Пустой диск без фильтра ложится в стопку обычных
	item = GameManager.disks.normalize(item)
	discovered_items[item] = true
	if inventory_list.has(item):
		inventory_list[item] += amount
		EventBus.add_item_to_existing_slot.emit(item, amount)
	else:
		inventory_list[item] = amount
		EventBus.add_item_to_new_slot.emit(item, amount)
	_check_limit_reaching()
	EventBus.inventory_changed.emit()

func _on_remove_item_from_inventory(item: String, amount: int):
	if inventory_list.has(item):
		inventory_list[item] -= amount
		EventBus.remove_item_from_existing_slot.emit(item, amount)
		if inventory_list[item] <= 0:
			inventory_list.erase(item)
	else:
		return
	_check_limit_reaching()
	EventBus.inventory_changed.emit()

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

func get_amount(item: String) -> int:
	return inventory_list.get(item, 0)

func get_capacity() -> int:
	return max_item_types * default_stacksize

func get_total_amount() -> int:
	var total: int = 0
	for amount in inventory_list.values():
		total += amount
	return total

# Сколько штук предмета ещё влезет с учётом лимита типов и общего объёма
func get_free_space(item: String) -> int:
	if not inventory_list.has(item) and inventory_list.size() >= max_item_types:
		return 0
	return maxi(get_capacity() - get_total_amount(), 0)

func has_items(items: Dictionary, multiplier: int = 1) -> bool:
	for item in items:
		if get_amount(item) < items[item] * multiplier:
			return false
	return true

# Влезет ли результат, если сначала забрать removed, а потом добавить added
func can_exchange(removed: Dictionary, added: Dictionary) -> bool:
	var result: Dictionary = inventory_list.duplicate()
	for item in removed:
		result[item] = result.get(item, 0) - removed[item]
		if result[item] < 0:
			return false
		if result[item] == 0:
			result.erase(item)
	for item in added:
		if added[item] > 0:
			result[item] = result.get(item, 0) + added[item]

	var total: int = 0
	for amount in result.values():
		total += amount
	return result.size() <= max_item_types and total <= get_capacity()
