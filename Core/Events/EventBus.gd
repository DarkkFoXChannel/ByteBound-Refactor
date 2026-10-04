extends Node

# WORLD
signal cell_interaction(mouse_pos: Vector2)
signal cell_dismantle(mouse_pos: Vector2)

# INVENTORY
signal add_item_to_inventory(item: String, amount: int)
signal add_item_to_new_slot(item: String, amount: int)
signal add_item_to_existing_slot(item: String, amount: int)

signal remove_item_from_inventory(item: String, amount: int)
signal remove_item_from_existing_slot(item: String, amount: int)

signal update_limits_data_label(current_items_amount: int, current_types_amount: int, default_stacksize: int, max_item_types: int)
signal request_limits_labels_info
signal inventory_changed

# CRAFTING MENU
signal item_crafted(item: String, amount: int)
signal station_opened(machine: Node)

# BUILDINGS
signal build_mode_requested(item: String)
signal build_mode_changed(item: String)
signal storage_opened(storage: Node)
signal beacon_opened(beacon: Node)
signal network_core_opened(core: Node)
# Окно-список постройки: хранилище шаблонов, вычислительное ядро
signal list_panel_opened(building: Node)
# Верстак дисков (UI/DiskWorkbench)
signal disk_workbench_opened(workbench: Node)
# Окно руки: Keep amount
signal robot_arm_opened(arm: Node)
# Сети пересобраны (поставили или разобрали постройку): старые объекты сетей больше не годятся
signal networks_rebuilt

# UI
signal floating_text_requested(text: String, world_pos: Vector2, color: Color)
signal map_view_changed(is_open: bool)
