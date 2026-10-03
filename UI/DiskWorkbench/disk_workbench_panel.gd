extends MarginContainer

# Окно верстака дисков (Entities/Buildings/disk_workbench.gd): диск, его фильтр и предметы,
# которые можно поставить в фильтр. Пока диска нет, внизу — диски из инвентаря:
# щелчок ставит диск на верстак

const REFRESH_TIME: float = 0.25
const STORAGE_SLOT: PackedScene = preload("res://UI/Storage/storage_slot.tscn")
const EMPTY_SLOT_SIZE: Vector2 = Vector2(84, 36)
const EMPTY_SLOT_COLOR: Color = Color(0.07, 0.07, 0.1, 0.45)

@onready var disk_icon: TextureRect = get_node("%DiskIcon")
@onready var disk_name_label: Label = get_node("%DiskName")
@onready var disk_limits_label: Label = get_node("%DiskLimits")
@onready var filter_label: Label = get_node("%FilterLabel")
@onready var filter_grid: GridContainer = get_node("%Filter")
@onready var items_label: Label = get_node("%ItemsLabel")
@onready var items_grid: GridContainer = get_node("%Items")
@onready var empty_label: Label = get_node("%EmptyLabel")
@onready var buttons: HBoxContainer = get_node("%Buttons")

var workbench: DiskWorkbench = null
var refresh_timer: float = 0.0
# Что сейчас нарисовано: сетки пересобираются, только когда меняется набор предметов,
# иначе числа обновляются на месте (пересборка сбрасывала наведение и съедала клики)
var shown_key: String = ""
var filter_slots: Array[Control] = []
var item_slots: Array[Control] = []
var empty_slot_style: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	visible = false
	GameManager.disk_workbench_panel = self
	EventBus.disk_workbench_opened.connect(open)
	empty_slot_style.bg_color = EMPTY_SLOT_COLOR
	buttons.add_child(PixelButton.make("From contents", func() -> void: _act(workbench.filter_from_contents), Vector2(132, 28)))
	buttons.add_child(PixelButton.make("Clear filter", func() -> void: _act(workbench.clear_filter), Vector2(120, 28)))
	buttons.add_child(PixelButton.make("Take out", func() -> void: _act(workbench.take_out), Vector2(100, 28)))

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(workbench) or workbench.is_queued_for_deletion() or not GameManager.is_in_reach(workbench.global_position):
		close()
		return
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		_refresh()

func open(new_workbench: DiskWorkbench) -> void:
	workbench = new_workbench
	visible = true
	GameManager.crafting_menu.close()
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.list_panel.close()
	GameManager.network_panel.close()
	shown_key = ""
	_refresh()

func close() -> void:
	visible = false
	workbench = null

func is_open() -> bool:
	return visible and workbench != null

# Для подсказки: предмет под курсором и что сделает щелчок
func get_hovered() -> Dictionary:
	if not is_open() or not GameManager.is_mouse_in_window:
		return {}
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for slot in filter_slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return {Item = slot.item, Action = "remove from filter"}
	for slot in item_slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return {Item = slot.item, Action = "add to filter" if workbench.disk != "" else "put on the workbench"}
	return {}

func _act(action: Callable) -> void:
	action.call()
	_refresh()

func _refresh() -> void:
	var cell: StorageCell = workbench.get_cell()
	buttons.visible = cell != null
	if cell:
		disk_icon.texture = Database.get_item_icon(workbench.disk)
		disk_name_label.text = workbench.disk
		disk_limits_label.text = cell.get_limits_text()
		filter_label.text = "Filter %d / %d: %s" % [cell.filter.size(), cell.max_types, "only these items go to the disk" if not cell.filter.is_empty() else "the disk takes any items"]
		items_label.text = "Network and inventory: click to add to the filter"
	else:
		disk_icon.texture = null
		disk_name_label.text = "No disk"
		disk_limits_label.text = "Put a disk here to set its filter"
		items_label.text = "Disks in your inventory: click one to put it here"
	disk_icon.visible = cell != null
	filter_label.visible = cell != null
	filter_grid.visible = cell != null

	var candidates: Array[String] = workbench.get_candidates() if cell else _get_inventory_disks()
	var key: String = "%s|%s|%s" % [workbench.disk, ",".join(cell.filter) if cell else "", ",".join(candidates)]
	if key != shown_key:
		shown_key = key
		_rebuild(cell, candidates)
	else:
		for slot in filter_slots + item_slots:
			slot.set_amount(_get_amount(slot.item, cell))
	empty_label.visible = candidates.is_empty()
	empty_label.text = "No items: the workbench sees its network and your inventory" if cell else "No disks in your inventory"

func _rebuild(cell: StorageCell, candidates: Array[String]) -> void:
	for grid in [filter_grid, items_grid]:
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
	filter_slots.clear()
	item_slots.clear()
	if cell:
		for item in cell.filter:
			filter_slots.append(_add_slot(filter_grid, item, cell, func(clicked: String) -> void: _act(workbench.remove_from_filter.bind(clicked))))
		# Свободные места фильтра — пустые клетки: видно, сколько ещё можно поставить
		for n in cell.max_types - cell.filter.size():
			var empty: Panel = Panel.new()
			empty.custom_minimum_size = EMPTY_SLOT_SIZE
			empty.add_theme_stylebox_override("panel", empty_slot_style)
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			filter_grid.add_child(empty)
	for item in candidates:
		var action: Callable = workbench.add_to_filter if cell else workbench.insert
		item_slots.append(_add_slot(items_grid, item, cell, func(clicked: String) -> void: _act(action.bind(clicked))))

func _add_slot(grid: GridContainer, item: String, cell: StorageCell, on_pressed: Callable) -> Control:
	var slot: Control = STORAGE_SLOT.instantiate()
	grid.add_child(slot)
	slot.setup(item, _get_amount(item, cell))
	slot.pressed.connect(on_pressed)
	return slot

# Под иконкой: сколько предмета видно в сети и инвентаре, у дисков — сколько их в инвентаре
func _get_amount(item: String, cell: StorageCell) -> int:
	return workbench.get_available(item) if cell else GameManager.player.inventory.get_amount(item)

func _get_inventory_disks() -> Array[String]:
	var disks: Array[String] = []
	for item in GameManager.player.inventory.inventory_list:
		if GameManager.disks.is_disk(item):
			disks.append(item)
	disks.sort()
	return disks
