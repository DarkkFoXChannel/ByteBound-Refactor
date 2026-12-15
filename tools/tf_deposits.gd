extends SceneTree

# Атлас залежей World/Deposits/Art/TF_Deposits.png: наборы 3x3 пака (углы, края, середина) подряд —
# камень, уголь, железо, медь, олово, золото (Atlas в Database.deposits). Камень и уголь — как в паке,
# остальные — железная залежь пака, перекрашенная в цвета своей руды; у железа белые блики, как у его
# руды, иначе залежь не отличить от камня
const ENV := "res://Tiny Factory/Assets/Tileset & Environment/"
const OUT := "res://World/Deposits/Art/TF_Deposits.png"

# Цвета железной залежи пака от тёмного к светлому и чем их заменить
const IRON_TILES: Array[String] = ["314258", "5d6c93", "7b8bb4", "a9b1c7"]
const RECOLORS: Array = [
	["314258", "5d6c93", "cdd6e0", "ffffff"],
	["40121b", "84341c", "aa552f", "b75f3e"],
	["6e6250", "a39a84", "d6cfbb", "f6f1e4"],
	["84341c", "dd9030", "ffd500", "fff3a6"],
]

func _initialize() -> void:
	var stone: Image = _load(ENV + "Rock_Tiles.png")
	var coal: Image = _load(ENV + "Coal_Tiles.png")
	var iron: Image = _load(ENV + "Iron_Ore_Tiles.png")
	var sets: Array[Image] = [stone, coal]
	# Уголь сохраняет свой исходный столбец 18, остальные россыпи идут справа.
	var singles: Array[Image] = [coal, stone]
	for colors: Array in RECOLORS:
		var ore: Image = _recolor(iron, IRON_TILES, colors)
		sets.append(ore)
		singles.append(ore)
	var singles_x: int = 48 * sets.size()
	var atlas: Image = Image.create(singles_x + 16 * singles.size(), 48, false, Image.FORMAT_RGBA8)
	for index in sets.size():
		atlas.blit_rect(sets[index], Rect2i(0, 0, 48, 48), Vector2i(48 * index, 0))
	for index in singles.size():
		_pack_singles(atlas, singles[index], singles_x + 16 * index)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	atlas.save_png(ProjectSettings.globalize_path(OUT))
	print("deposits saved")
	quit()

func _pack_singles(atlas: Image, source: Image, column_x: int) -> void:
	# Форма фрагментов в наборах совпадает, у каждой породы свои блики и тени.
	var small: Image = source.get_region(Rect2i(11, 11, 5, 6))
	var medium: Image = source.get_region(Rect2i(33, 17, 6, 7))
	medium.set_pixel(5, 6, Color.TRANSPARENT) # край соседнего фрагмента
	var large: Image = source.get_region(Rect2i(24, 26, 8, 7))
	var chip: Image = source.get_region(Rect2i(9, 9, 2, 2))
	var pieces: Array[Image] = [small, medium, large, large, chip, chip, chip]
	var layouts: Array = [
		[Vector2i(2, 1), Vector2i(8, 8), Vector2i(7, 1), Vector2i(0, 7), Vector2i(0, 5), Vector2i(14, 9), Vector2i(5, 14)],
		[Vector2i(9, 1), Vector2i(2, 9), Vector2i(1, 2), Vector2i(8, 7), Vector2i(5, 0), Vector2i(0, 9), Vector2i(11, 14)],
		[Vector2i(5, 0), Vector2i(2, 9), Vector2i(0, 4), Vector2i(8, 6), Vector2i(1, 1), Vector2i(11, 2), Vector2i(10, 13)],
	]
	for row in layouts.size():
		var origin := Vector2i(column_x, row * 16)
		for i in pieces.size():
			atlas.blend_rect(pieces[i], Rect2i(Vector2i.ZERO, pieces[i].get_size()), origin + layouts[row][i])

func _load(path: String) -> Image:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	image.convert(Image.FORMAT_RGBA8)
	return image

func _recolor(image: Image, from: Array[String], to: Array) -> Image:
	var result: Image = image.duplicate()
	for y in result.get_height():
		for x in result.get_width():
			var index: int = from.find(result.get_pixel(x, y).to_html(false))
			if index != -1:
				result.set_pixel(x, y, Color(to[index]))
	return result
