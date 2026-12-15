extends RefCounted

# Берег строится тем же генератором, что и у мира. Объекты и постройки не нужны.
const SIZE := Vector2i(MapGenerator.WIDTH, MapGenerator.HEIGHT)
const DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const WATER := Color("145287")
const SHORE := Color("54d2d7")
const FOREST := Color("257951")
const GRASS := Color("8ac854")
const SAND := Color("f5d485")

var _maps: Dictionary[int, Texture2D] = {}

func for_seed(map_seed: int) -> Texture2D:
	if _maps.has(map_seed):
		return _maps[map_seed]
	var terrain := MapGenerator.new()
	terrain.generate_terrain(map_seed)
	var trees := FastNoiseLite.new()
	trees.seed = map_seed + 1
	trees.frequency = 0.04
	var image := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(WATER)
	for point: Vector2i in terrain.land:
		for direction: Vector2i in DIRECTIONS:
			if terrain.land.has(point + direction):
				continue
			for i in range(1, 5):
				var water: Vector2i = point + direction * i
				if terrain.land.has(water):
					break
				var tint: Color = SHORE.lerp(WATER, (i - 1) * 0.25)
				if image.get_pixelv(water).g < tint.g:
					image.set_pixelv(water, tint)
		var color: Color = GRASS
		if not terrain.is_land_cell(point):
			color = SAND
		elif terrain.dirt.has(point):
			color = Color("c4945b")
		elif trees.get_noise_2dv(point) > 0.1:
			color = FOREST
		image.set_pixelv(point, color)
	if _maps.size() >= 12:
		_maps.erase(_maps.keys().front())
	_maps[map_seed] = ImageTexture.create_from_image(image)
	return _maps[map_seed]
