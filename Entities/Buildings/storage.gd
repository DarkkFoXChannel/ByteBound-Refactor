class_name Storage
extends Building

# Ящик. Лимиты как у инвентаря игрока: сколько разных предметов и сколько всего штук.
# Каждый ящик и склад хранит собственный запас.
@export var max_types: int = 8:
	set(value):
		max_types = value
		storage_cell.max_types = value
@export var capacity: int = 800:
	set(value):
		capacity = value
		storage_cell.capacity = value

var storage_cell: StorageCell = StorageCell.new(max_types, capacity)

func interact() -> void:
	EventBus.storage_opened.emit(self)

func can_interact() -> bool:
	return true

func get_contents() -> Dictionary:
	return storage_cell.contents.duplicate()

func get_storage_cells() -> Array[StorageCell]:
	return [storage_cell]

# Для окна хранилища (так же устроены терминал сети и накопитель)
func get_items() -> Dictionary:
	return storage_cell.contents

func get_total_amount() -> int:
	return storage_cell.get_total_amount()

func get_free_space(item: String) -> int:
	return storage_cell.get_free_space(item)

func add(item: String, amount: int) -> void:
	storage_cell.add(item, amount)

func remove(item: String, amount: int) -> void:
	storage_cell.remove(item, amount)

func accepts_items_from(_direction: Vector2i) -> bool:
	return true

func get_extractable(item: String) -> int:
	return storage_cell.contents.get(item, 0)

func extract_item(item: String, amount: int) -> int:
	var taken: int = mini(amount, storage_cell.contents.get(item, 0))
	if taken > 0:
		remove(item, taken)
	return taken

func insert_item(item: String, amount: int) -> int:
	var stored: int = mini(amount, get_free_space(item))
	if stored > 0:
		add(item, stored)
	return stored

func get_takeable_items() -> Array[String]:
	var result: Array[String] = []
	result.assign(storage_cell.contents.keys())
	return result

func get_insert_space(item: String) -> int:
	return get_free_space(item)

func get_stock(item: String) -> int:
	return storage_cell.contents.get(item, 0)

func get_limits_text() -> String:
	return storage_cell.get_limits_text()

func get_info() -> String:
	return item_name + "\n" + get_limits_text()

func get_save_data() -> Dictionary:
	return {Contents = storage_cell.contents}

func load_save_data(data: Dictionary) -> void:
	storage_cell.contents.assign(Database.known_items(data.get("Contents", {})))
