extends Node

# Слот -> название надетого предмета ("" — пусто)
var equipped_items: Dictionary = {
	Head = "",
	Chest = "",
	Legs = "",
	Boots = "",
	Back = "",
	Wrist = "",
}

func is_equipped(item: String) -> bool:
	return equipped_items.values().has(item)

# Старый предмет из слота пропадает, его бонусы снимаются
func equip(item: String) -> void:
	var slot: String = Database.items[item]["Slot"]
	if equipped_items[slot] != "":
		_apply_stats(equipped_items[slot], -1)
	equipped_items[slot] = item
	_apply_stats(item, 1)

func _apply_stats(item: String, direction: int) -> void:
	var stats: Dictionary = Database.items[item].get("Stats", {})
	if stats.has("Add_Slots"):
		GameManager.player.inventory.max_item_types += stats["Add_Slots"] * direction
	EventBus.request_limits_labels_info.emit()
