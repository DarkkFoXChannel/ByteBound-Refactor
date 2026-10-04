class_name PatternProvider
extends Building

# Хранит закодированные шаблоны рецептов для автокрафта своей сети данных.
# По F открывается список (окно списка: get_panel_* и on_panel_*)

@export var capacity: int = 9

var patterns: Array[String] = []

func interact() -> void:
	EventBus.list_panel_opened.emit(self)

func can_interact() -> bool:
	return true

func has_free_slot() -> bool:
	return patterns.size() < capacity

func get_contents() -> Dictionary:
	return {"Blank Pattern": patterns.size()} if not patterns.is_empty() else {}

func get_info() -> String:
	return "%s\n%d / %d patterns" % [item_name, patterns.size(), capacity]

func get_panel_title() -> String:
	return item_name

func get_panel_subtitle() -> String:
	return "%d / %d patterns   Encode them in a crafting menu linked to the network" % [patterns.size(), capacity]

func get_panel_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for recipe in patterns:
		var station: String = Database.craftings[recipe]["Station"]
		rows.append({
			Icon = Database.get_recipe_icon(recipe),
			Text = "%s   (%s)" % [Database.get_recipe_title(recipe), "Assembler" if station == "Hand" else station],
			Action = "Remove",
		})
	return rows

# Убрать шаблон: чистый шаблон возвращается в инвентарь, а если там нет места — в сеть
func on_panel_row_action(index: int) -> void:
	var inventory: Node = GameManager.player.inventory
	if inventory.get_free_space("Blank Pattern") > 0:
		EventBus.add_item_to_inventory.emit("Blank Pattern", 1)
	elif is_data_online() and data_network.put("Blank Pattern", 1) == 1:
		pass
	else:
		GameManager.show_text("No space for the pattern", global_position, GameManager.TEXT_BAD)
		return
	patterns.remove_at(index)

func get_panel_footer() -> String:
	return ""

func on_panel_footer() -> void:
	pass

func get_save_data() -> Dictionary:
	return {Patterns = patterns}

func load_save_data(data: Dictionary) -> void:
	# Рецепт могли убрать из игры (Servo) — его шаблон пропадает
	patterns.assign(data.get("Patterns", []).filter(func(recipe: String) -> bool: return Database.craftings.has(recipe)))
