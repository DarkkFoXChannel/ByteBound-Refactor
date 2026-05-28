extends Node

# WORLD
signal cell_interaction(coords: Vector2i)

# INVENTORY
signal add_item_to_inventory(item: String, amount: int)
signal add_item_to_new_slot(item: String, amount: int)
signal add_item_to_existing_slot(item: String, amount: int)

signal remove_item_from_inventory(item: String, amount: int)
signal remove_item_from_existing_slot(item: String, amount: int)

signal update_limits_data_label(current_items_amount: int, current_types_amount: int, default_stacksize: int, max_item_types: int)
signal request_limits_labels_info

# CRAFTING MENU
signal item_crafted(slot, item)