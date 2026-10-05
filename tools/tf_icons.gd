extends SceneTree

# Иконки 32x32 машин пака с настоящими размерами: вся машина, уменьшенная до 32 пикселей
const MACHINES := "res://Tiny Factory/Assets/Structures & Machines/"
const BUILDINGS := "res://Entities/Buildings/"

func _initialize() -> void:
	_icon(_load(MACHINES + "Boiler.png"), BUILDINGS + "Boiler/Boiler Icon.png")
	_icon(_load(MACHINES + "Steam_Engine.png"), BUILDINGS + "SteamTurbine/Steam Turbine Icon.png")
	_icon(_load(MACHINES + "Assembler_Machine_1.png"), BUILDINGS + "Assembler/Assembler Icon.png")
	print("icons saved")
	quit()

func _load(path: String) -> Image:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	image.convert(Image.FORMAT_RGBA8)
	return image

func _icon(image: Image, path: String) -> void:
	var used: Image = image.get_region(image.get_used_rect())
	var ratio: float = minf(32.0 / used.get_width(), 32.0 / used.get_height())
	if ratio < 1.0:
		used.resize(roundi(used.get_width() * ratio), roundi(used.get_height() * ratio), Image.INTERPOLATE_NEAREST)
	var icon: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	icon.blend_rect(used, Rect2i(Vector2i.ZERO, used.get_size()), Vector2i((Vector2(32, 32) - Vector2(used.get_size())) / 2.0))
	icon.save_png(ProjectSettings.globalize_path(path))
