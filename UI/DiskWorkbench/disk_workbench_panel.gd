extends MarginContainer

# Окно верстака дисков (Entities/Buildings/disk_workbench.gd): диск, его содержимое, фильтр
# и предметы, которые можно в фильтр поставить, а внизу — перенос как у IO Port: выгрузить диск
# в сеть или загрузить на него из сети. С диском окно — хранилище для переноса мышью
# (UI/Inventory/item_transfer.gd), как окно ящика: щелчок по инвентарю кладёт на диск, по содержимому — забирает.
# Пока диска нет, внизу — диски из инвентаря: щелчок ставит диск на верстак.
# В окне только короткие подписи, а что делает кнопка — в подсказке при наведении (get_hovered)

const REFRESH_TIME: float = 0.25
const STORAGE_SLOT: PackedScene = preload("res://UI/Storage/storage_slot.tscn")
const EMPTY_SLOT_SIZE: Vector2 = Vector2(84, 36)
const EMPTY_SLOT_COLOR: Color = Color(0.07, 0.07, 0.1, 0.45)
const UNLOAD_TEXT: String = "Unload"
const LOAD_TEXT: String = "Load"
const STOP_TEXT: String = "Stop"

@onready var disk_icon: TextureRect = get_node("%DiskIcon")
@onready var disk_name_label: Label = get_node("%DiskName")
@onready var disk_limits_label: Label = get_node("%DiskLimits")
@onready var status_label: Label = get_node("%Status")
@onready var contents_label: Label = get_node("%ContentsLabel")
@onready var contents_grid: GridContainer = get_node("%Contents")
@onready var filter_label: Label = get_node("%FilterLabel")
@onready var filter_grid: GridContainer = get_node("%Filter")
@onready var items_label: Label = get_node("%ItemsLabel")
@onready var items_grid: GridContainer = get_node("%Items")
@onready var empty_label: Label = get_node("%EmptyLabel")
@onready var buttons: HBoxContainer = get_node("%Buttons")

var workbench: DiskWorkbench = null
# Для переноса мышью: хранилище окна — сам верстак (его диск)
var storage: DiskWorkbench:
	get:
		return workbench
var refresh_timer: float = 0.0
# Что сейчас нарисовано: сетки пересобираются, только когда меняется набор предметов,
# иначе числа обновляются на месте (пересборка сбрасывала наведение и съедала клики)
var shown_key: String = ""
var content_slots: Array[Control] = []
var filter_slots: Array[Control] = []
var item_slots: Array[Control] = []
var empty_slot_style: StyleBoxFlat = StyleBoxFlat.new()
var unload_label: Label = null
var load_label: Label = null
# Кнопки и их подсказки: [кнопка, заголовок, пояснение]
var button_hints: Array[Array] = []

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.disk_workbench_panel = self
	EventBus.disk_workbench_opened.connect(open)
	empty_slot_style.bg_color = EMPTY_SLOT_COLOR
	unload_label = _add_button(UNLOAD_TEXT, func() -> void: _act(workbench.toggle_transfer.bind(DiskWorkbench.Transfer.UNLOAD)),
		"Unload to network", "Moves everything from the disk\nto the other disks of the network").get_child(0)
	load_label = _add_button(LOAD_TEXT, func() -> void: _act(workbench.toggle_transfer.bind(DiskWorkbench.Transfer.LOAD)),
		"Load from network", "Fills the disk from the network:\nthe filter items, or any without a filter").get_child(0)
	_add_button("From disk", func() -> void: _act(workbench.filter_from_contents), "Filter from disk", "The filter becomes what is on the disk")
	_add_button("Clear", func() -> void: _act(workbench.clear_filter), "Clear filter", "The disk takes any items again")
	_add_button("Take out", func() -> void: _act(workbench.take_out), "Take out", "Puts the disk into your inventory")

func _add_button(text: String, action: Callable, title: String, hint: String) -> NinePatchRect:
	var button: NinePatchRect = PixelButton.make(text, action)
	buttons.add_child(button)
	button_hints.append([button, title, hint])
	return button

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
	GameManager.robot_arm_panel.close()
	shown_key = ""
	_refresh()

func close() -> void:
	visible = false
	workbench = null

func is_open() -> bool:
	return visible and workbench != null

func has_disk() -> bool:
	return is_open() and workbench.disk != ""

# ---------- для переноса мышью: то же, что у окна хранилища ----------

func get_drop_rect() -> Rect2:
	return get_global_rect()

func get_hovered_item() -> String:
	if not has_disk() or not GameManager.is_mouse_in_window:
		return ""
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for slot in content_slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return slot.item
	return ""

func deposit(item: String, amount: int = -1) -> int:
	var moved: int = workbench.deposit(item, amount)
	_refresh()
	return moved

func withdraw(item: String, amount: int = -1) -> int:
	var moved: int = workbench.withdraw(item, amount)
	_refresh()
	return moved

# Для подсказки: кнопка ({Title, Hint}) или предмет фильтра и списка ({Item, Action} — что сделает щелчок).
# Содержимое диска — как у хранилища, get_hovered_item
func get_hovered() -> Dictionary:
	if not is_open() or not GameManager.is_mouse_in_window:
		return {}
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for hint in button_hints:
		if hint[0].is_visible_in_tree() and hint[0].get_global_rect().has_point(mouse_pos):
			return {Title = hint[1], Hint = hint[2]}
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
	var cell: StorageCell = workbench.get_disk_cell()
	var is_loaded: bool = cell != null
	for node in [disk_icon, contents_label, contents_grid, filter_label, filter_grid, buttons]:
		node.visible = is_loaded
	status_label.visible = is_loaded and workbench.transfer_status != ""
	status_label.text = workbench.transfer_status
	unload_label.text = STOP_TEXT if workbench.transfer == DiskWorkbench.Transfer.UNLOAD else UNLOAD_TEXT
	load_label.text = STOP_TEXT if workbench.transfer == DiskWorkbench.Transfer.LOAD else LOAD_TEXT
	if is_loaded:
		disk_icon.texture = Database.get_item_icon(workbench.disk)
		disk_name_label.text = workbench.disk
		disk_limits_label.text = cell.get_limits_text()
		contents_label.text = "On the disk" if not cell.contents.is_empty() else "On the disk: empty"
		filter_label.text = "Filter %d / %d%s" % [cell.filter.size(), cell.max_types, "" if not cell.filter.is_empty() else "   any items"]
		items_label.text = "Add to filter"
	else:
		disk_name_label.text = "No disk"
		disk_limits_label.text = "Put a disk from the inventory"
		items_label.text = "Disks in inventory"

	var candidates: Array[String] = workbench.get_candidates() if is_loaded else _get_inventory_disks()
	var stored: Array = cell.contents.keys() if is_loaded else []
	var key: String = "%s|%s|%s|%s" % [workbench.disk, ",".join(stored), ",".join(cell.filter) if is_loaded else "", ",".join(candidates)]
	if key != shown_key:
		shown_key = key
		_rebuild(cell, stored, candidates)
	else:
		for slot in content_slots:
			slot.set_amount(cell.contents.get(slot.item, 0))
		for slot in filter_slots + item_slots:
			slot.set_amount(_get_amount(slot.item, cell))
	empty_label.visible = candidates.is_empty()
	empty_label.text = "Nothing to add" if is_loaded else "No disks in inventory"

func _rebuild(cell: StorageCell, stored: Array, candidates: Array[String]) -> void:
	for grid in [contents_grid, filter_grid, items_grid]:
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
	content_slots.clear()
	filter_slots.clear()
	item_slots.clear()
	if cell:
		for item in stored:
			# Щелчки по содержимому ловит перенос мышью, как в окне хранилища
			content_slots.append(_add_slot(contents_grid, item, cell.contents[item], Callable()))
		for item in cell.filter:
			filter_slots.append(_add_slot(filter_grid, item, _get_amount(item, cell), func(clicked: String) -> void: _act(workbench.remove_from_filter.bind(clicked))))
		# Свободные места фильтра — пустые клетки: видно, сколько ещё можно поставить
		for n in cell.max_types - cell.filter.size():
			var empty: Panel = Panel.new()
			empty.custom_minimum_size = EMPTY_SLOT_SIZE
			empty.add_theme_stylebox_override("panel", empty_slot_style)
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			filter_grid.add_child(empty)
	for item in candidates:
		var action: Callable = workbench.add_to_filter if cell else workbench.insert
		item_slots.append(_add_slot(items_grid, item, _get_amount(item, cell), func(clicked: String) -> void: _act(action.bind(clicked))))

func _add_slot(grid: GridContainer, item: String, amount: int, on_pressed: Callable) -> Control:
	var slot: Control = STORAGE_SLOT.instantiate()
	grid.add_child(slot)
	slot.setup(item, amount)
	if on_pressed.is_valid():
		slot.pressed.connect(on_pressed)
	return slot

# Под иконкой в фильтре и списке: сколько предмета видно в сети и инвентаре,
# у дисков без верстака — сколько их в инвентаре
func _get_amount(item: String, cell: StorageCell) -> int:
	return workbench.get_available(item) if cell else GameManager.player.inventory.get_amount(item)

func _get_inventory_disks() -> Array[String]:
	var disks: Array[String] = []
	for item in GameManager.player.inventory.inventory_list:
		if GameManager.disks.is_disk(item):
			disks.append(item)
	disks.sort()
	return disks
