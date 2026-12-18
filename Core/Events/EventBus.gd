extends Node

# WORLD
signal cell_interaction(mouse_pos: Vector2)
signal cell_dismantle(mouse_pos: Vector2)

# INVENTORY
signal add_item_to_inventory(item: String, amount: int)
signal remove_item_from_inventory(item: String, amount: int)
signal inventory_changed
signal loot_collected(item: String, amount: int)
signal drill_delivery
signal arm_delivered(target: String, item: String)

# CRAFTING MENU
signal item_crafted(item: String, amount: int)
signal recipe_completed(recipe: String, amount: int)
signal factory_flow(item: String, made: float, spent: float, source: Building)
signal statistics_requested(energy: bool)
signal station_opened(machine: Node)
signal engineer_item_requested(item: String)

# QUESTS
# Условия задания закрыты, но награда ещё не получена
signal quest_ready(quest: Dictionary)
# Награда получена: задание завершено
signal quest_completed(quest: Dictionary)

# PROGRESSION
# Открылась эра (Database.stages, модуль Progression)
signal stage_opened(stage: String)
signal stage_unlocked(stage: String)

# BUILDINGS
signal build_mode_requested(item: String)
signal build_mode_changed(item: String)
signal storage_opened(storage: Node)
signal beacon_opened(beacon: Node)
signal network_core_opened(core: Node)
# Верстак дисков (UI/DiskWorkbench)
signal disk_workbench_opened(workbench: Node)
# Окно руки: Keep amount
signal robot_arm_opened(arm: Node)
# Принтер или сканер сети: выбрать предмет (UI/NetworkIO)
signal network_io_opened(building: Node)
# Сети пересобраны (поставили или разобрали постройку): старые объекты сетей больше не годятся
signal networks_rebuilt
# Игрок поставил постройку / разобрал её (не загрузка сохранения): для отклика мира (World/Effects)
signal building_placed(building: Node)
signal building_removed(item: String, world_pos: Vector2, size: Vector2i)

# UI
signal floating_text_requested(text: String, world_pos: Vector2, color: Color)
signal map_view_changed(is_open: bool)
