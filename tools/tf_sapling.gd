extends SceneTree

# Саженец в стиле пака — маленькая ель в цветах дерева пака (символы — номера цветов Trees.png по яркости).
# Лист постройки: 3 стадии роста в кадрах 32x32, кадр по центру клетки; низ стоит на линии корней
# взрослого дерева (строка 22 кадра), чтобы выросшее дерево не сдвигалось. Предмет — вторая стадия
const COLORS: Dictionary = {"0": "000000", "1": "0f4b4e", "2": "934027", "3": "1e684f", "4": "ba5a3d", "5": "1f8a33", "6": "39a021", "7": "6ebe24"}
const SHEET := "res://Entities/Buildings/Sapling/Sapling.png"
const ICON := "res://Entities/Objects/Resources/Items/Sapling/Sapling.png"
const GROUND_ROW := 22

const STAGES: Array = [
	[
		"...00...",
		"..0770..",
		".077770.",
		"07767770",
		"06555560",
		"00022000",
		"..0420..",
		"..0000.."],
	[
		".....00.....",
		"....0770....",
		"...077770...",
		"..07767770..",
		".0777777770.",
		"..00677600..",
		"..06666660..",
		".0666676660.",
		"066566665660",
		"055555555550",
		"003355553300",
		"..00022000..",
		"...042240...",
		"...000000..."],
	[
		".......00.......",
		"......0770......",
		".....077770.....",
		"....07767770....",
		"...0777777770...",
		"....00677600....",
		"....06666660....",
		"...0666676660...",
		"..066566665660..",
		"...0056666500...",
		"...0555665550...",
		"..055556655550..",
		".05535555553550.",
		"0553355555533550",
		"0013333553333100",
		"..000002200000..",
		"....04422440....",
		"....04400440....",
		".....00..00....."],
]

func _initialize() -> void:
	var sheet: Image = Image.create(32 * STAGES.size(), 32, false, Image.FORMAT_RGBA8)
	for index in STAGES.size():
		_draw(sheet, STAGES[index], Vector2i(32 * index + 16, GROUND_ROW))
	sheet.save_png(ProjectSettings.globalize_path(SHEET))
	var icon: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	_draw(icon, STAGES[1], Vector2i(8, 14))
	icon.resize(32, 32, Image.INTERPOLATE_NEAREST)
	icon.save_png(ProjectSettings.globalize_path(ICON))
	print("sapling saved")
	quit()

# Рисует стадию: середина по x — center.x, нижняя строка — center.y
func _draw(image: Image, rows: Array, center: Vector2i) -> void:
	var width: int = rows[0].length()
	var corner: Vector2i = Vector2i(center.x - floori(width / 2.0), center.y - rows.size() + 1)
	for y in rows.size():
		for x in width:
			var symbol: String = rows[y][x]
			if symbol != ".":
				image.set_pixel(corner.x + x, corner.y + y, Color(COLORS[symbol]))
