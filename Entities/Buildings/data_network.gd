class_name DataNetwork
extends RefCounted

# Сеть данных как в AE2, но без проводов: одна на весь мир, как энергия. Ячейки хранилищ сети (диски
# в накопителях) — один общий склад. Брать из него и класть в него умеют только игрок у терминала,
# принтер и сканер. Принтер и сканер, пока работают, занимают процессы — их дают ядра CPU

const PROCESSES_PER_CORE: int = 4

# Устройства сети (Building.is_data_endpoint)
var endpoints: Array[Building] = []
# Сеть работает, пока хоть одно ядро получает энергию
var is_online: bool = false
# Процессы: сколько дают CPU с энергией и сколько занято за этот такт физики. Счёт занятых обнуляет
# update() в начале такта (World/Buildings идёт раньше своих построек), потом принтеры и сканеры берут
# процессы по одному — take_process
var processes_total: int = 0
var processes_used: int = 0
# Сколько построек просили процесс за этот такт (больше, чем есть, — кто-то ждёт)
var processes_requested: int = 0

func update() -> void:
	is_online = false
	processes_total = 0
	processes_used = 0
	processes_requested = 0
	for endpoint in endpoints:
		if endpoint is NetworkCore and endpoint.is_powered():
			is_online = true
		elif endpoint is Cpu:
			processes_total += endpoint.get_cores() * PROCESSES_PER_CORE

# Занять процесс на этот такт. false — все заняты, постройка ждёт
func take_process() -> bool:
	processes_requested += 1
	if not is_online or processes_used >= processes_total:
		return false
	processes_used += 1
	return true

func get_process_text() -> String:
	return "Processes: %d / %d" % [processes_used, processes_total]

# Диски вставляют и вынимают без перестройки сети, поэтому ячейки собираются каждый раз
func get_cells() -> Array[StorageCell]:
	var cells: Array[StorageCell] = []
	for endpoint in endpoints:
		cells.append_array(endpoint.get_storage_cells())
	return cells

func get_items() -> Dictionary:
	var items: Dictionary = {}
	if not is_online:
		return items
	for cell in get_cells():
		for item in cell.contents:
			items[item] = items.get(item, 0) + cell.contents[item]
	return items

func get_amount(item: String) -> int:
	if not is_online:
		return 0
	return StorageCell.count_in(get_cells(), item)

func has_items(items: Dictionary, multiplier: int = 1) -> bool:
	for item in items:
		if get_amount(item) < items[item] * multiplier:
			return false
	return true

func get_free_space(item: String) -> int:
	if not is_online:
		return 0
	return StorageCell.free_space_in(get_cells(), item)

# Положить сколько влезет (порядок ячеек — StorageCell.put_into: сначала по фильтрам)
func put(item: String, amount: int) -> int:
	if not is_online:
		return 0
	return StorageCell.put_into(get_cells(), item, amount)

func take(item: String, amount: int) -> int:
	if not is_online:
		return 0
	return StorageCell.take_from(get_cells(), item, amount)

func get_total_amount() -> int:
	var total: int = 0
	for cell in get_cells():
		total += cell.get_total_amount()
	return total

# Типы считаются по ячейкам: у каждого диска свой лимит типов
func get_summary() -> String:
	if not is_online:
		return "Network offline: needs a powered Network Core"
	var types: int = 0
	var max_types: int = 0
	var capacity: int = 0
	for cell in get_cells():
		types += cell.contents.size()
		max_types += cell.max_types
		capacity += cell.capacity
	return "Storage: %d / %d types   %d / %d items" % [types, max_types, get_total_amount(), capacity]
