extends SceneTree

# Шаг 1 перехода на клетку 16: атлас объектов мира из картинок пака Tiny Factory.
# Клетки 16: ряды 0-3 — камни пака (камень, уголь, железо, медь) по 3 варианта, ряд 4 — золото,
# «металл» (олово), медь; деревья 2x3 клетки с колонки 3: зелёное, осеннее, снежное, синее
const ENV := "res://Tiny Factory/Assets/Tileset & Environment/"

func _initialize() -> void:
	var atlas: Image = Image.create(176, 80, false, Image.FORMAT_RGBA8)
	var rocks: Image = _load(ENV + "Rocks.png")
	atlas.blit_rect(rocks, Rect2i(0, 0, 48, 64), Vector2i.ZERO)
	var singles: Array[String] = ["Gold_Rock.png", "Metal_Rock.png", "Copper_Rock.png"]
	for index in singles.size():
		atlas.blit_rect(_load(ENV + singles[index]), Rect2i(0, 0, 16, 16), Vector2i(16 * index, 64))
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
