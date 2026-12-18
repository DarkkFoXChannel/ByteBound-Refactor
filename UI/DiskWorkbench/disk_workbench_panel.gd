extends MarginContainer

# Окно верстака дисков (Entities/Buildings/disk_workbench.gd): диск, его содержимое, фильтр
# и предметы, которые можно в фильтр поставить, а внизу — перенос как у IO Port: выгрузить диск
# в сеть или загрузить на него из сети. С диском окно — хранилище для переноса мышью
# (UI/Inventory/item_transfer.gd), как окно ящика: щелчок по инвентарю кладёт на диск, по содержимому — забирает.
# Пока диска нет, внизу — диски из инвентаря: щелчок ставит диск на верстак.
# В окне только короткие подписи, а что делает кнопка — в подсказке при наведении (get_hovered)

const Frame = preload("res://UI/Theme/building_window.gd")
var header: HBoxContainer
const REFRESH_TIME: float = 0.25
const STORAGE_SLOT: PackedScene = preload("res://UI/Storage/storage_slot.tscn")
const EMPTY_SLOT_SIZE := preload("res://UI/Storage/storage_slot.gd").SIZE
const EMPTY_SLOT_COLOR: Color = UiStyle.SOFT_SLOT
const STATUS_RU := {
	"No network": "Нет сети", "Unloaded": "Выгружено", "Unloading to the network": "Выгрузка в сеть",
	"Waiting: network full": "Сеть заполнена", "Disk full": "Диск заполнен",
	"Loading from the network": "Загрузка из сети", "Waiting: nothing to load": "Нет предметов",
}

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
var unload_icon: Texture2D
var load_icon: Texture2D
var stop_icon: Texture2D
# Кнопки и их подсказки: [кнопка, RU, EN]
var button_hints: Array[Array] = []

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.disk_workbench_panel = self
	EventBus.disk_workbench_opened.connect(open)
	var column := status_label.get_parent()
	header = Frame.header(column, "", close)
	column.move_child(header, 0)
	empty_slot_style.bg_color = EMPTY_SLOT_COLOR
	stop_icon = UiStyle.make_pixel_texture(["XXXXXX", "XXXXXX", "XXXXXX", "XXXXXX", "XXXXXX", "XXXXXX"], UiStyle.ORANGE, 2)
	unload_icon = _add_button(["...X...", "..XXX..", ".X.X.X.", "X..X..X", "...X...", "...X...", ".......", "XXXXXXX"],
		func() -> void: _act(workbench.toggle_transfer.bind(DiskWorkbench.Transfer.UNLOAD)),
		"Выгрузить в сеть", "Unload to network").icon
	load_icon = _add_button(["...X...", "...X...", "X..X..X", ".X.X.X.", "..XXX..", "...X...", ".......", "XXXXXXX"],
		func() -> void: _act(workbench.toggle_transfer.bind(DiskWorkbench.Transfer.LOAD)),
		"Загрузить из сети", "Load from network").icon
	_add_button(["XXXXX..", "X...X..", "X.XXXXX", "X.X...X", "XXX...X", "..X...X", "..XXXXX"],
		func() -> void: _act(workbench.filter_from_contents), "Фильтр по содержимому диска", "Filter from disk")
	_add_button(["XXXXXXX", ".X...X.", "..X.X..", "...X...", "...X.XX", "...X.XX", "...X..."],
		func() -> void: _act(workbench.clear_filter), "Сбросить фильтр", "Clear filter")
	_add_button(["...X...", "..XXX..", ".XXXXX.", "XXXXXXX", ".......", "XXXXXXX", "XXXXXXX"],
		func() -> void: _act(workbench.take_out), "Извлечь диск", "Eject disk")

func _add_button(pattern: PackedStringArray, action: Callable, ru: String, en: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(48, 26)
	button.icon = UiStyle.make_pixel_texture(pattern, UiStyle.LIGHT, 2)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", UiStyle.soft_style(UiStyle.SOFT_SECTION, 3))
	button.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.NAVY_3, 3, UiStyle.STEEL, 1))
	button.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.NAVY_0, 3))
	button.pressed.connect(action)
	buttons.add_child(button)
	button_hints.append([button, ru, en])
	return button

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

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
	GameManager.player_inventory_ui.dock_window(self, self)
	workbench = new_workbench
	Frame.set_title(header, workbench.item_name)
	visible = true
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.network_panel.close()
	GameManager.robot_arm_panel.close()
	shown_key = ""
	_refresh()

func close() -> void:
	GameManager.player_inventory_ui.undock_window(self)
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
			var title := _t("Остановить", "Stop") if hint[0].icon == stop_icon else _t(hint[1], hint[2])
			return {Title = title, Hint = ""}
	for slot in filter_slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return {Item = slot.item, Action = _t("убрать из фильтра", "remove from filter")}
	if items_grid.get_parent().get_global_rect().has_point(mouse_pos):
		for slot in item_slots:
			if slot.get_global_rect().has_point(mouse_pos):
				return {Item = slot.item, Action = _t("в фильтр", "add to filter") if workbench.disk != "" else _t("на верстак", "insert disk")}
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
	status_label.text = _t(STATUS_RU.get(workbench.transfer_status, workbench.transfer_status), workbench.transfer_status)
	buttons.get_child(0).icon = stop_icon if workbench.transfer == DiskWorkbench.Transfer.UNLOAD else unload_icon
	buttons.get_child(1).icon = stop_icon if workbench.transfer == DiskWorkbench.Transfer.LOAD else load_icon
	if is_loaded:
		disk_icon.texture = Database.get_item_icon(workbench.disk)
		disk_name_label.text = Frame.item_title(workbench.disk)
		var limits: String = cell.get_limits_text()
		disk_limits_label.text = Frame.limits(limits)
		contents_label.text = _t("На диске", "On disk") if not cell.contents.is_empty() else _t("Диск пуст", "Disk empty")
		filter_label.text = _t("Фильтр", "Filter") + " %d / %d" % [cell.filter.size(), cell.max_types]
		items_label.text = _t("В фильтр", "Add to filter")
	else:
		disk_name_label.text = _t("Нет диска", "No disk")
		disk_limits_label.text = ""
		items_label.text = _t("Диски в инвентаре", "Disks in inventory")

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
	empty_label.text = _t("Нет предметов", "No items") if is_loaded else _t("Нет дисков", "No disks")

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
