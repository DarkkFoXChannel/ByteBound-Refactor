class_name StorageCell
extends RefCounted

# Ячейка хранения: лимит типов и штук, содержимое и фильтр. Ячейка — у ящика своя,
# у накопителя — по одной в каждом диске. Склад сети данных — все её ячейки вместе

var max_types: int = 8
var capacity: int = 800
var contents: Dictionary[String, int] = {}
# Пустой фильтр — ячейка берёт что угодно, иначе только эти предметы (настраивается на Disk Workbench)
var filter: Array[String] = []

func _init(types: int = 8, items: int = 800) -> void:
	max_types = types
	capacity = items

func get_total_amount() -> int:
	var total: int = 0
	for amount in contents.values():
		total += amount
	return total

func accepts(item: String) -> bool:
	return filter.is_empty() or filter.has(item)

func get_free_space(item: String) -> int:
	if not accepts(item):
		return 0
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

func is_full() -> bool:
	return get_total_amount() >= capacity

# Ни предметов, ни фильтра — такой диск ничем не отличается от нового
func is_blank() -> bool:
	return contents.is_empty() and filter.is_empty()

func get_limits_text() -> String:
	return "%d / %d types   %d / %d items" % [contents.size(), max_types, get_total_amount(), capacity]

# ---------- несколько ячеек как один склад: сеть данных и накопитель ----------

# Положить сколько влезет. Сначала в ячейки, чей фильтр назначен на этот предмет, потом туда,
# где он уже лежит, и только потом новым типом: в ячейки без фильтра, у которых больше типов.
# Так руда идёт на свою ленту, а ленты (4 типа) не забиваются чем попало, пока есть обычные диски.
# Диск с предметами склад сети не берёт — только пустой (в ящик напрямую положить можно)
static func put_into(cells: Array[StorageCell], item: String, amount: int) -> int:
	if GameManager.disks.has_items(item):
		return 0
	var order: Array[StorageCell] = []
	for cell in cells:
		if cell.filter.has(item):
			order.append(cell)
	for cell in cells:
		if cell.contents.has(item) and not order.has(cell):
			order.append(cell)
	var new_type_cells: Array[StorageCell] = []
	for cell in cells:
		if not order.has(cell):
			new_type_cells.append(cell)
	new_type_cells.sort_custom(func(a: StorageCell, b: StorageCell) -> bool: return a.max_types > b.max_types)
	order.append_array(new_type_cells)
	var left: int = amount
	for cell in order:
		if left <= 0:
			break
		var stored: int = mini(left, cell.get_free_space(item))
		if stored > 0:
			cell.add(item, stored)
			left -= stored
	return amount - left

# Забрать: сначала из ячеек без фильтра, чтобы назначенные ячейки оставались складом этого предмета
static func take_from(cells: Array[StorageCell], item: String, amount: int) -> int:
	var sorted: Array[StorageCell] = cells.duplicate()
	sorted.sort_custom(func(a: StorageCell, b: StorageCell) -> bool: return a.filter.is_empty() and not b.filter.is_empty())
	var left: int = amount
	for cell in sorted:
		var taken: int = mini(left, cell.contents.get(item, 0))
		if taken > 0:
			cell.remove(item, taken)
			left -= taken
	return amount - left

static func count_in(cells: Array[StorageCell], item: String) -> int:
	var amount: int = 0
	for cell in cells:
		amount += cell.contents.get(item, 0)
	return amount

static func free_space_in(cells: Array[StorageCell], item: String) -> int:
	if GameManager.disks.has_items(item):
		return 0
	var space: int = 0
	for cell in cells:
		space += cell.get_free_space(item)
	return space

func get_save_data() -> Dictionary:
	return {Contents = contents, Filter = filter}

func load_save_data(data: Dictionary) -> void:
	contents.assign(Database.known_items(data.get("Contents", {})))
	filter.assign(data.get("Filter", []))
