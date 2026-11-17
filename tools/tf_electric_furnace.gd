extends SceneTree

# Электропечь в стиле пака: 32x48 (постройка 2x2, верх свисает на клетку выше), вид 3/4 — видно крышку
# и перед. Стальной корпус в цветах металла пака под крышкой-навесом, медная катушка нагревателя
# и вытяжка на крышке, спереди арка камеры: в простое тёмная, в работе светится, спирали внутри и обмотка
# катушки раскаляются, над колпаком проскакивают искры (лист из 3 кадров). Обводка — у каждой детали,
# свет слева сверху. Иконка — вся печь, уменьшенная до 32x32. OUT_DIR — куда сохранить (по умолчанию
# в папку постройки)
const DEFAULT_DIR := "res://Entities/Buildings/ElectricFurnace/"
const COLORS: Dictionary = {
	"0": "000000", "1": "314258", "2": "5d6c93", "3": "a9b1c7", "4": "dce1ee", "5": "181f3b",
	"a": "b75f3e", "b": "dd9030", "c": "eec142",
	"f": "ff6100", "g": "ff9b00", "h": "ffd500", "w": "ffffff",
}
const CLEAR := Color(0, 0, 0, 0)

func _initialize() -> void:
	var out_dir: String = OS.get_environment("OUT_DIR")
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path(DEFAULT_DIR)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var idle: Image = _frame(-1)
	idle.save_png(out_dir.path_join("Electric Furnace.png"))
	var sheet: Image = Image.create(96, 48, false, Image.FORMAT_RGBA8)
	for index in 3:
		sheet.blit_rect(_frame(index), Rect2i(0, 0, 32, 48), Vector2i(index * 32, 0))
	sheet.save_png(out_dir.path_join("Electric Furnace Working.png"))
	_icon(idle).save_png(out_dir.path_join("Electric Furnace Icon.png"))
	print("electric furnace saved to ", out_dir)
	quit()

# Кадр: -1 — простой, 0..2 — работа (свечение и искры меняются)
func _frame(index: int) -> Image:
	var image: Image = Image.create(32, 48, false, Image.FORMAT_RGBA8)
	var working: bool = index >= 0
	# Ножки
	for x in [4, 21]:
		_shape(image, Rect2i(x, 41, 7, 7), "1", 0, 1)
		_tint(image, Rect2i(x + 1, 43, 1, 3), "2")
	# Корпус: перед — средний металл, слева блик, справа тень, внизу оранжевая полоса
	_shape(image, Rect2i(2, 21, 28, 23), "2", 0, 1)
	_tint(image, Rect2i(3, 22, 1, 17), "3")
	_tint(image, Rect2i(28, 22, 1, 17), "1")
	_tint(image, Rect2i(3, 24, 26, 1), "1")
	_tint(image, Rect2i(3, 39, 26, 4), "b")
	_tint(image, Rect2i(3, 39, 26, 1), "c")
	_tint(image, Rect2i(3, 42, 26, 1), "a")
	_tint(image, Rect2i(28, 39, 1, 4), "a")
	for x in range(6, 27, 4):
		_tint(image, Rect2i(x, 40, 2, 2), "a")
	# Крышка-навес: верх светлый, передняя кромка — средний металл
	_shape(image, Rect2i(1, 9, 30, 15), "3", 3, 1)
	_tint(image, Rect2i(1, 20, 30, 1), "4")
	_tint(image, Rect2i(1, 21, 30, 2), "2")
	_tint(image, Rect2i(29, 11, 1, 12), "2")
	for bolt in [Vector2i(3, 18), Vector2i(14, 18)]:
		_tint(image, Rect2i(bolt, Vector2i.ONE), "2")
	# Вытяжка слева на крышке: короткая труба, сверху видно тёмное жерло
	_shape(image, Rect2i(4, 10, 9, 8), "2", 2, 1)
	_tint(image, Rect2i(5, 11, 7, 2), "3")
	_shape(image, Rect2i(6, 12, 5, 3), "5", 1, 1)
	_tint(image, Rect2i(5, 15, 1, 2), "3")
	_tint(image, Rect2i(11, 15, 1, 2), "1")
	if working:
		_tint(image, Rect2i(7, 13, 3, 1), "f")
	# Окно камеры: светлая рама со скруглённым верхом, тёмный проём
	_shape(image, Rect2i(5, 26, 15, 14), "3", 3, 0)
	_tint(image, Rect2i(13, 27, 6, 12), "2")
	_tint(image, Rect2i(6, 38, 13, 1), "2")
	_shape(image, Rect2i(7, 28, 11, 10), "5", 2, 0)
	if working:
		_tint(image, Rect2i(8, 29, 9, 8), "g")
		_tint(image, Rect2i(8, 29, 9, 1), "f")
		_tint(image, Rect2i(8, 36, 9, 1), "f")
		# Отсвет на нижней кромке рамы мерцает
		_tint(image, Rect2i(6, 38, 13, 1), "c" if index == 1 else "b")
	# Прутья нагревателя: в простое тёмные, в работе раскалены, по ним бежит блик
	for row in [31, 34]:
		_tint(image, Rect2i(8, row, 9, 1), "h" if working else "1")
	if working:
		_tint(image, Rect2i(9 + index * 3, 31, 2, 1), "w")
		_tint(image, Rect2i(15 - index * 3, 34, 1, 1), "w")
	else:
		_tint(image, Rect2i(9, 29, 2, 1), "2")
		_tint(image, Rect2i(8, 30, 1, 1), "2")
	# Пульт справа: место под огонёк (его рисует машина) и циферблат
	_shape(image, Rect2i(21, 26, 7, 12), "1", 1, 1)
	_tint(image, Rect2i(23, 28, 2, 2), "0")
	_shape(image, Rect2i(22, 31, 5, 5), "4", 2, 2)
	_tint(image, Rect2i(24, 33, 1, 1), "0")
	_tint(image, Rect2i(25, 32, 1, 1), "0" if not working or index != 1 else "4")
	_tint(image, Rect2i(23, 32, 1, 1), "0" if working and index == 1 else "4")
	# Катушка справа на крышке: фланец, медная обмотка, колпак
	_shape(image, Rect2i(17, 13, 13, 5), "3", 1, 1)
	_tint(image, Rect2i(18, 15, 11, 2), "1")
	_shape(image, Rect2i(19, 5, 9, 10), "b")
	for y in range(6, 14):
		_tint(image, Rect2i(20, y, 7, 1), "b" if y % 2 == 0 else "a")
		if y % 2 == 0:
			_tint(image, Rect2i(20, y, 1, 1), "c")
	if working:
		for y in range(6, 14, 2):
			_tint(image, Rect2i(21, y, 5, 1), "h")
			_tint(image, Rect2i(20, y, 1, 1), "w")
	_shape(image, Rect2i(20, 2, 7, 4), "3", 1, 0)
	_tint(image, Rect2i(21, 3, 2, 1), "4")
	_tint(image, Rect2i(21, 4, 5, 1), "2")
	if working:
		var sparks: Array = [[Vector2i(19, 1), Vector2i(26, 0)], [Vector2i(22, 0), Vector2i(28, 2)], [Vector2i(18, 3), Vector2i(24, 0)]]
		for spark in sparks[index]:
			image.set_pixelv(spark, _color("h"))
	return image

# Вся печь, уменьшенная до 32x32 по высоте
func _icon(image: Image) -> Image:
	var used: Image = image.get_region(image.get_used_rect())
	var ratio: float = minf(32.0 / used.get_width(), 32.0 / used.get_height())
	used.resize(roundi(used.get_width() * ratio), roundi(used.get_height() * ratio), Image.INTERPOLATE_NEAREST)
	var icon: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	icon.blend_rect(used, Rect2i(Vector2i.ZERO, used.get_size()), Vector2i((Vector2(32, 32) - Vector2(used.get_size())) / 2.0))
	return icon

func _color(symbol: String) -> Color:
	return Color(COLORS[symbol])

# Деталь: прямоугольник со скруглёнными углами (top — радиус верхних, bottom — нижних), по краю внутри —
# чёрная обводка, внутри — заливка symbol. Рисуется поверх того, что уже есть
func _shape(image: Image, rect: Rect2i, symbol: String, top: int = 0, bottom: int = 0) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at: Vector2i = Vector2i(x, y)
			if not _is_inside(rect, top, bottom, at):
				continue
			var is_edge: bool = false
			for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				is_edge = is_edge or not _is_inside(rect, top, bottom, at + step)
			image.set_pixelv(at, Color.BLACK if is_edge else _color(symbol))

func _is_inside(rect: Rect2i, top: int, bottom: int, at: Vector2i) -> bool:
	if not rect.has_point(at):
		return false
	var radius: int = top if at.y < rect.position.y + top else (bottom if at.y >= rect.end.y - bottom else 0)
	if radius == 0:
		return true
	var center_y: float = rect.position.y + radius - 0.5 if at.y < rect.position.y + radius else rect.end.y - radius - 0.5
	var center_x: float = at.x
	if at.x < rect.position.x + radius:
		center_x = rect.position.x + radius - 0.5
	elif at.x >= rect.end.x - radius:
		center_x = rect.end.x - radius - 0.5
	return Vector2(at).distance_to(Vector2(center_x, center_y)) <= radius - 0.5

# Перекрасить заливку деталей в rect: обводку и пустоту не трогает
func _tint(image: Image, rect: Rect2i, symbol: String) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var current: Color = image.get_pixel(x, y)
			if current.a > 0.5 and current != Color.BLACK:
				image.set_pixel(x, y, _color(symbol))
