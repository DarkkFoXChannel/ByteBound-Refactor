extends Node

# WORLD
signal cell_interaction(coords: Vector2i)

# INVENTORY
signal add_item_to_inventory(item: String, amount: int)
signal add_item_to_new_slot(item: String, amount: int)
signal add_item_to_existing_slot(item: String, amount: int)

signal remove_item_from_inventory(item: String, amount: int)
signal remove_item_from_existing_slot(item: String, amount: int)
