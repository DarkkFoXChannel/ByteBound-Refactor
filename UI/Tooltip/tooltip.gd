extends MarginContainer

# Подсказка у курсора: предмет в инвентаре, постройка или объект в мире

@onready var label: Label = get_node("MarginContainer/Label")

func _ready() -> void:
	visible = false

# На паузе _process не идёт — не оставляем подсказку висеть под меню
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		visible = false

func _process(_delta: float) -> void:
	var text: String = _get_hover_text()
	visible = text != ""
	if not visible:
		return
	label.text = text
	reset_size()
	var screen_size: Vector2 = get_viewport_rect().size
	var tooltip_pos: Vector2 = get_viewport().get_mouse_position() + Vector2(18.0, 18.0)
	tooltip_pos.x = minf(tooltip_pos.x, screen_size.x - size.x - 4.0)
	tooltip_pos.y = minf(tooltip_pos.y, screen_size.y - size.y - 4.0)
	position = tooltip_pos.round()

func _get_hover_text() -> String:
	# Курсор за окном: его последняя позиция ничего не значит
	if not GameManager.is_mouse_in_window:
		return ""
	var slot: Control = GameManager.player_inventory_ui.get_hovered_inv_slot()
	if slot:
		var item: String = slot.name
		var hint: String = ""
		if GameManager.storage_panel.is_open():
			hint = "\nLMB  store"
		elif Database.items[item]["Type"] == "Building":
			hint = "\nLMB  build"
		return item + hint + "\nQ  drop   Ctrl+Q  drop stack"
	var stored_item: String = GameManager.storage_panel.get_hovered_item()
	if stored_item != "":
		return stored_item + "\nLMB  take"

	var buildings: Node2D = GameManager.buildings
	if GameManager.is_mouse_over_ui() or buildings.build_item != "":
		return ""
	var cell: Vector2i = buildings.get_mouse_cell()
	# Свои постройки видно издалека, а ресурсы — только в пределах дотягивания,
	# чтобы подсказка не работала как радар
	var is_near: bool = GameManager.is_in_reach(buildings.terrain.map_to_local(cell))
	var building: Building = buildings.get_building(cell)
	if building:
		return building.get_info() + _get_cable_line(building) + ("\nF  use   X  dismantle" if is_near else "")
	var object: String = buildings.get_parent().get_object_at(cell)
	if object != "" and is_near:
		var max_health: float = Database.objects[object].get("Health", 1)
		var health: float = buildings.get_parent().get_object_health(cell)
		var health_text: String = "  %d/%d" % [ceili(health), roundi(max_health)] if health < max_health else ""
		return object + health_text + "\nLMB  break"
	return ""

# Постройка подключается только проводом на своей клетке — показываем, какой он
func _get_cable_line(building: Building) -> String:
	if building is Cable or not (building.is_power_node or building.is_data_node or building.is_data_endpoint):
		return ""
	var cable: Cable = GameManager.buildings.get_cable(building.cell)
	return "\nCable: %s" % cable.item_name if cable else "\nNo cable under it"
