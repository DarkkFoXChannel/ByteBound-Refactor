extends Node2D

@onready var gather_layer: TileMapLayer = get_node("GatherableLayer")

func _ready() -> void:
	EventBus.cell_interaction.connect(_on_cell_interaction)

func _process(_delta: float) -> void:
	pass

func _on_cell_interaction(mouse_pos):
	var map_mouse_pos: Vector2i = gather_layer.local_to_map(mouse_pos)
	var hovered_cell_atlas_coords: Vector2i = gather_layer.get_cell_atlas_coords(map_mouse_pos)

	var objects: Array = Database.objects.keys()
	for object in objects:
		var object_data: Dictionary = Database.objects[object]
		var drop: String = object_data["Drop"]
		var database_drop_amount: Array = object_data["Drop_Amount"]

		var min_drop: int = database_drop_amount[0]
		var max_drop: int = database_drop_amount[1]
		var drop_amount: int = randi_range(min_drop, max_drop)

		for atlas_coords in object_data["Atlas_Coords"]:
			if atlas_coords == hovered_cell_atlas_coords:
				
				# Если is_amount_full - нельзя поднимать ничего
				if GameManager.player.inventory.is_amount_full:
					return
				
				if GameManager.player.inventory.is_types_full:
					if GameManager.player.inventory.inventory_list.has(drop):
						pass
					else: return
				EventBus.add_item_to_inventory.emit(drop, drop_amount)

				#TODO: 	Когда дроп будет выпадать в мир, удаление объекта переместить 
				#		выше эмитирования сигнала, чтобы объект всё равно удалялся
				gather_layer.set_cell(map_mouse_pos, -1)

# Если is_types_full - поднимать можно только тот же предмет, что уже есть
