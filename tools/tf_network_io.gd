extends SceneTree

# Принтер и сканер сети в стиле пака: корпус 32x32 (постройка 2x1, верх свисает на клетку выше) в цветах
# металла пака, чёрная обводка. У принтера — печатающая головка, экран и лоток, у сканера — воронка
# и окно со сканирующей линией. Лист — 3 кадра: покой и два кадра работы. Иконка — кадр покоя.
# Заготовка: можно перерисовать
const OUT_DIR := "res://Entities/Buildings/"
const COLORS: Dictionary = {
	"black": "000000", "dark": "314258", "metal": "5d6c93", "light": "a9b1c7", "shine": "dce1ee",
	"screen": "16213a", "cyan_dim": "2a7d93", "cyan": "7ef3f0", "green": "5ee05e", "green_dim": "2f6d3a", "hole": "0d111c",
}

func _initialize() -> void:
	_save("Printer", _printer)
	_save("Scanner", _scanner)
	print("printer and scanner saved")
	quit()

func _save(name: String, draw: Callable) -> void:
	var dir: String = OUT_DIR + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var sheet: Image = Image.create(96, 32, false, Image.FORMAT_RGBA8)
	for frame in 3:
		var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
		draw.call(image, frame)
		sheet.blit_rect(image, Rect2i(0, 0, 32, 32), Vector2i(frame * 32, 0))
		if frame == 0:
			image.save_png(ProjectSettings.globalize_path(dir + name + " Icon.png"))
	sheet.save_png(ProjectSettings.globalize_path(dir + name + ".png"))

# Принтер: головка сверху, экран слева, лоток справа внизу. В работе светятся сопло, экран и отпечаток
func _printer(image: Image, frame: int) -> void:
	_box(image, Rect2i(1, 8, 30, 24))
	_outlined(image, Rect2i(7, 2, 18, 7), "light", "shine", "metal")
	_fill(image, Rect2i(15, 8, 2, 2), "black")
	_outlined(image, Rect2i(4, 12, 10, 8), "screen", "screen", "screen")
	_fill(image, Rect2i(16, 21, 12, 8), "black")
	_fill(image, Rect2i(17, 22, 10, 6), "hole")
	_fill(image, Rect2i(17, 22, 10, 1), "shine")
	for x in range(4, 14, 2):
		_fill(image, Rect2i(x, 23, 1, 1), "cyan" if frame > 0 and (x / 2 + frame) % 2 == 0 else "cyan_dim")
	for y in range(25, 29, 2):
		_fill(image, Rect2i(4, y, 9, 1), "dark")
	var lines: Array = [[6, 14, 6], [6, 16, 4]] if frame != 2 else [[6, 14, 3], [6, 16, 6]]
	for line in lines:
		_fill(image, Rect2i(line[0], line[1], line[2], 1), "cyan" if frame > 0 else "cyan_dim")
	if frame > 0:
		_fill(image, Rect2i(15, 10, 2, 1), "cyan")
		_fill(image, Rect2i(19 + frame, 25, 4, 1), "cyan")

# Сканер: воронка сверху, окно со сканирующей линией, решётка внизу
func _scanner(image: Image, frame: int) -> void:
	_box(image, Rect2i(1, 10, 30, 22))
	_outlined(image, Rect2i(4, 2, 24, 9), "light", "shine", "metal")
	_fill(image, Rect2i(7, 4, 18, 3), "hole")
	_fill(image, Rect2i(15, 7, 2, 2), "cyan" if frame > 0 else "cyan_dim")
	_outlined(image, Rect2i(5, 13, 22, 11), "screen", "screen", "screen")
	if frame == 0:
		_fill(image, Rect2i(7, 18, 18, 1), "green_dim")
	else:
		_fill(image, Rect2i(6, 15 if frame == 1 else 20, 20, 1), "green")
		_fill(image, Rect2i(6, 16 if frame == 1 else 21, 20, 1), "green_dim")
	for y in range(26, 30, 2):
		_fill(image, Rect2i(5, y, 22, 1), "dark")

# Корпус: чёрная обводка, металл, светлая грань сверху и слева, тёмная снизу и справа
func _box(image: Image, rect: Rect2i) -> void:
	_fill(image, rect, "black")
	_fill(image, rect.grow(-1), "metal")
	_fill(image, Rect2i(rect.position + Vector2i(1, 1), Vector2i(rect.size.x - 2, 1)), "light")
	_fill(image, Rect2i(rect.position + Vector2i(1, 1), Vector2i(1, rect.size.y - 2)), "light")
	_fill(image, Rect2i(rect.position.x + 1, rect.end.y - 2, rect.size.x - 2, 1), "dark")
	_fill(image, Rect2i(rect.end.x - 2, rect.position.y + 2, 1, rect.size.y - 3), "dark")

func _outlined(image: Image, rect: Rect2i, body: String, top: String, right: String) -> void:
	_fill(image, rect, "black")
	_fill(image, rect.grow(-1), body)
	_fill(image, Rect2i(rect.position + Vector2i(1, 1), Vector2i(rect.size.x - 2, 1)), top)
	_fill(image, Rect2i(rect.end.x - 2, rect.position.y + 1, 1, rect.size.y - 2), right)

func _fill(image: Image, rect: Rect2i, color: String) -> void:
	image.fill_rect(rect, Color(COLORS[color]))
