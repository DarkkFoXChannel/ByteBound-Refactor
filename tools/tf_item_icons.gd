extends SceneTree

# Иконки предметов из листа пака Item Icons/Items.png (клетки 16x16): клетка, увеличенная вдвое
# до 32x32, как остальные иконки, ложится поверх нашей прежней картинки предмета.
# Руда на земле — камень с вкраплениями (tf_build_atlas.gd), выпадает из неё цветной камень — эти иконки.
# Слитков в паке нет (вторая строка листа — пластины, они для будущего пресса): слиток свой, в стиле пака
const SHEET := "res://Tiny Factory/Assets/Item Icons/Items.png"
const ITEMS := "res://Entities/Objects/Resources/Items/"

# Клетка листа (столбец, строка) -> файл иконки
const ICONS: Dictionary = {
	Vector2i(0, 1): "Wood/Wood.png",
	Vector2i(1, 1): "Ores/Coal.png",
	# Rock_Ore пака — кусок, отколотый от камня
	Vector2i(0, 4): "Stone/Stone.png",
	Vector2i(4, 1): "Ores/Raw/Raw Copper.png",
	Vector2i(1, 4): "Ores/Raw/Raw Gold.png",
	Vector2i(3, 2): "Components/Copper Wire.png",
	Vector2i(4, 2): "Components/Iron Gear.png",
	Vector2i(2, 3): "Components/Circuit.png",
}

# Олова в паке нет, а тёмно-синее железо пака не подходит к светлому слитку: медная руда пака,
# перекрашенная в цвета вкраплений их руды из tf_build_atlas.gd
const RAW_FROM := Vector2i(4, 1)
const COPPER: Array[String] = ["40121b", "622411", "84341c", "aa552f"]
const RAW: Dictionary = {
	"Ores/Raw/Raw Tin.png": ["6e6250", "a39a84", "d6cfbb", "f6f1e4"],
	"Ores/Raw/Raw Iron.png": ["3d4a5c", "8a96a8", "cdd6e0", "ffffff"],
}

# Gold_Ore в паке нарисован зеркально к остальной руде (малый кусок справа) — отражаем
const MIRRORED: Array[Vector2i] = [Vector2i(1, 4)]

# Слиток 16x16 в ракурсе пака, свет слева сверху: T верх, R светлая кромка верха, F длинный бок,
# f его низ, e кромка торца, E торец, b низ торца, 0 обводка. Символ -> номер оттенка металла
const INGOT: Array[String] = [
	"................",
	"...000000.......",
	"..0RRRRRR0......",
	".0FFRTTTTT0.....",
	".0FFFRTTTTT0....",
	".0FFFFRTTTTT0...",
	".0FFFFFRTTTTT0..",
	"..0FFFFFRTTTTT0.",
	"...0FFFFFeeeee0.",
	"....0FFFFEEEEE0.",
	".....0FFFEEEEE0.",
	"......0ffEEEEE0.",
	".......0fbbbbb0.",
	"........000000..",
	"................",
	"................"]
const INGOT_SHADES: Dictionary = {"0": 0, "T": 4, "R": 5, "F": 3, "f": 2, "e": 3, "E": 2, "b": 1}
# Оттенки металла от обводки к самому светлому: медь и золото — из предметов пака, олово (кремовое)
# и железо (белое серебро) — как их руда, сталь — голубовато-серая (цвета железа пака), бронза — между
# медью и золотом. Dark Metal Ingot — тёмный слиток в резерве для будущего материала, в Database его нет
const INGOTS: Dictionary = {
	"Ingots/Copper Ingot.png": ["000000", "40121b", "622411", "84341c", "aa552f", "b75f3e"],
	"Ingots/Tin Ingot.png": ["000000", "4a3f30", "6e6250", "a39a84", "d6cfbb", "f6f1e4"],
	"Ingots/Iron Ingot.png": ["000000", "2a3442", "3d4a5c", "8a96a8", "cdd6e0", "ffffff"],
	"Ingots/Gold Ingot.png": ["000000", "84341c", "b75f3e", "dd9030", "ffd500", "fff3a6"],
	"Ingots/Bronze Ingot.png": ["000000", "4a2c16", "6e4520", "9a6a2e", "c3923f", "dcb35a"],
	"Ingots/Steel Ingot.png": ["000000", "181f3b", "314258", "5d6c93", "a9b1c7", "dce1ee"],
	"Ingots/Dark Metal Ingot.png": ["000000", "191a21", "2b2e3a", "464c5c", "737d90", "aeb7c8"],
}

func _initialize() -> void:
	var sheet: Image = Image.load_from_file(ProjectSettings.globalize_path(SHEET))
	sheet.convert(Image.FORMAT_RGBA8)
	for cell: Vector2i in ICONS:
		var icon: Image = _cell(sheet, cell)
		if MIRRORED.has(cell):
			icon.flip_x()
		_save(icon, ICONS[cell])
	for path: String in RAW:
		_save(_recolor(_cell(sheet, RAW_FROM), COPPER, RAW[path]), path)
	for path: String in INGOTS:
		_save(_ingot(INGOTS[path]), path)
	print("item icons saved: %d" % (ICONS.size() + RAW.size() + INGOTS.size()))
	quit()

func _ingot(shades: Array) -> Image:
	var icon: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var symbol: String = INGOT[y][x]
			if symbol != ".":
				icon.set_pixel(x, y, Color(shades[INGOT_SHADES[symbol]]))
	return icon

func _cell(sheet: Image, cell: Vector2i) -> Image:
	return sheet.get_region(Rect2i(cell * 16, Vector2i(16, 16)))

func _save(icon: Image, path: String) -> void:
	icon.resize(32, 32, Image.INTERPOLATE_NEAREST)
	icon.save_png(ProjectSettings.globalize_path(ITEMS + path))

func _recolor(image: Image, from: Array[String], to: Array) -> Image:
	var result: Image = image.duplicate()
	for y in result.get_height():
		for x in result.get_width():
			var index: int = from.find(result.get_pixel(x, y).to_html(false))
			if index != -1:
				result.set_pixel(x, y, Color(to[index]))
	return result
