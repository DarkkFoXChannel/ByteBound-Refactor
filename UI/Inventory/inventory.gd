extends Control

const ITEM_TRANSFER: GDScript = preload("res://UI/Inventory/item_transfer.gd")
const SLOT_SCENE: PackedScene = preload("res://UI/Inventory/Item/inventory_item.tscn")
const SLOT_COUNT: int = 8
const COLUMNS: int = 4
const SLOT_SIZE: Vector2 = Vector2(48, 48)

var panel: PanelContainer
var grid: GridContainer
var slots: Array[InventorySlot] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	GameManager.player_inventory_ui = self
	_refresh_slots(false)
	var transfer: Control = ITEM_TRANSFER.new()
	transfer.name = "ItemTransfer"
	get_parent().add_child.call_deferred(transfer)

func _process(_delta: float) -> void:
	var modal_open: bool = GameManager.is_modal_ui_open()
	panel.visible = not modal_open
	if modal_open:
		return
	var hovered: InventorySlot = get_hovered_inv_slot()
	for slot: InventorySlot in slots:
		slot.set_hovered(slot == hovered)

func _build() -> void:
	panel = PanelContainer.new()
	var style: StyleBoxFlat = UiStyle.floating_style()
	style.set_content_margin_all(0)
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_left = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 10.0
	panel.offset_bottom = -10.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var margin: MarginContainer = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 4)
	panel.add_child(margin)
	grid = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	margin.add_child(grid)
	for index in SLOT_COUNT:
		var slot: InventorySlot = SLOT_SCENE.instantiate() as InventorySlot
		slot.name = "Slot%d" % index
		slot.slot_index = index
		slot.custom_minimum_size = SLOT_SIZE
		grid.add_child(slot)
		slots.append(slot)

func get_hovered_inv_slot() -> InventorySlot:
	if not GameManager.is_mouse_in_window or GameManager.is_modal_ui_open():
		return null
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	for slot: InventorySlot in slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return slot
	return null

func get_drop_rect() -> Rect2:
	return panel.get_global_rect()

func get_drop_point(item: String) -> Vector2:
	for slot: InventorySlot in slots:
		if slot.get_item_name() == item:
			return slot.get_global_rect().get_center()
	return get_drop_rect().get_center()

func _refresh_slots(animate: bool = true) -> void:
	var inventory: Node = GameManager.player.inventory if GameManager.player else null
	var current_slots: Array[Dictionary] = inventory.get_slots() if inventory else []
	for index in slots.size():
		var item: String = ""
		var amount: int = 0
		if index < current_slots.size():
			item = current_slots[index]["Item"]
			amount = current_slots[index]["Amount"]
		slots[index].set_slot(item, amount, animate)

func _on_inventory_changed() -> void:
	_refresh_slots()

func _on_build_mode_changed(item: String) -> void:
	for slot: InventorySlot in slots:
		slot.set_selected(slot.get_item_name() == item and item != "")
