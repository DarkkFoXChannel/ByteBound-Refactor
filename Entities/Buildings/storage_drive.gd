class_name StorageDrive
extends Building

# Накопитель сети: 4 слота под диски (Data Disk, Data Tape). Сам ничего не хранит —
# склад сети складывается из дисков. Для окна хранилища выглядит как ящик, который берёт
# только диски: щелчок по диску в инвентаре вставляет его, по диску в окне — вынимает
# вместе с содержимым (get_items, get_free_space, add, remove, get_limits_text)

const SLOTS: int = 4
# Старые накопители хранили 24 типа и 2400 штук сами — их содержимое переезжает на такие диски
const OLD_DRIVE_DISK: String = "Data Disk 4K"
# Слоты на спрайте: тёмная полоса k-го слота — строки 10 + 4k и 11 + 4k (от центра: -6 + 4k),
# огоньки на верхней строке в столбцах 19 и 21, наклейка диска — на нижней
const SLOT_ROW: float = -6.0
const SLOT_STEP: float = 4.0
const LINK_LED_X: float = 3.0
const STATUS_LED_X: float = 5.0
const LABEL_RECT: Rect2 = Rect2(-7, 1, 7, 1)
const LED_OFF: Color = Color("2a2a36")
const LED_LINK: Color = Color("3fd0d8")
const LED_LINK_OFFLINE: Color = Color("1f5c60")
const LED_SPACE: Color = Color("5ee05e")
const LED_ALMOST_FULL: Color = Color("f2c224")
const LED_FULL: Color = Color("ff6b6b")
# С какой доли заполнения огонёк жёлтый
const ALMOST_FULL: float = 0.9

# Имена дисков в слотах ("" — пусто). В накопителе диск всегда отдельный: «Data Disk 1K #3»
var disks: Array[String] = ["", "", "", ""]

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	for slot in SLOTS:
		var row: float = SLOT_ROW + SLOT_STEP * slot
		var disk_cell: StorageCell = _get_disk_cell(slot)
		if disk_cell == null:
			draw_rect(Rect2(LINK_LED_X, row, 1, 1), LED_OFF)
			draw_rect(Rect2(STATUS_LED_X, row, 1, 1), LED_OFF)
			continue
		draw_rect(Rect2(LABEL_RECT.position + Vector2(0, row), LABEL_RECT.size), Database.items[disks[slot]].get("Disk_Color", Color.WHITE))
		draw_rect(Rect2(LINK_LED_X, row, 1, 1), LED_LINK if is_data_online() else LED_LINK_OFFLINE)
		draw_rect(Rect2(STATUS_LED_X, row, 1, 1), get_fill_color(disk_cell))

# Зелёный — есть место, жёлтый — почти полный или кончились типы, красный — полный.
# Так же красится полоска заполнения диска в окнах (UI/Storage/storage_slot.gd)
static func get_fill_color(disk_cell: StorageCell) -> Color:
	if disk_cell.is_full():
		return LED_FULL
	if disk_cell.get_total_amount() >= disk_cell.capacity * ALMOST_FULL or disk_cell.contents.size() >= disk_cell.max_types:
		return LED_ALMOST_FULL
	return LED_SPACE

func _get_disk_cell(slot: int) -> StorageCell:
	return GameManager.disks.get_cell(disks[slot]) if disks[slot] != "" else null

func interact() -> void:
	EventBus.storage_opened.emit(self)

func can_interact() -> bool:
	return true

func get_storage_cells() -> Array[StorageCell]:
	var cells: Array[StorageCell] = []
	for slot in SLOTS:
		var disk_cell: StorageCell = _get_disk_cell(slot)
		if disk_cell:
			cells.append(disk_cell)
	return cells

# При разборке диски возвращаются в инвентарь со всем содержимым
func get_contents() -> Dictionary:
	return get_items()

# ---------- окно хранилища: диски как предметы ----------

func get_items() -> Dictionary:
	var items: Dictionary = {}
	for disk in disks:
		if disk != "":
			items[disk] = 1
	return items

func get_free_space(item: String) -> int:
	return disks.count("") if GameManager.disks.is_disk(item) else 0

func add(item: String, amount: int) -> void:
	for n in amount:
		var slot: int = disks.find("")
		if slot == -1:
			return
		disks[slot] = GameManager.disks.make_unique(item)

func remove(item: String, _amount: int) -> void:
	var slot: int = disks.find(item)
	if slot != -1:
		disks[slot] = ""

func get_limits_text() -> String:
	var cells: Array[StorageCell] = get_storage_cells()
	var total: int = 0
	var capacity: int = 0
	for disk_cell in cells:
		total += disk_cell.get_total_amount()
		capacity += disk_cell.capacity
	return "%d / %d disks   %d / %d items" % [cells.size(), SLOTS, total, capacity]

func get_info() -> String:
	var lines: PackedStringArray = [item_name, get_limits_text()]
	for disk in disks:
		if disk != "":
			var disk_cell: StorageCell = GameManager.disks.get_cell(disk)
			lines.append("%s   %d / %d" % [disk, disk_cell.get_total_amount(), disk_cell.capacity])
	return "\n".join(lines)

# ---------- обмен с соседями (выход машины, конвейер): диски накопителя как один склад ----------

func accepts_items_from(_direction: Vector2i) -> bool:
	return true

func get_extractable(item: String) -> int:
	return StorageCell.count_in(get_storage_cells(), item)

func extract_item(item: String, amount: int) -> int:
	return StorageCell.take_from(get_storage_cells(), item, amount)

func insert_item(item: String, amount: int) -> int:
	return StorageCell.put_into(get_storage_cells(), item, amount)

func get_takeable_items() -> Array[String]:
	var result: Array[String] = []
	for disk_cell in get_storage_cells():
		for item in disk_cell.contents:
			if not result.has(item):
				result.append(item)
	return result

func get_insert_space(item: String) -> int:
	return StorageCell.free_space_in(get_storage_cells(), item)

func get_stock(item: String) -> int:
	return get_extractable(item)

# ---------- сохранение ----------

func get_save_data() -> Dictionary:
	return {Disks = disks}

func load_save_data(data: Dictionary) -> void:
	if data.has("Contents"):
		_load_old_contents(data["Contents"])
		return
	var saved: Array = data.get("Disks", [])
	for slot in mini(saved.size(), SLOTS):
		# Диск могли потерять вместе с его видом в Database
		disks[slot] = saved[slot] if GameManager.disks.get_cell(saved[slot]) else ""

# Раньше накопитель сам хранил предметы. Теперь они раскладываются по дискам 4K
# (8 типов — на 24 типа старого накопителя хватает трёх)
func _load_old_contents(contents: Dictionary) -> void:
	var slot: int = 0
	var disk_cell: StorageCell = null
	for item in contents:
		var left: int = contents[item]
		while left > 0:
			if disk_cell == null or disk_cell.get_free_space(item) <= 0:
				if slot >= SLOTS:
					return
				disks[slot] = GameManager.disks.make_unique(OLD_DRIVE_DISK)
				disk_cell = _get_disk_cell(slot)
				slot += 1
			var stored: int = mini(left, disk_cell.get_free_space(item))
			disk_cell.add(item, stored)
			left -= stored
