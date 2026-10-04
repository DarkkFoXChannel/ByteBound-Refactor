extends MarginContainer

# Окно хранилища рядом с инвентарём. Щелчки, колесо и перетаскивание стопок —
# UI/Inventory/item_transfer.gd. Открывается для ящика, накопителя
# и терминала сети: у всех есть get_items, get_free_space, add, remove, get_limits_text

const STORAGE_SLOT: PackedScene = preload("res://UI/Storage/storage_slot.tscn")
const INVENTORY_GAP: float = 12.0
# Свободное гнездо накопителя — пустая клетка размером с ячейку
const BAY_SIZE: Vector2 = Vector2(84, 36)
const BAY_COLOR: Color = Color(0.07, 0.07, 0.1, 0.45)

@onready var title_label: Label = get_node("%Title")
@onready var limits_label: Label = get_node("%Limits")
@onready var slots_grid: GridContainer = get_node("%Slots")
@onready var empty_label: Label = get_node("%EmptyLabel")

var storage: Building = null
# Что сейчас нарисовано: машины сети меняют склад и без участия игрока
var shown_items: Dictionary = {}
var bay_style: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	visible = false
	GameManager.storage_panel = self
	EventBus.storage_opened.connect(open)
	bay_style.bg_color = BAY_COLOR

func _input(event: InputEvent) -> void:
	if GameManager.is_typing():
		return
	if event.is_action_pressed("open_network"):
		_toggle_remote_network()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

# T: склад сети через Network Link и ближайшую точку доступа
func _toggle_remote_network() -> void:
	if visible and storage is WirelessAccessPoint:
		close()
		return
	var access_point: WirelessAccessPoint = GameManager.buildings.get_linked_access_point()
	if access_point:
		open(access_point)
	elif not GameManager.player.equipment.is_equipped("Network Link"):
		GameManager.show_text("Needs a Network Link", GameManager.player.global_position, GameManager.TEXT_BAD)
	else:
		GameManager.show_text("No access point in range", GameManager.player.global_position, GameManager.TEXT_BAD)

func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(storage) or storage.is_queued_for_deletion():
		close()
		return
	# Через антенну склад виден в её радиусе, ящик и терминал — пока до них дотягиваешься
	var player_pos: Vector2 = GameManager.player.global_position
	var is_reachable: bool = storage.is_in_range(player_pos) if storage is WirelessAccessPoint else GameManager.is_in_reach(storage.global_position)
	if not is_reachable:
		close()
		return
	# Справа от инвентаря: его ширина зависит от размера шрифта, а тот — от разрешения
	position.x = GameManager.player_inventory_ui.get_drop_rect().end.x + INVENTORY_GAP
	limits_label.text = storage.get_limits_text()
	if storage.get_items() != shown_items:
		_refresh()

func open(new_storage: Building) -> void:
	storage = new_storage
	visible = true
	if GameManager.crafting_menu.visible:
		GameManager.crafting_menu.close()
	GameManager.beacon_panel.close()
	GameManager.list_panel.close()
	GameManager.network_panel.close()
	GameManager.robot_arm_panel.close()
	GameManager.disk_workbench_panel.close()
	title_label.text = "Network Storage" if storage is NetworkTerminal else storage.item_name
	_clear_slots()
	_refresh()

func close() -> void:
	storage = null
	visible = false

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

func get_hovered_item() -> String:
	if not is_open() or not GameManager.is_mouse_in_window:
		return ""
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for slot in slots_grid.get_children():
		if "item" in slot and slot.get_global_rect().has_point(mouse_pos):
			return slot.item
	return ""

# Машины сети постоянно гоняют предметы через склад. Ячейки обновляются на месте
# и не переставляются, пока окно открыто: пересборка сбрасывала наведение и съедала клики
func _refresh() -> void:
	shown_items = storage.get_items().duplicate()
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
	empty_label.visible = slots_grid.get_child_count() == 0

# Накопитель: 4 гнезда по порядку, свободные — пустыми клетками. Диски меняет только игрок,
# поэтому гнёзда можно пересобрать целиком
func _show_drive_bays() -> void:
	_clear_slots()
	for disk in storage.disks:
		if disk == "":
			var bay: Panel = Panel.new()
			bay.custom_minimum_size = BAY_SIZE
			bay.add_theme_stylebox_override("panel", bay_style)
			bay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slots_grid.add_child(bay)
			continue
		var slot: Control = STORAGE_SLOT.instantiate()
		slots_grid.add_child(slot)
		slot.setup(disk, 1)
	empty_label.visible = false

func _clear_slots() -> void:
	for child in slots_grid.get_children():
		slots_grid.remove_child(child)
		child.queue_free()
