extends SceneTree

# Верстак в стиле пака: стол 32x32 (постройка 2x1, верх свисает на клетку выше) из досок в цветах дерева
# пака, тиски и молоток в цветах металла, чёрная обводка. Лист работы — 2 кадра: молоток поднят и опущен.
# Иконка — та же картинка (уже 32x32)
const OUT_DIR := "res://Entities/Buildings/Workbench/"
const COLORS: Dictionary = {
	"0": "000000", "a": "5a2a19", "b": "7a3521", "c": "934027", "d": "ba5a3d", "e": "d7845e",
	"1": "314258", "2": "5d6c93", "3": "a9b1c7", "4": "dce1ee",
}

# Стол с тисками, без молотка
const TABLE: Array[String] = [
	"................................",
	"................................",
	"................................",
	"................................",
	"................................",
	"................................",
	"...0000000......................",
	"...0344430......................",
	"...0222220......................",
	"....01210.......................",
	"....01110.......................",
	"00000000000000000000000000000000",
	"0eeeeeeeeeeeeeeeeeeeeeeeeeeeeee0",
	"0ddddddddcdddddddddcddddddddddd0",
	"0ddddddddcdddddddddcddddddddddd0",
	"0dddddddddcdddddddddcdddddddddd0",
	"0cccccccccccccccccccccccccccccc0",
	"0bbbbbbbbbbbbbbbbbbbbbbbbbbbbbb0",
	"0aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa0",
	"00000000000000000000000000000000",
	"..0cb0....................0cb0..",
	"..0cb0....................0cb0..",
	"..0cb0....................0cb0..",
	"..0cb0....................0cb0..",
	"..0cb0000000000000000000000cb0..",
	"..0cbbbbbbbbbbbbbbbbbbbbbbbcb0..",
	"..0cb0000000000000000000000cb0..",
	"..0cb0....................0cb0..",
	"..0cb0....................0cb0..",
	"..0cb0....................0cb0..",
	"..0ab0....................0ab0..",
	"..0000....................0000..",
]

# Молоток: головка из металла, рукоять из дерева; рисуется поверх стола со сдвигом по высоте
const HAMMER: Array[String] = [
	"........00000",
	"0000000003430",
	"0ddddddd02220",
	"0000000001110",
	"........00000",
]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var idle: Image = _frame(0)
	idle.save_png(ProjectSettings.globalize_path(OUT_DIR + "Workbench.png"))
	idle.save_png(ProjectSettings.globalize_path(OUT_DIR + "Workbench Icon.png"))
	var sheet: Image = Image.create(64, 32, false, Image.FORMAT_RGBA8)
	sheet.blit_rect(_frame(-3), Rect2i(0, 0, 32, 32), Vector2i(0, 0))
	sheet.blit_rect(_frame(0), Rect2i(0, 0, 32, 32), Vector2i(32, 0))
	sheet.save_png(ProjectSettings.globalize_path(OUT_DIR + "Workbench Working.png"))
	print("workbench saved")
	quit()

# Стол и молоток, поднятый на lift пикселей (отрицательный — вверх)
func _frame(lift: int) -> Image:
	var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	_draw(image, TABLE, Vector2i.ZERO)
	_draw(image, HAMMER, Vector2i(14, 8 + lift))
	return image

func _draw(image: Image, rows: Array[String], at: Vector2i) -> void:
	for y in rows.size():
		for x in rows[y].length():
			var symbol: String = rows[y][x]
			if COLORS.has(symbol):
				image.set_pixel(at.x + x, at.y + y, Color(COLORS[symbol]))
