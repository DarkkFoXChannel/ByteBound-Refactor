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
	var iron: Image = _load(ENV + "Iron_Ore_Tiles.png")
	var sets: Array[Image] = [_load(ENV + "Rock_Tiles.png"), _load(ENV + "Coal_Tiles.png")]
	for colors: Array in RECOLORS:
		sets.append(_recolor(iron, IRON_TILES, colors))
	var atlas: Image = Image.create(48 * sets.size(), 48, false, Image.FORMAT_RGBA8)
	for index in sets.size():
		atlas.blit_rect(sets[index], Rect2i(0, 0, 48, 48), Vector2i(48 * index, 0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	atlas.save_png(ProjectSettings.globalize_path(OUT))
	print("deposits saved")
	quit()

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
