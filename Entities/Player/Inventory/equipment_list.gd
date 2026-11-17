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
	if Database.items.get(item, {}).get("Legacy", false):
		return
	var slot: String = Database.items[item]["Slot"]
	equipped_items[slot] = item
