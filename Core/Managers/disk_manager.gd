extends Node

# Диски сети (Data Disk, Data Tape). Предметы на диске — записи в его памяти, поэтому диск
# носят вместе с содержимым. Инвентарь и ящики считают только «предмет → штук», так что диск
# со своим содержимым или фильтром становится отдельным предметом: «Data Disk 1K #3».
# Он заводится в Database.items копией обычного диска (иконка, тип, описание те же),
# а его ячейка (StorageCell) живёт здесь и сохраняется вместе с миром.
# Новые диски из крафта одинаковые и складываются в стопку. Отдельным диск становится в накопителе
# или на верстаке, а пустой и без фильтра в инвентаре снова превращается в обычный

const TYPE: String = "Disk"

# Ячейки отдельных дисков по имени предмета
var cells: Dictionary[String, StorageCell] = {}
var next_id: int = 1

func is_disk(item: String) -> bool:
	return Database.items.has(item) and Database.items[item]["Type"] == TYPE

# Обычный диск, из которого сделан этот («Data Disk 1K #3» → «Data Disk 1K»)
func get_base(item: String) -> String:
	return Database.items[item].get("Disk_Base", item)

func get_cell(item: String) -> StorageCell:
	return cells.get(item)

# Диск, на котором лежат предметы. Такой нельзя положить в склад сети (как в AE2)
func has_items(item: String) -> bool:
	var cell: StorageCell = cells.get(item)
	return cell != null and not cell.contents.is_empty()

# Отдельный диск со своей ячейкой. Уже отдельный остаётся собой
func make_unique(item: String) -> String:
	if cells.has(item):
		return item
	var base: String = get_base(item)
	var unique: String = "%s #%d" % [base, next_id]
	next_id += 1
	_register(unique, base, StorageCell.new(Database.items[base]["Disk_Types"], Database.items[base]["Disk_Items"]))
	return unique

# Пустой диск без фильтра — снова обычный. Запись в Database остаётся: на старое имя
# ещё может ссылаться окно, которое не успело обновиться
func normalize(item: String) -> String:
	if not is_disk(item) or get_base(item) == item:
		return item
	var cell: StorageCell = cells.get(item)
	if cell and not cell.is_blank():
		return item
	cells.erase(item)
	return get_base(item)

func _register(unique: String, base: String, cell: StorageCell) -> void:
	var data: Dictionary = Database.items[base].duplicate()
	data["Disk_Base"] = base
	data["Stacksize"] = 1
	Database.items[unique] = data
	cells[unique] = cell

# Строки для подсказки: заполнение, фильтр, содержимое
func get_info(item: String) -> String:
	var base: String = get_base(item)
	var cell: StorageCell = cells.get(item)
	if cell == null:
		return "0 / %d types   0 / %d items" % [Database.items[base]["Disk_Types"], Database.items[base]["Disk_Items"]]
	var lines: PackedStringArray = [cell.get_limits_text()]
	if not cell.filter.is_empty():
		lines.append("Filter: " + ", ".join(cell.filter))
	for stored in cell.contents:
		lines.append("%s %d" % [stored, cell.contents[stored]])
	return "\n".join(lines)

# Новый мир или загрузка: отдельные диски прошлого мира больше не нужны
func clear() -> void:
	cells.clear()
	next_id = 1

func get_save_data() -> Dictionary:
	var disks: Dictionary = {}
	for unique in cells:
		var data: Dictionary = cells[unique].get_save_data()
		data["Base"] = get_base(unique)
		disks[unique] = data
	return {Next_Id = next_id, Disks = disks}

# Загружается раньше мира, построек и инвентаря: они ищут предметы по имени в Database
func load_save_data(data: Dictionary) -> void:
	clear()
	next_id = data.get("Next_Id", 1)
	var disks: Dictionary = data.get("Disks", {})
	for unique in disks:
		var base: String = disks[unique].get("Base", "")
		# Вид диска могли убрать из Database
		if not Database.items.has(base):
			continue
		var cell: StorageCell = StorageCell.new(Database.items[base]["Disk_Types"], Database.items[base]["Disk_Items"])
		cell.load_save_data(disks[unique])
		_register(unique, base, cell)
