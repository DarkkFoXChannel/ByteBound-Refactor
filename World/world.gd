extends Node2D

@onready var gather_layer: TileMapLayer = $GatherableLayer

func _ready() -> void:
	EventBus.cell_interaction.connect(_on_cell_interaction)

func _process(_delta: float) -> void:
	pass

func _on_cell_interaction(mouse_pos):
	var map_mouse_pos = gather_layer.local_to_map(mouse_pos)
	var hovered_cell_atlas_coords = gather_layer.get_cell_atlas_coords(map_mouse_pos)

	var objects = Database.objects.keys()
	for object in objects:
		var object_data = Database.objects[object]
		var drop = object_data["Drop"]
		var database_drop_amount = object_data["Drop_Amount"]

		var min_drop = database_drop_amount[0]
		var max_drop = database_drop_amount[1]
		var drop_amount = randi_range(min_drop, max_drop)

		for atlas_coords in object_data["Atlas_Coords"]:
			if atlas_coords == hovered_cell_atlas_coords:
				prints(
				"Объект: ", object, \
				"Дроп: ", drop, \
				"Кол-во дропа: ", drop_amount
				)
				# TODO: Сигнал на объект
				# TODO: Сигнал на дроп
				# TODO: Сигнал на количество дропа
				EventBus.add_drop_to_inventory.emit(drop, drop_amount)
				gather_layer.set_cell(map_mouse_pos, -1)
