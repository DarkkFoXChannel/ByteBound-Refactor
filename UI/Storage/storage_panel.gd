extends MarginContainer

# Верхний блок обмена с инвентарём. Щелчки, колесо и перетаскивание стопок —
# UI/Inventory/item_transfer.gd. Открывается для ящика, накопителя
# и терминала сети: у всех есть get_items, get_free_space, add, remove, get_limits_text.
# У склада сети (терминал, в том числе через Network Link) сверху поиск: лишние ячейки прячутся, а не удаляются

const STORAGE_SLOT: PackedScene = preload("res://UI/Storage/storage_slot.tscn")
const Routes = preload("res://UI/Storage/warehouse_routes.gd")
# Свободное гнездо накопителя — пустая вдавленная клетка размером с ячейку
const BAY_SIZE := preload("res://UI/Storage/storage_slot.gd").SIZE

const Frame = preload("res://UI/Theme/building_window.gd")
var header: HBoxContainer
@onready var limits_label: Label = get_node("%Limits")
@onready var slots_grid: GridContainer = get_node("%Slots")
@onready var empty_label: Label = get_node("%EmptyLabel")

var storage: Building = null
# Открыт через Network Link (T): расстояние до терминала не важно
var is_remote: bool = false
# Что сейчас нарисовано: машины сети меняют склад и без участия игрока
var shown_items: Dictionary = {}
var search_row: HBoxContainer = null
var search_field: LineEdit = null
var routes: Routes
var stock_scroll := ScrollContainer.new()

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.storage_panel = self
	EventBus.storage_opened.connect(open)
	var column := limits_label.get_parent()
	header = Frame.header(column, "", close)
	column.move_child(header, 0)
	var divider := UiStyle.make_divider(column, Rect2())
	divider.custom_minimum_size.y = 1
	column.move_child(divider, 1)
	_build_search()
	# Ограничиваем высоту только содержимого. Фильтры и инвентарь остаются доступны.
	stock_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := slots_grid.get_parent()
	box.add_child(stock_scroll)
	box.move_child(stock_scroll, slots_grid.get_index())
	slots_grid.reparent(stock_scroll, false)
	slots_grid.size_flags_horizontal = SIZE_SHRINK_CENTER

# Строка поиска под заголовком: лупа и поле
func _build_search() -> void:
	search_row = HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 6)
	var magnifier: TextureRect = UiStyle.make_magnifier(search_row, Vector2.ZERO, UiStyle.LIGHT)
	magnifier.custom_minimum_size = magnifier.size
	magnifier.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_field = UiStyle.make_search_field(search_row, Rect2(0, 0, 0, 26), "Search")
	search_field.custom_minimum_size = Vector2(0, 26)
	search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_field.text_changed.connect(func(_text: String) -> void: _apply_search())
	var box: VBoxContainer = limits_label.get_parent()
	box.add_child(search_row)
	box.move_child(search_row, limits_label.get_index() + 1)

func _input(event: InputEvent) -> void:
	# Поле поиска в фокусе: Esc и щелчок мимо поля снимают фокус, остальное — в поле
	if search_field and search_field.has_focus():
		if event.is_action_pressed("ui_cancel"):
			search_field.release_focus()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not search_field.get_global_rect().has_point(event.position):
			search_field.release_focus()
		return
	if GameManager.is_typing():
		return
	if event.is_action_pressed("open_network") and (is_remote or GameManager.player.equipment.is_equipped("Network Link")):
		_toggle_remote_network()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

# T: склад сети через Network Link откуда угодно — через любой терминал на базе
func _toggle_remote_network() -> void:
	if visible and is_remote:
		close()
		return
	var terminal: NetworkTerminal = GameManager.buildings.get_link_terminal()
	if terminal:
		open(terminal)
		is_remote = true
	else:
		GameManager.show_text(GameManager.settings.menu_text("Нужна работающая сеть с терминалом", "Needs a powered network with a terminal"), GameManager.player.global_position, GameManager.TEXT_BAD)

func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(storage) or storage.is_queued_for_deletion():
		close()
		return
	# Через Network Link склад виден откуда угодно, ящик и терминал — пока до них дотягиваешься
	if not is_remote and not GameManager.is_in_reach(storage.global_position):
		close()
		return
	limits_label.text = _limits()
	if storage.get_items() != shown_items:
		_refresh()

func open(new_storage: Building) -> void:
	GameManager.player_inventory_ui.dock_window(self, self)
	stock_scroll.scroll_vertical = 0
	storage = new_storage
	is_remote = false
	visible = true
	GameManager.beacon_panel.close()
	GameManager.network_panel.close()
	GameManager.robot_arm_panel.close()
	GameManager.disk_workbench_panel.close()
	var is_network: bool = storage is NetworkTerminal
	Frame.set_title(header, storage.item_name)
	limits_label.text = _limits()
	search_field.placeholder_text = GameManager.settings.menu_text("Поиск", "Search")
	search_row.visible = is_network or storage is Warehouse
	search_field.text = ""
	_clear_routes()
	var box: VBoxContainer = limits_label.get_parent()
	if storage is Warehouse:
		routes = Routes.new()
		box.add_child(routes)
		routes.setup(storage)
	_clear_slots()
	_refresh()

func _limits() -> String:
	if storage is NetworkTerminal:
		return Frame.network_storage(storage.data_network)
	return Frame.limits(storage.get_limits_text())

func _clear_routes() -> void:
	if routes:
		routes.get_parent().remove_child(routes)
		routes.queue_free()
		routes = null

func close() -> void:
	GameManager.player_inventory_ui.undock_window(self)
	_clear_routes()
	storage = null
	is_remote = false
	visible = false
	if search_field:
		search_field.release_focus()

func is_open() -> bool:
	return visible and storage != null

# Из инвентаря в хранилище. amount -1 — всё. Возвращает, сколько переложено
func deposit(item: String, amount: int = -1) -> int:
	var have: int = GameManager.player.inventory.get_amount(item)
	var moved: int = mini(have if amount < 0 else mini(amount, have), storage.get_free_space(item))
	if moved <= 0:
		if have > 0:
			var reason: String = "Only empty disks" if storage is NetworkTerminal and GameManager.disks.has_items(item) else "No space"
			GameManager.show_text(reason, storage.global_position, GameManager.TEXT_BAD)
		return 0
	storage.add(item, moved)
	EventBus.remove_item_from_inventory.emit(item, moved)
	return moved

func withdraw(item: String, amount: int = -1) -> int:
	var stored: int = storage.get_items().get(item, 0)
	if stored <= 0:
		return 0
	var moved: int = mini(stored if amount < 0 else mini(amount, stored), GameManager.player.inventory.get_free_space(item))
	if moved <= 0:
		GameManager.show_text("Inventory full", GameManager.player.global_position, GameManager.TEXT_BAD)
		return 0
	storage.remove(item, moved)
	EventBus.add_item_to_inventory.emit(item, moved)
	return moved

# Для переноса мышью: куда можно отпустить стопку
func get_drop_rect() -> Rect2:
	return get_global_rect()

# Куда прилетает предмет из кармана: его ячейка, а новый — середина окна
func get_drop_point(item: String) -> Vector2:
	for slot in slots_grid.get_children():
		if "item" in slot and slot.item == item and slot.visible:
			return slot.get_global_rect().get_center()
	return get_drop_rect().get_center()

func get_hovered_item() -> String:
	if not is_open() or not GameManager.is_mouse_in_window:
		return ""
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	if not stock_scroll.get_global_rect().has_point(mouse_pos):
		return ""
	for slot in slots_grid.get_children():
		if "item" in slot and slot.visible and slot.get_global_rect().has_point(mouse_pos):
			return slot.item
	return ""

# Машины сети постоянно гоняют предметы через склад. Ячейки обновляются на месте
# и не переставляются, пока окно открыто: пересборка сбрасывала наведение и съедала клики
func _refresh() -> void:
	shown_items = storage.get_items().duplicate()
	if routes:
		routes.update_stock()
	if storage is StorageDrive:
		_show_drive_bays()
		return
	var slots: Dictionary = {}
	for slot in slots_grid.get_children():
		slots[slot.item] = slot
		slot.set_amount(shown_items.get(slot.item, 0))
	for item in shown_items:
		if slots.has(item):
			continue
		var slot: Control = STORAGE_SLOT.instantiate()
		slots_grid.add_child(slot)
		slot.setup(item, shown_items[item])
	_apply_search()

# Поиск по названию: неподходящие ячейки скрыты, порядок остальных не меняется
func _apply_search() -> void:
	var query: String = search_field.text.strip_edges().to_lower() if search_row.visible else ""
	var shown: int = 0
	for slot in slots_grid.get_children():
		if "item" in slot:
			slot.visible = query == "" or slot.item.to_lower().contains(query) or Frame.item_title(slot.item).to_lower().contains(query)
		if slot.visible:
			shown += 1
	empty_label.text = GameManager.settings.menu_text("Пусто", "Empty") if query == "" else GameManager.settings.menu_text("Ничего не найдено", "Nothing found")
	empty_label.visible = shown == 0
	stock_scroll.visible = shown > 0
	var rows := ceili(float(shown) / slots_grid.columns)
	var limit := 2 if routes else 6
	var gap := slots_grid.get_theme_constant("v_separation")
	stock_scroll.custom_minimum_size.y = maxf(0, mini(rows, limit) * (BAY_SIZE.y + gap) - gap)

# Накопитель: 4 гнезда по порядку, свободные — пустыми клетками. Диски меняет только игрок,
# поэтому гнёзда можно пересобрать целиком
func _show_drive_bays() -> void:
	_clear_slots()
	for disk in storage.disks:
		if disk == "":
			var bay: Control = Control.new()
			bay.custom_minimum_size = BAY_SIZE
			bay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bay.modulate.a = 0.5
			UiStyle.make_slot(bay, Rect2(Vector2.ZERO, BAY_SIZE)).mouse_filter = Control.MOUSE_FILTER_IGNORE
			slots_grid.add_child(bay)
			continue
		var slot: Control = STORAGE_SLOT.instantiate()
		slots_grid.add_child(slot)
		slot.setup(disk, 1)
	empty_label.visible = false
	stock_scroll.visible = true
	stock_scroll.custom_minimum_size.y = BAY_SIZE.y

func _clear_slots() -> void:
	for child in slots_grid.get_children():
		slots_grid.remove_child(child)
		child.queue_free()
