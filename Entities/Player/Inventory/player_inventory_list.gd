extends Node

const COLUMNS := 6
const ROWS := 3
const SLOT_COUNT := COLUMNS * ROWS
var max_item_types: int = SLOT_COUNT
@export var default_stacksize: int = 100

# Отдельные ячейки задают раскладку; сводный словарь оставлен для систем игры и старых сохранений.
var inventory_slots: Array[Dictionary] = []
var inventory_list: Dictionary[String, int] = {}
var preferred_remove_slot: int = -1
var preferred_add_slot: int = -1
# Всё, что игрок хоть раз получал. Рецепт виден, когда открыты все его ингредиенты.
var discovered_items: Dictionary[String, bool] = {}

func _ready() -> void:
	_ensure_slot_count()
	EventBus.add_item_to_inventory.connect(_on_add_item_to_inventory)
	EventBus.remove_item_from_inventory.connect(_on_remove_item_from_inventory)

func _on_add_item_to_inventory(item: String, amount: int) -> void:
	item = GameManager.disks.normalize(item)
	if amount <= 0:
		return
	_ensure_slot_count()
	var added: int = mini(amount, get_free_space(item))
	if added <= 0:
		return
	discovered_items[item] = true
	_add_to_slots(inventory_slots, item, added, preferred_add_slot)
	preferred_add_slot = -1
	_rebuild_inventory_list()
	EventBus.inventory_changed.emit()

func _on_remove_item_from_inventory(item: String, amount: int) -> void:
	if amount <= 0 or not inventory_list.has(item):
		return
	if preferred_remove_slot >= 0:
		var preferred: int = preferred_remove_slot
		preferred_remove_slot = -1
		if preferred < inventory_slots.size() and inventory_slots[preferred]["Item"] == item:
			take_from_slot(preferred, amount)
			return
	_remove_from_slots(inventory_slots, item, amount)
	_rebuild_inventory_list()
	EventBus.inventory_changed.emit()

func get_amount(item: String) -> int:
	return inventory_list.get(item, 0)

func get_capacity() -> int:
	return max_item_types * default_stacksize

func get_total_amount() -> int:
	var total: int = 0
	for amount in inventory_list.values():
		total += amount
	return total

# Всегда возвращает все ячейки по порядку, включая пустые.
func get_slots() -> Array[Dictionary]:
	_ensure_slot_count()
	var result: Array[Dictionary] = []
	for slot in inventory_slots:
		result.append(slot.duplicate())
	return result

func get_occupied_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot in get_slots():
		if slot["Item"] != "":
			result.append(slot)
	return result

func get_slot_save_data() -> Array[Dictionary]:
	return get_slots()

# Раскладки на 8 и 16 мест дополняются пустыми ячейками без уплотнения.
func load_slot_save_data(saved_slots: Array) -> Dictionary:
	preferred_add_slot = -1
	preferred_remove_slot = -1
	_ensure_slot_count()
	for index in inventory_slots.size():
		inventory_slots[index] = _empty_slot()
	var overflow: Dictionary = {}
	for index in saved_slots.size():
		var saved: Variant = saved_slots[index]
		if not saved is Dictionary:
			continue
		var item: String = String(saved.get("Item", ""))
		var amount: int = maxi(int(saved.get("Amount", 0)), 0)
		if item == "" or amount == 0:
			continue
		item = Database.get_current_name(item)
		item = GameManager.disks.normalize(item)
		if not Database.items.has(item):
			continue
		var stacksize: int = _get_stacksize(item)
		var accepted: int = mini(amount, stacksize)
		if index < inventory_slots.size():
			inventory_slots[index] = {Item = item, Amount = accepted}
		else:
			accepted = 0
		if amount > accepted:
			overflow[item] = overflow.get(item, 0) + amount - accepted
	_rebuild_inventory_list()
	EventBus.inventory_changed.emit()
	return overflow

func space_in_slot(index: int, item: String) -> int:
	if index < 0 or index >= inventory_slots.size():
		return 0
	var slot: Dictionary = inventory_slots[index]
	return _get_stacksize(item) - int(slot.Amount) if slot.Item in ["", item] else 0

func split_slot(index: int) -> int:
	if index < 0 or index >= inventory_slots.size() or inventory_slots[index].Amount < 2:
		return -1
	for target in inventory_slots.size():
		if inventory_slots[target].Item == "":
			move_stack(index, target, ceili(inventory_slots[index].Amount / 2.0))
			return target
	return -1

# По явной команде заполняем ранние стопки из более поздних. Остальные места сохраняются.
func merge_stacks() -> void:
	var changed := false
	for first in inventory_slots.size():
		var item: String = inventory_slots[first].Item
		if item == "":
			continue
		for second in range(inventory_slots.size() - 1, first, -1):
			var source: Dictionary = inventory_slots[second]
			if source.Item != item:
				continue
			var moved := mini(source.Amount, space_in_slot(first, item))
			if moved == 0:
				break
			changed = true
			inventory_slots[first].Amount += moved
			source.Amount -= moved
			if source.Amount == 0:
				inventory_slots[second] = _empty_slot()
	if changed:
		EventBus.inventory_changed.emit()

func move_stack(first: int, second: int, amount: int) -> bool:
	_ensure_slot_count()
	if first < 0 or second < 0 or first >= inventory_slots.size() or second >= inventory_slots.size() or first == second:
		return false
	var first_slot: Dictionary = inventory_slots[first]
	var second_slot: Dictionary = inventory_slots[second]
	if first_slot.Item == "" or amount <= 0:
		return false
	if second_slot.Item in ["", first_slot.Item]:
		var moved: int = mini(mini(amount, first_slot.Amount), space_in_slot(second, first_slot.Item))
		if moved <= 0:
			return false
		second_slot.Item = first_slot.Item
		second_slot.Amount += moved
		first_slot.Amount -= moved
		if first_slot.Amount == 0:
			inventory_slots[first] = _empty_slot()
	elif amount >= first_slot.Amount:
		inventory_slots[first] = second_slot
		inventory_slots[second] = first_slot
	else:
		return false
	EventBus.inventory_changed.emit()
	return true

func take_from_slot(index: int, amount: int) -> int:
	_ensure_slot_count()
	if index < 0 or index >= inventory_slots.size() or amount <= 0:
		return 0
	var slot: Dictionary = inventory_slots[index]
	if slot["Item"] == "":
		return 0
	var removed: int = mini(amount, int(slot["Amount"]))
	slot["Amount"] = int(slot["Amount"]) - removed
	if slot["Amount"] <= 0:
		inventory_slots[index] = _empty_slot()
	_rebuild_inventory_list()
	EventBus.inventory_changed.emit()
	return removed

func prefer_next_removal_from_slot(index: int) -> void:
	preferred_remove_slot = index

# Свободное место складывает остатки в занятых стеках и вместимость пустых ячеек.
func get_free_space(item: String) -> int:
	_ensure_slot_count()
	var stacksize: int = _get_stacksize(item)
	var space: int = 0
	var empty_slots: int = 0
	for slot in inventory_slots:
		if slot["Item"] == "":
			empty_slots += 1
		elif slot["Item"] == item:
			space += maxi(stacksize - int(slot["Amount"]), 0)
	return space + empty_slots * stacksize

func has_items(items: Dictionary, multiplier: int = 1) -> bool:
	for item in items:
		if get_amount(item) < items[item] * multiplier:
			return false
	return true

# Проверяет итоговую раскладку после списания сырья и выдачи результата.
func can_exchange(removed: Dictionary, added: Dictionary) -> bool:
	# Две половинки занимают две ячейки, даже когда в сумме помещаются в одну.
	var result: Array[Dictionary] = get_slots()
	for item in removed:
		if _remove_from_slots(result, item, removed[item]) < removed[item]:
			return false
	for item in added:
		if _add_to_slots(result, item, added[item]) > 0:
			return false
	return true

func _add_to_slots(layout: Array[Dictionary], item: String, amount: int, preferred: int = -1) -> int:
	var left: int = amount
	var stacksize: int = _get_stacksize(item)
	if preferred >= 0 and preferred < layout.size() and layout[preferred].Item in ["", item]:
		var moved: int = mini(left, stacksize - int(layout[preferred].Amount))
		layout[preferred].Item = item
		layout[preferred].Amount += moved
		left -= moved
	for slot in layout:
		if left <= 0:
			break
		if slot["Item"] == item and int(slot["Amount"]) < stacksize:
			var added: int = mini(left, stacksize - int(slot["Amount"]))
			slot["Amount"] = int(slot["Amount"]) + added
			left -= added
	for slot in layout:
		if left <= 0:
			break
		if slot["Item"] == "":
			var added: int = mini(left, stacksize)
			slot["Item"] = item
			slot["Amount"] = added
			left -= added
	return left

func _remove_from_slots(layout: Array[Dictionary], item: String, amount: int) -> int:
	var left: int = amount
	var removed: int = 0
	for index in layout.size():
		var slot: Dictionary = layout[index]
		if slot["Item"] != item:
			continue
		var taken: int = mini(left, int(slot["Amount"]))
		slot["Amount"] = int(slot["Amount"]) - taken
		left -= taken
		removed += taken
		if slot["Amount"] <= 0:
			layout[index] = _empty_slot()
		if left <= 0:
			break
	return removed

func _rebuild_inventory_list() -> void:
	inventory_list.clear()
	for slot in inventory_slots:
		var item: String = slot["Item"]
		if item != "":
			inventory_list[item] = inventory_list.get(item, 0) + int(slot["Amount"])

func _ensure_slot_count() -> void:
	while inventory_slots.size() < max_item_types:
		inventory_slots.append(_empty_slot())
	while inventory_slots.size() > max_item_types:
		inventory_slots.pop_back()
	_rebuild_inventory_list()

func _empty_slot() -> Dictionary:
	return {Item = "", Amount = 0}

func _get_stacksize(item: String) -> int:
	if Database.items.has(item):
		return maxi(int(Database.items[item].get("Stacksize", default_stacksize)), 1)
	return maxi(default_stacksize, 1)
