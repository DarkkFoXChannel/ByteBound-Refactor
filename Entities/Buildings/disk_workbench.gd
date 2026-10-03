class_name DiskWorkbench
extends Building

# Верстак дисков: диск вставляется сюда, а не в накопитель, поэтому поток предметов сети
# не забьёт его, пока выставляешь фильтр. Диск с фильтром берёт только эти предметы,
# и сеть кладёт их сначала на него. Предметы для фильтра — из сети верстака и из инвентаря.
# Как IO Port в AE2 верстак переливает: выгрузка — всё с диска в сеть (на её диски),
# загрузка — из сети на диск всё, что проходит фильтр (без фильтра — что угодно).
# Так предметы переезжают с диска на диск. Для окна хранилища диск на верстаке выглядит
# как ящик (get_items, get_free_space, add, remove): инвентарь и диск обмениваются щелчками
# и перетаскиванием, как с ящиком. Окно — UI/DiskWorkbench

enum Transfer { OFF, UNLOAD, LOAD }

# Штук в секунду: лента 16K выгружается за полминуты, диск 1K — за пару секунд
const TRANSFER_RATE: float = 512.0

# Диск на верстаке ("" — нет). Здесь он всегда отдельный: «Data Tape 16K #4»
var disk: String = ""
var transfer: Transfer = Transfer.OFF
# Сколько штук можно перенести прямо сейчас (копится со временем, не больше чем за секунду)
var transfer_budget: float = 0.0
# Как идёт перенос — для окна и подсказки ("" — не было)
var transfer_status: String = ""

func _physics_process(delta: float) -> void:
	if transfer == Transfer.OFF:
		return
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell == null:
		stop_transfer()
		return
	if not is_data_online():
		transfer_status = "No network"
		return
	transfer_budget = minf(transfer_budget + TRANSFER_RATE * delta, TRANSFER_RATE)
	var budget: int = floori(transfer_budget)
	if budget <= 0:
		return
	var moved: int = _unload(disk_cell, budget) if transfer == Transfer.UNLOAD else _load(disk_cell, budget)
	transfer_budget -= moved
	if transfer == Transfer.UNLOAD:
		if disk_cell.contents.is_empty():
			transfer = Transfer.OFF
			transfer_status = "Unloaded"
		else:
			transfer_status = "Unloading to the network" if moved > 0 else "Waiting: network full"
	else:
		if disk_cell.is_full():
			transfer = Transfer.OFF
			transfer_status = "Disk full"
		else:
			transfer_status = "Loading from the network" if moved > 0 else "Waiting: nothing to load"

# Всё с диска — в сеть, сколько она примет
func _unload(disk_cell: StorageCell, budget: int) -> int:
	var moved: int = 0
	for item in disk_cell.contents.keys():
		var stored: int = data_network.put(item, mini(budget - moved, disk_cell.contents[item]))
		if stored > 0:
			disk_cell.remove(item, stored)
			moved += stored
		if moved >= budget:
			break
	return moved

# Из сети — на диск: по фильтру, а без фильтра сначала то, чего в сети больше всего
func _load(disk_cell: StorageCell, budget: int) -> int:
	var items: Dictionary = data_network.get_items()
	var wanted: Array = disk_cell.filter.duplicate() if not disk_cell.filter.is_empty() else items.keys()
	wanted.sort_custom(func(a: String, b: String) -> bool: return items.get(a, 0) > items.get(b, 0))
	var moved: int = 0
	for item in wanted:
		if GameManager.disks.is_disk(item):
			continue
		var amount: int = mini(mini(budget - moved, items.get(item, 0)), disk_cell.get_free_space(item))
		if amount <= 0:
			continue
		var taken: int = data_network.take(item, amount)
		disk_cell.add(item, taken)
		moved += taken
		if moved >= budget:
			break
	return moved

# Кнопка режима: та же кнопка второй раз останавливает
func toggle_transfer(mode: Transfer) -> void:
	if disk == "":
		return
	if transfer == mode:
		stop_transfer()
		return
	transfer = mode
	transfer_budget = 0.0
	transfer_status = "Unloading to the network" if mode == Transfer.UNLOAD else "Loading from the network"

func stop_transfer() -> void:
	transfer = Transfer.OFF
	transfer_status = ""

# ---------- диск как хранилище для окна и переноса мышью ----------

func get_items() -> Dictionary:
	var disk_cell: StorageCell = get_disk_cell()
	return disk_cell.contents if disk_cell else {}

# Диск берёт только то, что проходит фильтр. Диски на диск не кладутся
func get_free_space(item: String) -> int:
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell == null or GameManager.disks.is_disk(item):
		return 0
	return disk_cell.get_free_space(item)

func add(item: String, amount: int) -> void:
	get_disk_cell().add(item, amount)

func remove(item: String, amount: int) -> void:
	get_disk_cell().remove(item, amount)

# Из инвентаря на диск. amount -1 — всё. Возвращает, сколько переложено
func deposit(item: String, amount: int = -1) -> int:
	var disk_cell: StorageCell = get_disk_cell()
	var have: int = GameManager.player.inventory.get_amount(item)
	if disk_cell == null or have <= 0:
		return 0
	var moved: int = mini(have if amount < 0 else mini(amount, have), get_free_space(item))
	if moved <= 0:
		var reason: String = "Not in the disk filter" if not disk_cell.accepts(item) else "No space on the disk"
		GameManager.show_text(reason, global_position, GameManager.TEXT_BAD)
		return 0
	add(item, moved)
	EventBus.remove_item_from_inventory.emit(item, moved)
	return moved

# С диска в инвентарь, сколько влезет. amount -1 — всё
func withdraw(item: String, amount: int = -1) -> int:
	var stored: int = get_items().get(item, 0)
	if stored <= 0:
		return 0
	var moved: int = mini(stored if amount < 0 else mini(amount, stored), GameManager.player.inventory.get_free_space(item))
	if moved <= 0:
		GameManager.show_text("Inventory full", GameManager.player.global_position, GameManager.TEXT_BAD)
		return 0
	remove(item, moved)
	EventBus.add_item_to_inventory.emit(item, moved)
	return moved

func interact() -> void:
	EventBus.disk_workbench_opened.emit(self)

func can_interact() -> bool:
	return true

func get_disk_cell() -> StorageCell:
	return GameManager.disks.get_cell(disk) if disk != "" else null

# При разборке диск возвращается в инвентарь
func get_contents() -> Dictionary:
	return {disk: 1} if disk != "" else {}

func get_info() -> String:
	# Пустой верстак — не ошибка: «No …» подсказка красит красным
	var lines: PackedStringArray = [item_name, disk if disk != "" else "Empty"]
	if transfer != Transfer.OFF:
		lines.append(transfer_status)
	return "\n".join(lines)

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
	stop_transfer()
	return true

# Что можно поставить в фильтр: склад сети, инвентарь и то, что уже лежит на диске
func get_candidates() -> Array[String]:
	var found: Dictionary[String, bool] = {}
	if is_data_online():
		for item in data_network.get_items():
			found[item] = true
	for item in GameManager.player.inventory.inventory_list:
		found[item] = true
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell:
		for item in disk_cell.contents:
			found[item] = true
	var result: Array[String] = []
	for item in found:
		if not GameManager.disks.is_disk(item) and not (disk_cell and disk_cell.filter.has(item)):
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
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell and not disk_cell.filter.has(item) and disk_cell.filter.size() < disk_cell.max_types:
		disk_cell.filter.append(item)

func remove_from_filter(item: String) -> void:
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell:
		disk_cell.filter.erase(item)

# Фильтр = то, что уже лежит на диске
func filter_from_contents() -> void:
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell:
		disk_cell.filter.clear()
		for item in disk_cell.contents:
			if disk_cell.filter.size() < disk_cell.max_types:
				disk_cell.filter.append(item)

func clear_filter() -> void:
	var disk_cell: StorageCell = get_disk_cell()
	if disk_cell:
		disk_cell.filter.clear()

func get_save_data() -> Dictionary:
	return {Disk = disk, Transfer = transfer}

func load_save_data(data: Dictionary) -> void:
	var saved: String = data.get("Disk", "")
	disk = saved if GameManager.disks.get_cell(saved) else ""
	if disk != "":
		transfer = data.get("Transfer", Transfer.OFF)
