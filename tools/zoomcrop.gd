extends SceneTree
func _initialize() -> void:
	var img := Image.load_from_file(OS.get_environment("SRC"))
	var r: PackedStringArray = OS.get_environment("RECT").split(",")
	img = img.get_region(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_NEAREST)
	img.save_png(OS.get_environment("DST"))
	quit()
