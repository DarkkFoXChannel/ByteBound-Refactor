class_name DiskWorkbench
extends Building

# Верстак дисков: диск вставляется сюда, а не в накопитель, поэтому поток предметов сети
# не забьёт его, пока выставляешь фильтр. Диск с фильтром берёт только эти предметы,
# и сеть кладёт их сначала на него. Предметы для фильтра — из сети верстака и из инвентаря.
# Окно — UI/DiskWorkbench

# Диск на верстаке ("" — нет). Здесь он всегда отдельный: «Data Tape 16K #4»
var disk: String = ""

func interact() -> void:
	EventBus.disk_workbench_opened.emit(self)

func can_interact() -> bool:
	return true

func get_cell() -> StorageCell:
	return GameManager.disks.get_cell(disk) if disk != "" else null

# При разборке диск возвращается в инвентарь
func get_contents() -> Dictionary:
	return {disk: 1} if disk != "" else {}

func get_info() -> String:
	return "%s\n%s" % [item_name, disk if disk != "" else "No disk"]

# Диск из инвентаря на верстак
func insert(item: String) -> void:
	if disk != "" or GameManager.player.inventory.get_amount(item) <= 0:
		return
	EventBus.remove_item_from_inventory.emit(item, 1)
	disk = GameManager.disks.make_unique(item)

# Диск обратно в инвентарь, если там есть место
func take_out() -> bool:
	if disk == "":
		return false
	if GameManager.player.inventory.get_free_space(disk) <= 0:
		GameManager.show_text("Inventory full", global_position, GameManager.TEXT_BAD)
		return false
	EventBus.add_item_to_inventory.emit(disk, 1)
	disk = ""
	return true

# Что можно поставить в фильтр: склад сети, инвентарь и то, что уже лежит на диске
func get_candidates() -> Array[String]:
	var found: Dictionary[String, bool] = {}
	if is_data_online():
		for item in data_network.get_items():
			found[item] = true
	for item in GameManager.player.inventory.inventory_list:
		found[item] = true
	var cell: StorageCell = get_cell()
	if cell:
		for item in cell.contents:
			found[item] = true
	var result: Array[String] = []
	for item in found:
		if not GameManager.disks.is_disk(item) and not (cell and cell.filter.has(item)):
			result.append(item)
	result.sort()
	return result

# Сколько такого предмета видно: в сети и в инвентаре — для подписи под иконкой
func get_available(item: String) -> int:
	var amount: int = GameManager.player.inventory.get_amount(item)
	if is_data_online():
		amount += data_network.get_amount(item)
	return amount

# В фильтре не больше предметов, чем типов у диска
func add_to_filter(item: String) -> void:
	var cell: StorageCell = get_cell()
	if cell and not cell.filter.has(item) and cell.filter.size() < cell.max_types:
		cell.filter.append(item)

func remove_from_filter(item: String) -> void:
	var cell: StorageCell = get_cell()
	if cell:
		cell.filter.erase(item)

# Фильтр = то, что уже лежит на диске
func filter_from_contents() -> void:
	var cell: StorageCell = get_cell()
	if cell:
		cell.filter.clear()
		for item in cell.contents:
			if cell.filter.size() < cell.max_types:
				cell.filter.append(item)

func clear_filter() -> void:
	var cell: StorageCell = get_cell()
	if cell:
		cell.filter.clear()

func get_save_data() -> Dictionary:
	return {Disk = disk}

func load_save_data(data: Dictionary) -> void:
	var saved: String = data.get("Disk", "")
	disk = saved if GameManager.disks.get_cell(saved) else ""
