class_name MapGenerator
extends RefCounted

# Остров по шуму. В тайлсете у суши один тайл «полная трава», а берег рисуется
# на клетках воды вокруг неё: тайл берега выбирается по тому, где рядом суша

const WIDTH: int = 72
const HEIGHT: int = 56
const BORDER: int = 4
const SPAWN_CLEAR_RADIUS: int = 3
# Соседи в порядке битов маски берега
const NEIGHBOURS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
]
const PEERING_BITS: Array[int] = [
	TileSet.CELL_NEIGHBOR_RIGHT_SIDE, TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE, TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
	TileSet.CELL_NEIGHBOR_LEFT_SIDE, TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER,
	TileSet.CELL_NEIGHBOR_TOP_SIDE, TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
]
const LAND_TILE: int = -1
# Жилы: [сколько, мин. размер, макс. размер, расстояние от старта до первой жилы]
const VEINS: Dictionary = {
	"Coal Ore": [5, 4, 7, 4],
	"Copper Ore": [4, 4, 7, 5],
	"Rock": [8, 2, 5, 3],
	"Tin Ore": [3, 3, 6, 7],
	"Iron Ore": [4, 4, 7, 9],
	"Gold Ore": [2, 3, 5, 15],
}

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var land: Dictionary[Vector2i, bool] = {}
var occupied: Dictionary[Vector2i, bool] = {}
var center: Vector2i = Vector2i(floori(WIDTH / 2.0), floori(HEIGHT / 2.0))

# Возвращает клетку старта игрока
func generate(map_seed: int, terrain: TileMapLayer, objects: TileMapLayer) -> Vector2i:
	rng.seed = map_seed
	var tiles: Dictionary = _collect_tiles(terrain.tile_set)
	_make_land(map_seed)
	_smooth_land()
	_smooth_land()
	_keep_main_island()
	_fill_lakes()
	_fix_shore(tiles)

	terrain.clear()
	objects.clear()
	_paint_terrain(terrain, tiles)
	_place_objects(objects, map_seed)
	return center

# Маска берега -> варианты тайлов; LAND_TILE -> варианты полной травы
func _collect_tiles(tile_set: TileSet) -> Dictionary:
	var tiles: Dictionary = {}
	var source: TileSetAtlasSource = tile_set.get_source(0)
	for i in source.get_tiles_count():
		var coords: Vector2i = source.get_tile_id(i)
		var tile_data: TileData = source.get_tile_data(coords, 0)
		if tile_data.terrain_set != 0:
			continue
		var key: int = LAND_TILE
		if tile_data.terrain != 0:
			key = 0
			for bit in PEERING_BITS.size():
				if tile_data.get_terrain_peering_bit(PEERING_BITS[bit]) == 0:
					key |= 1 << bit
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append(coords)
	return tiles

func _make_land(map_seed: int) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = 0.05
	noise.fractal_octaves = 4
	for y in range(BORDER, HEIGHT - BORDER):
		for x in range(BORDER, WIDTH - BORDER):
			# Чем дальше от центра, тем меньше шанс суши
			var dx: float = (x - center.x) / (WIDTH * 0.5 - BORDER)
			var dy: float = (y - center.y) / (HEIGHT * 0.5 - BORDER)
			var value: float = noise.get_noise_2d(x, y) * 0.9 + 0.45 - (dx * dx + dy * dy) * 0.95
			if value > 0.0:
				land[Vector2i(x, y)] = true
	for y in range(-5, 6):
		for x in range(-5, 6):
			land[center + Vector2i(x, y)] = true

# Клеточный автомат: убирает одиночные мысы и дырки
func _smooth_land() -> void:
	var result: Dictionary[Vector2i, bool] = {}
	for y in range(BORDER, HEIGHT - BORDER):
		for x in range(BORDER, WIDTH - BORDER):
			var cell: Vector2i = Vector2i(x, y)
			var count: int = 0
			for offset in NEIGHBOURS:
				if land.has(cell + offset):
					count += 1
			if count >= 5 or (land.has(cell) and count >= 4):
				result[cell] = true
	land = result

func _keep_main_island() -> void:
	var island: Dictionary[Vector2i, bool] = {center: true}
	var stack: Array[Vector2i] = [center]
	while not stack.is_empty():
		var cell: Vector2i = stack.pop_back()
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + offset
			if land.has(next) and not island.has(next):
				island[next] = true
				stack.append(next)
	land = island

# Вода, не связанная с морем, становится сушей
func _fill_lakes() -> void:
	var sea: Dictionary[Vector2i, bool] = {Vector2i.ZERO: true}
	var stack: Array[Vector2i] = [Vector2i.ZERO]
	while not stack.is_empty():
		var cell: Vector2i = stack.pop_back()
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + offset
			if next.x < 0 or next.y < 0 or next.x >= WIDTH or next.y >= HEIGHT:
				continue
			if not land.has(next) and not sea.has(next):
				sea[next] = true
				stack.append(next)
	for y in HEIGHT:
		for x in WIDTH:
			if not sea.has(Vector2i(x, y)):
				land[Vector2i(x, y)] = true

# Клетку воды, для которой в тайлсете нет подходящего берега, засыпаем сушей
func _fix_shore(tiles: Dictionary) -> void:
	var changed: bool = true
	while changed:
		changed = false
		for y in HEIGHT:
			for x in WIDTH:
				var cell: Vector2i = Vector2i(x, y)
				if land.has(cell):
					continue
				var mask: int = _get_land_mask(cell)
				if mask != 0 and not tiles.has(mask):
					land[cell] = true
					changed = true

# Чётные биты — стороны: суша в соседней клетке. Нечётные — углы тайла:
# угол касается травы, если суша в любой из трёх клеток у этого угла
func _get_land_mask(cell: Vector2i) -> int:
	var mask: int = 0
	for bit in NEIGHBOURS.size():
		var has_land: bool = land.has(cell + NEIGHBOURS[bit])
		if bit % 2 == 1:
			has_land = has_land or land.has(cell + NEIGHBOURS[bit - 1]) or land.has(cell + NEIGHBOURS[(bit + 1) % 8])
		if has_land:
			mask |= 1 << bit
	return mask

func _paint_terrain(terrain: TileMapLayer, tiles: Dictionary) -> void:
	for y in HEIGHT:
		for x in WIDTH:
			var cell: Vector2i = Vector2i(x, y)
			var key: int = LAND_TILE if land.has(cell) else _get_land_mask(cell)
			if key != 0:
				terrain.set_cell(cell, 0, _pick(tiles[key]))

func _place_objects(objects: TileMapLayer, map_seed: int) -> void:
	# Жилы руды: первая — недалеко от старта, следующие всё дальше
	for object in VEINS:
		var vein: Array = VEINS[object]
		for n in vein[0]:
			var min_distance: float = vein[3] + n * 5.0
			var start: Vector2i = _find_free_cell(min_distance, min_distance + 8.0)
			if start != Vector2i(-1, -1):
				_grow_vein(objects, object, start, rng.randi_range(vein[1], vein[2]))

	# Леса по второму шуму и редкие одиночные деревья и камни
	var forest: FastNoiseLite = FastNoiseLite.new()
	forest.seed = map_seed + 1
	forest.frequency = 0.08
	for cell in land:
		if occupied.has(cell) or _is_near_spawn(cell):
			continue
		var density: float = forest.get_noise_2d(cell.x, cell.y)
		if (density > 0.1 and rng.randf() < 0.55) or rng.randf() < 0.02:
			_put_object(objects, "Tree", cell)
		elif rng.randf() < 0.012:
			_put_object(objects, "Rock", cell)

	# Несколько деревьев у старта гарантированно
	var near_trees: int = 0
	while near_trees < 6:
		var cell: Vector2i = _find_free_cell(4.0, 8.0)
		if cell == Vector2i(-1, -1):
			break
		_put_object(objects, "Tree", cell)
		near_trees += 1

func _grow_vein(objects: TileMapLayer, object: String, start: Vector2i, size: int) -> void:
	var vein: Array[Vector2i] = [start]
	_put_object(objects, object, start)
	var attempts: int = 0
	while vein.size() < size and attempts < 40:
		attempts += 1
		var directions: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
		var next: Vector2i = vein[rng.randi_range(0, vein.size() - 1)] + directions[rng.randi_range(0, 3)]
		if land.has(next) and not occupied.has(next) and not _is_near_spawn(next):
			vein.append(next)
			_put_object(objects, object, next)

func _find_free_cell(min_distance: float, max_distance: float) -> Vector2i:
	for attempt in 200:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf_range(min_distance, max_distance)
		var cell: Vector2i = center + Vector2i(roundi(cos(angle) * distance), roundi(sin(angle) * distance))
		if land.has(cell) and not occupied.has(cell) and not _is_near_spawn(cell):
			return cell
	return Vector2i(-1, -1)

func _put_object(objects: TileMapLayer, object: String, cell: Vector2i) -> void:
	occupied[cell] = true
	objects.set_cell(cell, 0, _pick(Database.objects[object]["Atlas_Coords"]))

func _is_near_spawn(cell: Vector2i) -> bool:
	return absi(cell.x - center.x) <= SPAWN_CLEAR_RADIUS and absi(cell.y - center.y) <= SPAWN_CLEAR_RADIUS

func _pick(variants: Array) -> Vector2i:
	return variants[rng.randi_range(0, variants.size() - 1)]
