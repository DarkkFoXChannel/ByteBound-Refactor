extends Control

@onready var inventory_item_container: VBoxContainer = %ItemsList
@onready var inventory_item: Resource = preload("res://UI/Inventory/Item/inventory_item.tscn")

@onready var limits_data_icon: TextureRect = get_node("%LimitsData/Icon/TextureRect")
@onready var limits_data_types_label: Label = get_node("%LimitsData/Info/Slots")
@onready var limits_data_items_label: Label = get_node("%LimitsData/Info/Items")

func _ready() -> void:
	EventBus.add_item_to_new_slot.connect(_on_add_item_to_new_slot)
	EventBus.add_item_to_existing_slot.connect(_on_add_item_to_existing_slot)
	EventBus.remove_item_from_existing_slot.connect(_on_remove_item_from_existing_slot)
	EventBus.update_limits_data_label.connect(_on_update_limits_data_label)

	GameManager.player_inventory_ui = self

	EventBus.request_limits_labels_info.emit()
	limits_data_icon.texture = load("res://Entities/Objects/Resources/Items/Equipment/Backpack/Backpack.png")

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("drop_item"):
		var drop_amount: int = 0
		var hovered_slot: HBoxContainer = get_hovered_inv_slot()

		if hovered_slot:
			var hovered_slot_item_amount: int = int(hovered_slot.amount)
			var stacksize: int = Database.items[hovered_slot.name]["Stacksize"]
			drop_amount = 1

			if Input.is_key_pressed(KEY_CTRL):
				drop_amount = stacksize

				if Input.is_key_pressed(KEY_SHIFT) || hovered_slot_item_amount < stacksize:
					drop_amount = hovered_slot_item_amount
			
			EventBus.remove_item_from_inventory.emit(hovered_slot.name, drop_amount)

func get_hovered_inv_slot() -> HBoxContainer:
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var slots: Array = inventory_item_container.get_children()
	for slot in slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return slot
	return null

func _on_add_item_to_new_slot(item: String, amount: int) -> void:
	var item_instance: Node = inventory_item.instantiate()
	item_instance.name = item

	inventory_item_container.add_child(item_instance)
	item_instance.set_item(item, amount)

func _on_add_item_to_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory_item_container.get_node(item)
	item_slot.add_item(amount)

func _on_remove_item_from_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory_item_container.get_node(item)
	item_slot.remove_item(amount)

func _on_update_limits_data_label(current_items_amount: int, current_types_amount: int, default_stacksize: int, max_item_types: int):
	limits_data_types_label.text = str(str(current_types_amount) + "/" + str(max_item_types))
	limits_data_items_label.text = str(str(current_items_amount) + "/" + str(default_stacksize * max_item_types))

