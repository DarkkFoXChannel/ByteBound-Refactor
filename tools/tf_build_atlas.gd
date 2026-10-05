extends SceneTree

# Шаг 1 перехода на клетку 16: атлас объектов мира из картинок пака Tiny Factory.
# Клетки 16: ряды 0-3 — камни пака (камень, уголь, железо, медь) по 3 варианта; на земле из них только
# камень (0, 0) и (1, 0), цветные камни — это предметы. Ряд 4 — руда на земле, камень с вкраплениями:
# золото, олово, медь, уголь, железо. Угля и олова в паке нет, а тёмно-синий Metal_Rock не подходит к светлому
# слитку железа — эти три руды — медный камень, перекрашенный в цвета предмета.
# Деревья 2x3 клетки с колонки 3: зелёное, осеннее, снежное, синее
const ENV := "res://Tiny Factory/Assets/Tileset & Environment/"

# Цвета вкраплений Copper_Rock, от тёмного к светлому, и чем их заменить
const COPPER: Array[String] = ["40121b", "622411", "84341c", "b75f3e"]
const COAL: Array[String] = ["191a21", "20212a", "383947", "5a5d70"]
const TIN: Array[String] = ["6e6250", "a39a84", "d6cfbb", "f6f1e4"]
const IRON: Array[String] = ["3d4a5c", "8a96a8", "cdd6e0", "ffffff"]

func _initialize() -> void:
	var atlas: Image = Image.create(176, 80, false, Image.FORMAT_RGBA8)
	var rocks: Image = _load(ENV + "Rocks.png")
	atlas.blit_rect(rocks, Rect2i(0, 0, 48, 64), Vector2i.ZERO)
	var copper: Image = _load(ENV + "Copper_Rock.png")
	var ores: Array[Image] = [_load(ENV + "Gold_Rock.png"), _recolor(copper, COPPER, TIN), copper, _recolor(copper, COPPER, COAL), _recolor(copper, COPPER, IRON)]
	for index in ores.size():
		atlas.blit_rect(ores[index], Rect2i(0, 0, 16, 16), Vector2i(16 * index, 64))
	var trees: Image = _load(ENV + "Trees.png")
	for index in 4:
		atlas.blit_rect(trees, Rect2i(32 * index, 0, 32, 48), Vector2i(48 + 32 * index, 0))
	var path: String = ProjectSettings.globalize_path("res://World/Tiles/Art/TF_Objects.png")
	atlas.save_png(path)
	print("saved ", path)
	quit()

func _load(path: String) -> Image:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	image.convert(Image.FORMAT_RGBA8)
	return image

func _recolor(image: Image, from: Array[String], to: Array[String]) -> Image:
	var result: Image = image.duplicate()
	for y in result.get_height():
		for x in result.get_width():
			var index: int = from.find(result.get_pixel(x, y).to_html(false))
			if index != -1:
				result.set_pixel(x, y, Color(to[index]))
	return result
