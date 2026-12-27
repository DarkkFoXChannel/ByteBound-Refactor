class_name MapGenerator
extends RefCounted

const CORNER_TILES: Dictionary = {
	15: Vector2i(1, 1), 8: Vector2i(0, 0), 12: Vector2i(1, 0), 4: Vector2i(2, 0), 10: Vector2i(0, 1), 5: Vector2i(2, 1),
	2: Vector2i(0, 2), 3: Vector2i(1, 2), 1: Vector2i(2, 2), 7: Vector2i(3, 0), 11: Vector2i(4, 0), 13: Vector2i(3, 1),
	14: Vector2i(4, 1), 9: Vector2i(3, 2), 6: Vector2i(4, 2),
}
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
const GRASS_ORIGIN: Vector2i = Vector2i(0, 0)
const WATER_ORIGIN: Vector2i = Vector2i(0, 3)
const GRASS_DECOR: Array[Vector2i] = [Vector2i(10, 0), Vector2i(11, 0), Vector2i(10, 1), Vector2i(11, 1)]
const DIRT_DECOR: Array[Vector2i] = [Vector2i(10, 2), Vector2i(11, 2), Vector2i(10, 3)]
const ENVIRONMENT_SOURCE: int = 0
const GROUND_SOURCE: int = 1

var width: int = WorldConfig.SIZE_MEDIUM.x
var height: int = WorldConfig.SIZE_MEDIUM.y
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var land: Dictionary[Vector2i, bool] = {}
var dirt: Dictionary[Vector2i, bool] = {}
var occupied: Dictionary[Vector2i, bool] = {}
var deposit_occupied: Dictionary[Vector2i, bool] = {}
var deposits: Dictionary[Vector2i, String] = {}
var deposit_reserves: Dictionary[Vector2i, int] = {}
var center: Vector2i = Vector2i(floori(width / 2.0), floori(height / 2.0))
var decor_chance: float = 0.0

var map_size_key: String = "medium"
var deposit_density_key: String = "normal"
var deposit_size_key: String = "normal"
var reserve_mode_key: String = "normal"
var forest_density_key: String = "normal"

func _init(map_size: Vector2i = WorldConfig.SIZE_MEDIUM) -> void:
	width = map_size.x
	height = map_size.y
	center = Vector2i(floori(width / 2.0), floori(height / 2.0))

func apply_settings(settings: Dictionary) -> void:
	map_size_key = settings.get("size", "medium")
	deposit_density_key = settings.get("density", "normal")
	deposit_size_key = settings.get("deposit_size", "normal")
	reserve_mode_key = settings.get("reserve", "normal")
	forest_density_key = settings.get("forest", "normal")
	var dim: Vector2i = WorldConfig.SIZES.get(map_size_key, WorldConfig.SIZE_MEDIUM)
	width = dim.x
	height = dim.y
	center = Vector2i(floori(width / 2.0), floori(height / 2.0))

func generate(map_seed: int, layers: Dictionary, settings: Dictionary = {}) -> Vector2i:
	apply_settings(settings)
	generate_terrain(map_seed, settings)
	decor_chance = 1.0
	for layer in layers.values():
		layer.clear()
	paint(layers, Rect2i(-WorldConfig.SEA_MARGIN, -WorldConfig.SEA_MARGIN, width + WorldConfig.SEA_MARGIN * 2, height + WorldConfig.SEA_MARGIN * 2))
	_place_objects(layers["Objects"], map_seed)
	return center

func generate_terrain(map_seed: int, settings: Dictionary = {}) -> void:
	apply_settings(settings)
	
	for attempt in 30:
		rng.seed = map_seed + attempt * 10007
		land.clear()
		dirt.clear()
		occupied.clear()
		deposit_occupied.clear()
		deposits.clear()
		deposit_reserves.clear()
		
		_make_land(map_seed + attempt * 10007)
		_smooth_land()
		_smooth_land()
		_keep_main_island()
		_fill_lakes()
		_make_dirt(map_seed + 2 + attempt * 10007)
		_place_deposit_patches(map_seed + 1 + attempt * 10007)
		
		var placed_types: Dictionary = {}
		for cell in deposits:
			placed_types[deposits[cell]] = true
		var missing: bool = false
		for deposit_name in WorldConfig.DEPOSITS:
			if not placed_types.has(deposit_name):
				missing = true
				break
		if not missing and not deposits.is_empty():
			break

func _make_land(map_seed: int) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = 0.015 if width >= 512 else 0.02 if width >= 384 else 0.025
	noise.fractal_octaves = 4
	for y in range(WorldConfig.BORDER, height - WorldConfig.BORDER + 1):
		for x in range(WorldConfig.BORDER, width - WorldConfig.BORDER + 1):
			var dx: float = (x - center.x) / (width * 0.5 - WorldConfig.BORDER)
			var dy: float = (y - center.y) / (height * 0.5 - WorldConfig.BORDER)
			var dist_sq: float = dx * dx + dy * dy
			var value: float = noise.get_noise_2d(x, y) * 0.75 + 0.40 - dist_sq * 0.75
			if value > 0.0:
				land[Vector2i(x, y)] = true
	for y in range(-12, 13):
		for x in range(-12, 13):
			land[center + Vector2i(x, y)] = true

func _smooth_land() -> void:
	var result: Dictionary[Vector2i, bool] = {}
	for y in range(WorldConfig.BORDER, height - WorldConfig.BORDER + 1):
		for x in range(WorldConfig.BORDER, width - WorldConfig.BORDER + 1):
			var point: Vector2i = Vector2i(x, y)
			var count: int = 0
			for offset in [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
				if land.has(point + offset):
					count += 1
			if count >= 5 or (land.has(point) and count >= 4):
				result[point] = true
	land = result

func _keep_main_island() -> void:
	var island: Dictionary[Vector2i, bool] = {center: true}
	var stack: Array[Vector2i] = [center]
	while not stack.is_empty():
		var point: Vector2i = stack.pop_back()
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = point + offset
			if land.has(next) and not island.has(next):
				island[next] = true
				stack.append(next)
	land = island

func _fill_lakes() -> void:
	var sea: Dictionary[Vector2i, bool] = {Vector2i.ZERO: true}
	var stack: Array[Vector2i] = [Vector2i.ZERO]
	while not stack.is_empty():
		var point: Vector2i = stack.pop_back()
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = point + offset
			if next.x < 0 or next.y < 0 or next.x > width or next.y > height:
				continue
			if not land.has(next) and not sea.has(next):
				sea[next] = true
				stack.append(next)
	for y in height + 1:
		for x in width + 1:
			if not sea.has(Vector2i(x, y)):
				land[Vector2i(x, y)] = true

func _make_dirt(map_seed: int) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = map_seed + 2
	noise.frequency = 0.07
	for point in land:
		if noise.get_noise_2d(point.x, point.y) > 0.38 and not _is_near_spawn(point) and _is_inland(point):
			dirt[point] = true

func _is_inland(point: Vector2i) -> bool:
	for y in range(-2, 3):
		for x in range(-2, 3):
			if not land.has(point + Vector2i(x, y)):
				return false
	return true

func paint(layers: Dictionary, rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var water_mask: int = _get_mask(cell, func(point: Vector2i) -> bool: return not land.has(point))
			if water_mask != 0:
				layers["Water"].set_cell(cell, ENVIRONMENT_SOURCE, WATER_ORIGIN + CORNER_TILES[water_mask])
			if water_mask == 15:
				continue
			layers["Ground"].set_cell(cell, GROUND_SOURCE, Vector2i.ZERO)
			var grass_mask: int = _get_mask(cell, func(point: Vector2i) -> bool: return not dirt.has(point))
			if grass_mask != 0:
				layers["Grass"].set_cell(cell, ENVIRONMENT_SOURCE, GRASS_ORIGIN + CORNER_TILES[grass_mask])
			if water_mask == 0 and rng.randf() < decor_chance * (0.03 if grass_mask == 15 else 0.08 if grass_mask == 0 else 0.0):
				var decor: Array[Vector2i] = GRASS_DECOR if grass_mask == 15 else DIRT_DECOR
				layers["Decor"].set_cell(cell, ENVIRONMENT_SOURCE, decor[rng.randi_range(0, decor.size() - 1)])

func _get_mask(cell: Vector2i, is_set: Callable) -> int:
	var mask: int = 0
	for bit in CORNERS.size():
		if is_set.call(cell + CORNERS[bit]):
			mask |= 1 << bit
	return mask

func is_land_cell(cell: Vector2i) -> bool:
	for corner in CORNERS:
		if not land.has(cell + corner):
			return false
	return true

func _place_objects(objects: TileMapLayer, map_seed: int) -> void:
	var forest: FastNoiseLite = FastNoiseLite.new()
	forest.seed = map_seed + 1
	forest.frequency = 0.04
	var forest_mult: float = WorldConfig.FOREST_MULTIPLIERS.get(forest_density_key, 1.0)
	for y in height:
		for x in width:
			var cell: Vector2i = Vector2i(x, y)
			if not is_land_cell(cell) or occupied.has(cell) or deposit_occupied.has(cell) or _is_near_spawn(cell):
				continue
			var density: float = forest.get_noise_2d(cell.x, cell.y)
			if (density > 0.1 and rng.randf() < 0.3 * forest_mult) or rng.randf() < 0.008 * forest_mult:
				_put_object(objects, "Tree", cell)
			elif rng.randf() < 0.004:
				_put_object(objects, "Rock", cell)

	var near_trees: int = 0
	while near_trees < 10:
		var cell: Vector2i = _find_free_cell(8.0, 16.0)
		if cell == Vector2i(-1, -1):
			break
		_put_object(objects, "Tree", cell)
		near_trees += 1

func _place_deposit_patches(map_seed: int) -> void:
	var density_mult: float = WorldConfig.DENSITY_MULTIPLIERS.get(deposit_density_key, 1.0)
	var size_mult: float = WorldConfig.SIZE_MULTIPLIERS.get(deposit_size_key, 1.0)
	for deposit_name in WorldConfig.DEPOSITS:
		var config: Dictionary = WorldConfig.DEPOSITS[deposit_name]
		var count: int = roundi(config["count"] * density_mult)
		var min_size: int = roundi(config["patch_size"][0] * size_mult)
		var max_size: int = roundi(config["patch_size"][1] * size_mult)
		for i in count:
			_place_single_patch(deposit_name, min_size, max_size)

func _place_single_patch(deposit_name: String, min_size: int, max_size: int) -> void:
	for attempt in 200:
		var start: Vector2i = _find_random_land_cell_for_patch()
		if start == Vector2i(-1, -1):
			continue
		
		var target_size: int = rng.randi_range(min_size, max_size)
		var patch_cells: Array[Vector2i] = [start]
		var patch_dict: Dictionary[Vector2i, bool] = {start: true}
		var frontier: Array[Vector2i] = [start]
		
		while patch_cells.size() < target_size and not frontier.is_empty():
			var base: Vector2i = frontier.pick_random()
			var offset: Vector2i = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT].pick_random()
			var cell: Vector2i = base + offset
			if not patch_dict.has(cell) and is_land_cell(cell) and not deposit_occupied.has(cell) and not _is_near_spawn(cell):
				patch_dict[cell] = true
				patch_cells.append(cell)
				frontier.append(cell)
			else:
				if rng.randf() < 0.25:
					frontier.erase(base)
					
		if patch_cells.size() >= int(min_size * 0.6):
			for cell in patch_cells:
				deposits[cell] = deposit_name
				deposit_reserves[cell] = _calculate_reserve()
				deposit_occupied[cell] = true
				for y in range(-2, 3):
					for x in range(-2, 3):
						deposit_occupied[cell + Vector2i(x, y)] = true
			return

func _calculate_reserve() -> int:
	match reserve_mode_key:
		"low":
			return WorldConfig.RESERVE_LOW
		"high":
			return WorldConfig.RESERVE_HIGH
		"infinite":
			return WorldConfig.RESERVE_INFINITE
		_:
			return roundi(WorldConfig.RESERVE_NORMAL * rng.randf_range(0.75, 1.25))

func _find_random_land_cell_for_patch() -> Vector2i:
	for attempt in 200:
		var x: int = rng.randi_range(WorldConfig.BORDER + 20, width - WorldConfig.BORDER - 20)
		var y: int = rng.randi_range(WorldConfig.BORDER + 20, height - WorldConfig.BORDER - 20)
		var cell: Vector2i = Vector2i(x, y)
		if is_land_cell(cell) and not deposit_occupied.has(cell) and not _is_near_spawn(cell):
			return cell
	return Vector2i(-1, -1)

func _find_free_cell(min_distance: float, max_distance: float) -> Vector2i:
	for attempt in 200:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf_range(min_distance, max_distance)
		var cell: Vector2i = center + Vector2i(roundi(cos(angle) * distance), roundi(sin(angle) * distance))
		if is_land_cell(cell) and not occupied.has(cell) and not deposit_occupied.has(cell) and not _is_near_spawn(cell):
			return cell
	return Vector2i(-1, -1)

func _put_object(objects: TileMapLayer, object: String, cell: Vector2i) -> void:
	occupied[cell] = true
	objects.set_cell(cell, 0, _pick(Database.objects[object]["Atlas_Coords"]))

func _is_near_spawn(cell: Vector2i) -> bool:
	return absi(cell.x - center.x) <= WorldConfig.SPAWN_CLEAR_RADIUS and absi(cell.y - center.y) <= WorldConfig.SPAWN_CLEAR_RADIUS

func _pick(variants: Array) -> Vector2i:
	return variants[rng.randi_range(0, variants.size() - 1)]
