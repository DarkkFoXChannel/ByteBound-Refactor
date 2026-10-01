class_name Storage
extends Building

# Лимиты как у инвентаря игрока: сколько разных предметов и сколько всего штук
@export var max_types: int = 8
@export var capacity: int = 800

var contents: Dictionary[String, int] = {}

func interact() -> void:
	EventBus.storage_opened.emit(self)

func get_contents() -> Dictionary:
	return contents.duplicate()

# Для окна хранилища (так же устроен терминал сети)
func get_items() -> Dictionary:
	return contents

func get_total_amount() -> int:
	var total: int = 0
	for amount in contents.values():
		total += amount
	return total

func get_free_space(item: String) -> int:
	if not contents.has(item) and contents.size() >= max_types:
		return 0
	return maxi(capacity - get_total_amount(), 0)

func add(item: String, amount: int) -> void:
	contents[item] = contents.get(item, 0) + amount
	GameManager.discover(item)

func remove(item: String, amount: int) -> void:
	contents[item] -= amount
	if contents[item] <= 0:
		contents.erase(item)

func get_extractable(item: String) -> int:
	return contents.get(item, 0)

func extract_item(item: String, amount: int) -> int:
	var taken: int = mini(amount, contents.get(item, 0))
	if taken > 0:
		remove(item, taken)
	return taken

func insert_item(item: String, amount: int) -> int:
	var stored: int = mini(amount, get_free_space(item))
	if stored > 0:
		add(item, stored)
	return stored

func get_limits_text() -> String:
	return "%d/%d types   %d/%d items" % [contents.size(), max_types, get_total_amount(), capacity]

func get_info() -> String:
	var text: String = item_name + "\n" + get_limits_text()
	if is_data_online():
		text += "\nPart of the data network"
	return text

func get_save_data() -> Dictionary:
	return {Contents = contents}

func load_save_data(data: Dictionary) -> void:
	contents.assign(data.get("Contents", {}))
