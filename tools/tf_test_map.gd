extends SceneTree

# Нарисованная карта для тестов (world.tscn, use_generated_map = false) на клетке 16: прежняя карта
# 25x19 клеток по 32, каждая клетка — блок 2x2, объекты — в его правой нижней клетке (там центр
# старой клетки). Пишет данные слоёв
# в base64 для world.tscn
const OLD_ROWS: Array[String] = [
	"sssssssssssssssssssssssss",
	"s.TTTT.RRRR.CCCC.uuuu...s",
	"s.TTTT.RRRR.CCCC.uuuu...s",
	"s.TTTT.RRRR.CCCC.uuuu...s",
	"s.TTTT.RRRR.CCCC.uuuu...s",
	"s.......................s",
	"s.TTTT.nnnn.iiii.gggg...s",
	"s.TTTT.nnnn.iiii.gggg...s",
	"s.TTTT.nnnn.iiii.gggg...s",
	"s.TTTT.nnnn.iiii.gggg...s",
	"s.......................s",
	"s......nnnn.iiii.gggg...s",
	"s......nnnn.iiii.gggg...s",
	"s......nnnn.iiii.gggg...s",
	"s.......................s",
	"s......RRRR.CCCC.uuuu...s",
	"s......RRRR.CCCC.uuuu...s",
	"s......RRRR.CCCC.uuuu...s",
	"sssssssssssssssssssssssss",
]
const OBJECT_TILES: Dictionary = {
	"T": Vector2i(3, 0), "R": Vector2i(0, 0), "C": Vector2i(0, 1), "u": Vector2i(0, 3),
	"n": Vector2i(1, 4), "i": Vector2i(0, 2), "g": Vector2i(0, 4),
}

func _initialize() -> void:
	var terrain_set: TileSet = load("res://World/Tiles/terrain.tres")
	var layers: Dictionary = {}
	for layer_name in ["Ground", "Grass", "Decor", "Water", "Objects"]:
		var layer: TileMapLayer = TileMapLayer.new()
		layer.tile_set = load("res://World/Tiles/objects.tres") if layer_name == "Objects" else terrain_set
		layers[layer_name] = layer
	var generator: RefCounted = load("res://World/map_generator.gd").new()
	# Суша — углы клеток 2..47 x 2..35
	for y in range(2, 37):
		for x in range(2, 49):
			generator.land[Vector2i(x, y)] = true
	generator.paint(layers, Rect2i(-12, -12, 74, 62))
	for y in OLD_ROWS.size():
		for x in OLD_ROWS[y].length():
			var letter: String = OLD_ROWS[y][x]
			if OBJECT_TILES.has(letter):
				layers["Objects"].set_cell(Vector2i(x, y) * 2 + Vector2i.ONE, 0, OBJECT_TILES[letter])
	var out: String = OS.get_environment("OUT_FILE")
	var file: FileAccess = FileAccess.open(out, FileAccess.WRITE)
	for layer_name in layers:
		file.store_line("%s=%s" % [layer_name, Marshalls.raw_to_base64(layers[layer_name].tile_map_data)])
	file.close()
	print("used ground ", layers["Ground"].get_used_rect(), " objects ", layers["Objects"].get_used_cells().size())
	for layer in layers.values():
		layer.free()
	quit()
