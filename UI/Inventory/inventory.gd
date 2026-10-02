extends Control

# Список предметов игрока. Щелчки, колесо, перетаскивание и Q над стопками —
# UI/Inventory/item_transfer.gd (он же переносит между инвентарём и хранилищем)
const ITEM_TRANSFER: GDScript = preload("res://UI/Inventory/item_transfer.gd")

@onready var inventory_item_container: VBoxContainer = %ItemsList
@onready var inventory_item: Resource = preload("res://UI/Inventory/Item/inventory_item.tscn")

@onready var limits_data_icon: TextureRect = get_node("%LimitsData/Icon/TextureRect")
@onready var limits_data_types_label: Label = get_node("%LimitsData/Info/Slots")
@onready var limits_data_items_label: Label = get_node("%LimitsData/Info/Items")
@onready var panel: Control = get_node("MarginContainer/VBoxContainer")

func _ready() -> void:
	EventBus.add_item_to_new_slot.connect(_on_add_item_to_new_slot)
	EventBus.add_item_to_existing_slot.connect(_on_add_item_to_existing_slot)
	EventBus.remove_item_from_existing_slot.connect(_on_remove_item_from_existing_slot)
	EventBus.update_limits_data_label.connect(_on_update_limits_data_label)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)

	GameManager.player_inventory_ui = self

	EventBus.request_limits_labels_info.emit()
	limits_data_icon.texture = load("res://Entities/Objects/Resources/Items/Equipment/Backpack/Backpack.png")
	# Слой переноса стопок рисуется поверх всех окон: последним в слое интерфейса
	var transfer: Control = ITEM_TRANSFER.new()
	transfer.name = "ItemTransfer"
	get_parent().add_child.call_deferred(transfer)

func get_hovered_inv_slot() -> HBoxContainer:
	if not GameManager.is_mouse_in_window:
		return null
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var slots: Array = inventory_item_container.get_children()
	for slot in slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return slot
	return null

# Для переноса мышью: куда можно отпустить стопку
func get_drop_rect() -> Rect2:
	return panel.get_global_rect()

func _on_add_item_to_new_slot(item: String, amount: int) -> void:
	var item_instance: Node = inventory_item.instantiate()
	item_instance.name = item

	inventory_item_container.add_child(item_instance)
	item_instance.set_item(item, amount)
	# Новая строка проявляется, а не выскакивает
	item_instance.modulate.a = 0.0
	item_instance.create_tween().tween_property(item_instance, "modulate:a", 1.0, 0.15)

func _on_add_item_to_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory_item_container.get_node(item)
	item_slot.add_item(amount)

func _on_remove_item_from_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory_item_container.get_node(item)
	item_slot.remove_item(amount)

func _on_update_limits_data_label(current_items_amount: int, current_types_amount: int, default_stacksize: int, max_item_types: int):
	limits_data_types_label.text = str(str(current_types_amount) + "/" + str(max_item_types))
	limits_data_items_label.text = str(str(current_items_amount) + "/" + str(default_stacksize * max_item_types))

# Подсветить постройку, которую сейчас ставим
func _on_build_mode_changed(item: String) -> void:
	for slot in inventory_item_container.get_children():
		slot.modulate = Color(1.0, 0.9, 0.45) if slot.name == item else Color.WHITE
