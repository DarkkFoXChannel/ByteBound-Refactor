class_name IslandPreview
extends RefCounted

const DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const WATER := Color("145287")
const SHORE := Color("54d2d7")
const FOREST := Color("257951")
const GRASS := Color("8ac854")
const SAND := Color("f5d485")

var _cache: Dictionary = {}

func generate(map_seed_val: int, settings: Dictionary, highlight_resource: String = "") -> Dictionary:
	var cache_key := "%d_%s_%s" % [map_seed_val, str(settings), highlight_resource]
	if _cache.has(cache_key):
		return _cache[cache_key]

	var dim: Vector2i = WorldConfig.SIZES.get(settings.get("size", "medium"), WorldConfig.SIZE_MEDIUM)
	var terrain := MapGenerator.new(dim)
	terrain.generate_terrain(map_seed_val, settings)
	
	var trees := FastNoiseLite.new()
	trees.seed = map_seed_val + 1
	trees.frequency = 0.04
	var forest_mult: float = WorldConfig.FOREST_MULTIPLIERS.get(settings.get("forest", "normal"), 1.0)
	
	var image := Image.create_empty(dim.x, dim.y, false, Image.FORMAT_RGBA8)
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
		elif trees.get_noise_2dv(point) > 0.1 * forest_mult:
			color = FOREST
			
		if terrain.deposits.has(point):
			var dep_name: String = terrain.deposits[point]
			var dep_config: Dictionary = WorldConfig.DEPOSITS.get(dep_name, {})
			color = dep_config.get("color", Color.WHITE)
			if highlight_resource != "" and highlight_resource != dep_name:
				color = color.darkened(0.6)
			elif highlight_resource != "" and highlight_resource == dep_name:
				color = color.lightened(0.5)
				
		image.set_pixelv(point, color)
		
	var img_rect := Rect2i(Vector2i.ZERO, image.get_size())
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var sp := terrain.center + Vector2i(dx, dy)
			if img_rect.has_point(sp):
				image.set_pixelv(sp, Color("ffffff"))

	var stats: Dictionary = {}
	for dep_name in WorldConfig.DEPOSITS:
		stats[dep_name] = {count = 0, reserve = 0}
		
	for cell in terrain.deposits:
		var dep_name: String = terrain.deposits[cell]
		var res: int = terrain.deposit_reserves.get(cell, WorldConfig.RESERVE_NORMAL)
		if stats.has(dep_name):
			if res > 0:
				stats[dep_name].reserve += res
			else:
				stats[dep_name].reserve = -1
				
	for dep_name in WorldConfig.DEPOSITS:
		var cells_count: int = 0
		for cell in terrain.deposits:
			if terrain.deposits[cell] == dep_name:
				cells_count += 1
		stats[dep_name].count = maxi(1, roundi(cells_count / 15.0))
		
	var texture := ImageTexture.create_from_image(image)
	var result = {texture = texture, stats = stats}
	
	_cache[cache_key] = result
	if _cache.size() > 40:
		_cache.erase(_cache.keys().front())
	return result

func for_seed(map_seed_val: int) -> Texture2D:
	var res = generate(map_seed_val, {size = "medium", density = "normal", deposit_size = "normal", reserve = "normal", forest = "normal"})
	return res.texture

static func format_reserve(amount: int) -> String:
	if amount < 0:
		return "∞"
	if amount >= 1000000:
		return "%.1fM" % (amount / 1000000.0)
	elif amount >= 1000:
		return "%.0fk" % (amount / 1000.0)
	return str(amount)
