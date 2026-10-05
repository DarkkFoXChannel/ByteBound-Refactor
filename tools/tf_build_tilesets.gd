extends SceneTree

# Шаг 2: наборы тайлов на клетку 16 из пака Tiny Factory.
# terrain.tres: источник 0 — Environment_Tileset (трава, вода, украшения трёх краёв), 1 — земля.
# objects.tres: атлас TF_Objects — камни и руда 1x1, деревья 2x3 (рисуются вверх от своей клетки)
const ENV := "res://Tiny Factory/Assets/Tileset & Environment/"

func _initialize() -> void:
	var terrain: TileSet = TileSet.new()
	terrain.tile_size = Vector2i(16, 16)
	var environment: TileSetAtlasSource = TileSetAtlasSource.new()
	environment.texture = load(ENV + "Environment_Tileset.png")
	environment.texture_region_size = Vector2i(16, 16)
	for y in 21:
		for x in 12:
			environment.create_tile(Vector2i(x, y))
	terrain.add_source(environment, 0)
	var ground: TileSetAtlasSource = TileSetAtlasSource.new()
	ground.texture = load(ENV + "Ground_Tile.png")
	ground.texture_region_size = Vector2i(16, 16)
	ground.create_tile(Vector2i.ZERO)
	terrain.add_source(ground, 1)
	print("terrain: ", ResourceSaver.save(terrain, "res://World/Tiles/terrain.tres"))

	var objects: TileSet = TileSet.new()
	objects.tile_size = Vector2i(16, 16)
	objects.add_physics_layer()
	objects.set_physics_layer_collision_layer(0, 1)
	var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
	atlas.texture = load("res://World/Tiles/Art/TF_Objects.png")
	atlas.texture_region_size = Vector2i(16, 16)
	objects.add_source(atlas, 0)
	# Камни: тело — нижние две трети картинки. Ряд 4 (руда с вкраплениями) — 5 видов
	for y in 5:
		for x in 5 if y == 4 else 3:
			var coords: Vector2i = Vector2i(x, y)
			atlas.create_tile(coords)
			var data: TileData = atlas.get_tile_data(coords, 0)
			data.y_sort_origin = 4
			data.add_collision_polygon(0)
			data.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-6, -3), Vector2(6, -3), Vector2(7, 5), Vector2(-7, 5)]))
	# Деревья: картинка 32x48 стоит стволом на своей клетке, сталкивается только ствол
	for index in 4:
		var coords: Vector2i = Vector2i(3 + index * 2, 0)
		atlas.create_tile(coords, Vector2i(2, 3))
		var data: TileData = atlas.get_tile_data(coords, 0)
		data.texture_origin = Vector2i(0, 16)
		data.y_sort_origin = 6
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-4, 2), Vector2(4, 2), Vector2(4, 7), Vector2(-4, 7)]))
	print("objects: ", ResourceSaver.save(objects, "res://World/Tiles/objects.tres"))
	quit()
