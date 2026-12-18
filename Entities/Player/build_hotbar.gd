extends RefCounted

signal changed

# Храним только имена построек. Закрытые позиции сохраняют место до открытия этапа.
const SIZE := 9
var _slots: Array = []

func _init() -> void:
	_slots.resize(SIZE)
	_slots.fill("")

func get_item(index: int) -> String:
	if index < 0 or index >= _slots.size():
		return ""
	var item: String = _slots[index]
	return item if _available(item) else ""

func _available(item: String) -> bool:
	return Database.items.get(item, {}).has("Category") and Database.is_item_open(item)

func assign(index: int, item: String) -> bool:
	if index < 0 or index >= _slots.size() or not _available(item):
		return false
	var previous := _slots.find(item)
	if previous == index:
		return true
	if previous >= 0:
		_slots[previous] = _slots[index]
	_slots[index] = item
	changed.emit()
	return true

func clear_slot(index: int) -> void:
	if index >= 0 and index < SIZE and _slots[index] != "":
		_slots[index] = ""
		changed.emit()

func get_save_data() -> Array:
	return _slots.duplicate()

func load_save_data(data: Variant) -> void:
	_slots.fill("")
	if data is Array:
		var seen := {}
		for i in mini(SIZE, data.size()):
			var item: Variant = data[i]
			if not item is String or item == "" or seen.has(item) or not Database.items.get(item, {}).has("Category"):
				continue
			seen[item] = true
			_slots[i] = item
	changed.emit()
