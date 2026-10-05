class_name MapGenerator
extends RefCounted

# Остров по шуму. Суша и трава заданы в углах клеток, а плитка клетки выбирается по её четырём
# углам: у травы и воды пака Tiny Factory есть плитки на все 16 сочетаний (набор 3x3, внутренние
# углы и две диагонали). Под всем — земля, поверх неё трава с проплешинами, сверху вода

const WIDTH: int = 144
const HEIGHT: int = 112
const BORDER: int = 8
# Море вокруг острова рисуется плитками воды на столько клеток, дальше — цвет фона
const SEA_MARGIN: int = 40
const SPAWN_CLEAR_RADIUS: int = 6
# Залежи (Database.deposits): [сколько, мин. размер, макс. размер, расстояние от старта до первой].
# Поверх части клеток залежи — глыбы той же руды (BOULDER_CHANCE): их ломают руками, бур на них не встанет
const VEINS: Dictionary = {
	"Coal Deposit": [5, 24, 40, 8],
	"Copper Deposit": [4, 24, 40, 10],
	"Stone Deposit": [5, 16, 30, 6],
	"Tin Deposit": [3, 20, 32, 14],
	"Iron Deposit": [4, 24, 40, 18],
	"Gold Deposit": [2, 16, 26, 30],
}
const BOULDER_CHANCE: float = 0.35
# Плитки Environment_Tileset: начало набора травы и воды; маска углов (1 — левый верхний,
# 2 — правый верхний, 4 — левый нижний, 8 — правый нижний) -> плитка в наборе
const GRASS_ORIGIN: Vector2i = Vector2i(0, 0)
const WATER_ORIGIN: Vector2i = Vector2i(0, 3)
const CORNER_TILES: Dictionary = {
	15: Vector2i(1, 1), 8: Vector2i(0, 0), 12: Vector2i(1, 0), 4: Vector2i(2, 0), 10: Vector2i(0, 1), 5: Vector2i(2, 1),
	2: Vector2i(0, 2), 3: Vector2i(1, 2), 1: Vector2i(2, 2), 7: Vector2i(3, 0), 11: Vector2i(4, 0), 13: Vector2i(3, 1),
	14: Vector2i(4, 1), 9: Vector2i(3, 2), 6: Vector2i(4, 2),
}
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
const GRASS_DECOR: Array[Vector2i] = [Vector2i(10, 0), Vector2i(11, 0), Vector2i(10, 1), Vector2i(11, 1)]
const DIRT_DECOR: Array[Vector2i] = [Vector2i(10, 2), Vector2i(11, 2), Vector2i(10, 3)]
const ENVIRONMENT_SOURCE: int = 0
const GROUND_SOURCE: int = 1

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
# Углы клеток: суша и земля без травы
var land: Dictionary[Vector2i, bool] = {}
var dirt: Dictionary[Vector2i, bool] = {}
var occupied: Dictionary[Vector2i, bool] = {}
# Залежи: клетка -> название из Database.deposits; их кладёт на свой слой мир (World/Deposits)
var deposits: Dictionary[Vector2i, String] = {}
var center: Vector2i = Vector2i(floori(WIDTH / 2.0), floori(HEIGHT / 2.0))
var decor_chance: float = 0.0

# layers: Ground, Grass, Decor, Water, Objects. Возвращает клетку старта игрока
func generate(map_seed: int, layers: Dictionary) -> Vector2i:
	rng.seed = map_seed
	_make_land(map_seed)
	_smooth_land()
	_smooth_land()
	_keep_main_island()
	_fill_lakes()
	_make_dirt(map_seed)
	decor_chance = 1.0
	for layer in layers.values():
		layer.clear()
	paint(layers, Rect2i(-SEA_MARGIN, -SEA_MARGIN, WIDTH + SEA_MARGIN * 2, HEIGHT + SEA_MARGIN * 2))
	_place_objects(layers["Objects"], map_seed)
	return center

func _make_land(map_seed: int) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = 0.025
	noise.fractal_octaves = 4
	for y in range(BORDER, HEIGHT - BORDER + 1):
		for x in range(BORDER, WIDTH - BORDER + 1):
			# Чем дальше от центра, тем меньше шанс суши
			var dx: float = (x - center.x) / (WIDTH * 0.5 - BORDER)
			var dy: float = (y - center.y) / (HEIGHT * 0.5 - BORDER)
			var value: float = noise.get_noise_2d(x, y) * 0.9 + 0.45 - (dx * dx + dy * dy) * 0.95
			if value > 0.0:
				land[Vector2i(x, y)] = true
	for y in range(-10, 11):
		for x in range(-10, 11):
			land[center + Vector2i(x, y)] = true

# Клеточный автомат: убирает одиночные мысы и дырки
func _smooth_land() -> void:
	var result: Dictionary[Vector2i, bool] = {}
	for y in range(BORDER, HEIGHT - BORDER + 1):
		for x in range(BORDER, WIDTH - BORDER + 1):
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

# Вода, не связанная с морем, становится сушей
func _fill_lakes() -> void:
	var sea: Dictionary[Vector2i, bool] = {Vector2i.ZERO: true}
	var stack: Array[Vector2i] = [Vector2i.ZERO]
	while not stack.is_empty():
		var point: Vector2i = stack.pop_back()
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = point + offset
			if next.x < 0 or next.y < 0 or next.x > WIDTH or next.y > HEIGHT:
				continue
			if not land.has(next) and not sea.has(next):
				sea[next] = true
				stack.append(next)
	for y in HEIGHT + 1:
		for x in WIDTH + 1:
			if not sea.has(Vector2i(x, y)):
				land[Vector2i(x, y)] = true

# Проплешины земли в траве: по шуму, только вдали от воды и от старта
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

# Плитки клеток прямоугольника по углам: земля и трава там, где клетка касается суши, вода — где
# касается воды. Украшения — с шансом decor_chance на клетках, целиком из травы или земли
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

# Клетка целиком на суше: все четыре угла — суша
func is_land_cell(cell: Vector2i) -> bool:
	for corner in CORNERS:
		if not land.has(cell + corner):
			return false
	return true

func _place_objects(objects: TileMapLayer, map_seed: int) -> void:
	# Залежи руды: первая — недалеко от старта, следующие всё дальше
	for deposit in VEINS:
		var vein: Array = VEINS[deposit]
		for n in vein[0]:
			var min_distance: float = vein[3] + n * 10.0
			var start: Vector2i = _find_free_cell(min_distance, min_distance + 16.0)
			if start != Vector2i(-1, -1):
				_grow_vein(objects, deposit, start, rng.randi_range(vein[1], vein[2]))

	# Леса по второму шуму и редкие одиночные деревья и камни
	var forest: FastNoiseLite = FastNoiseLite.new()
	forest.seed = map_seed + 1
	forest.frequency = 0.04
	for y in HEIGHT:
		for x in WIDTH:
			var cell: Vector2i = Vector2i(x, y)
			if not is_land_cell(cell) or occupied.has(cell) or _is_near_spawn(cell):
				continue
			var density: float = forest.get_noise_2d(cell.x, cell.y)
			if (density > 0.1 and rng.randf() < 0.3) or rng.randf() < 0.008:
				_put_object(objects, "Tree", cell)
			elif rng.randf() < 0.004:
				_put_object(objects, "Rock", cell)

	# Несколько деревьев у старта гарантированно
	var near_trees: int = 0
	while near_trees < 10:
		var cell: Vector2i = _find_free_cell(8.0, 16.0)
		if cell == Vector2i(-1, -1):
			break
		_put_object(objects, "Tree", cell)
		near_trees += 1

# Пятно залежи растёт от начальной клетки, но не дальше радиуса круга такой площади (с запасом) —
# получается плотное пятно с рваным краем, а не полоска. На части клеток — глыбы той же руды
func _grow_vein(objects: TileMapLayer, deposit: String, start: Vector2i, size: int) -> void:
	var vein: Array[Vector2i] = [start]
	_put_deposit(objects, deposit, start)
	var radius: float = sqrt(size / PI) * 1.3
	var attempts: int = 0
	while vein.size() < size and attempts < size * 8:
		attempts += 1
		var directions: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
		var next: Vector2i = vein[rng.randi_range(0, vein.size() - 1)] + directions[rng.randi_range(0, 3)]
		if Vector2(next - start).length() > radius:
			continue
		if is_land_cell(next) and not occupied.has(next) and not _is_near_spawn(next):
			vein.append(next)
			_put_deposit(objects, deposit, next)

func _put_deposit(objects: TileMapLayer, deposit: String, cell: Vector2i) -> void:
	deposits[cell] = deposit
	occupied[cell] = true
	if rng.randf() < BOULDER_CHANCE:
		_put_object(objects, Database.deposits[deposit]["Boulder"], cell)

func _find_free_cell(min_distance: float, max_distance: float) -> Vector2i:
	for attempt in 200:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf_range(min_distance, max_distance)
		var cell: Vector2i = center + Vector2i(roundi(cos(angle) * distance), roundi(sin(angle) * distance))
		if is_land_cell(cell) and not occupied.has(cell) and not _is_near_spawn(cell):
			return cell
	return Vector2i(-1, -1)

func _put_object(objects: TileMapLayer, object: String, cell: Vector2i) -> void:
	occupied[cell] = true
	objects.set_cell(cell, 0, _pick(Database.objects[object]["Atlas_Coords"]))

func _is_near_spawn(cell: Vector2i) -> bool:
	return absi(cell.x - center.x) <= SPAWN_CLEAR_RADIUS and absi(cell.y - center.y) <= SPAWN_CLEAR_RADIUS

func _pick(variants: Array) -> Vector2i:
	return variants[rng.randi_range(0, variants.size() - 1)]
