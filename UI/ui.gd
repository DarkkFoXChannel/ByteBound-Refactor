extends CanvasLayer

@onready var inventory: VBoxContainer = %ItemsList
@onready var inventory_item = preload("res://UI/Inventory/Item/inventory_item.tscn")

func _ready() -> void:
	EventBus.add_item_to_new_slot.connect(_on_add_item_to_new_slot)
	EventBus.add_item_to_existing_slot.connect(_on_add_item_to_existing_slot)
	EventBus.remove_item_from_existing_slot.connect(_on_remove_item_from_existing_slot)

func _on_add_item_to_new_slot(item: String, amount: int) -> void:
	var item_instance: Node = inventory_item.instantiate()
	item_instance.name = item

	inventory.add_child(item_instance)
	item_instance.set_item(item, amount)

func _on_add_item_to_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory.get_node(item)
	item_slot.add_item(amount)

func _on_remove_item_from_existing_slot(item: String, amount: int) -> void:
	var item_slot = inventory.get_node(item)
	item_slot.remove_item(amount)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("drop_item"):
		var drop_amount: int = 0
		var hovered_slot: HBoxContainer = get_hovered_inv_slot()
		if hovered_slot:
			var hovered_slot_item_amount = int(hovered_slot.amount)
			var stacksize = Database.items[hovered_slot.name]["Stacksize"]
			drop_amount = 1
			if Input.is_key_pressed(KEY_CTRL):
				drop_amount = stacksize
				if hovered_slot_item_amount < stacksize:
					drop_amount = hovered_slot_item_amount
			EventBus.remove_item_from_inventory.emit(hovered_slot.name, drop_amount)

func get_hovered_inv_slot() -> HBoxContainer:
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var slots: Array = inventory.get_children()
	for slot in slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return slot
	return null
