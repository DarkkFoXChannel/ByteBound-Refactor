extends SceneTree

# Читает .aseprite (формат описан в docs Aseprite: заголовок, кадры, чанки слоёв/селов/палитры/тегов)
# и сохраняет каждую картинку листом кадров в SHOTS_DIR/tf, плюс увеличенную копию для просмотра.
# Исходники пака только читаются
const SOURCE_DIR := "res://Tiny Factory/Source/"

func _initialize() -> void:
	var out_dir: String = OS.get_environment("SHOTS_DIR") + "/tf"
	DirAccess.make_dir_recursive_absolute(out_dir)
	for file_name in DirAccess.get_files_at(SOURCE_DIR):
		if file_name.get_extension() == "aseprite":
			_convert(SOURCE_DIR + file_name, out_dir)
	quit()

func _string(data: PackedByteArray, at: int) -> Array:
	var length: int = data.decode_u16(at)
	return [data.slice(at + 2, at + 2 + length).get_string_from_utf8(), at + 2 + length]

func _convert(path: String, out_dir: String) -> void:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var frames: int = data.decode_u16(6)
	var width: int = data.decode_u16(8)
	var height: int = data.decode_u16(10)
	var depth: int = data.decode_u16(12)
	var transparent_index: int = data[28]
	var palette: Array[Color] = []
	var layers: Array[Dictionary] = []
	var tags: PackedStringArray = []
	var durations: PackedInt32Array = []
	var sheet: Image = Image.create(width * frames, height, false, Image.FORMAT_RGBA8)
	var frame_cels: Array = []
	var at: int = 128
	for frame in frames:
		var frame_size: int = data.decode_u32(at)
		durations.append(data.decode_u16(at + 8))
		var chunks: int = data.decode_u32(at + 12)
		if chunks == 0:
			chunks = data.decode_u16(at + 6)
		var chunk_at: int = at + 16
		var cels: Array[Dictionary] = []
		for chunk in chunks:
			var chunk_size: int = data.decode_u32(chunk_at)
			var chunk_type: int = data.decode_u16(chunk_at + 4)
			var c: int = chunk_at + 6
			match chunk_type:
				0x2004:
					var layer: Dictionary = {Flags = data.decode_u16(c), Type = data.decode_u16(c + 2), Child = data.decode_u16(c + 4), Opacity = data[c + 12]}
					layer["Name"] = _string(data, c + 16)[0]
					layers.append(layer)
				0x2019:
					var first: int = data.decode_u32(c + 4)
					var last: int = data.decode_u32(c + 8)
					palette.resize(maxi(palette.size(), last + 1))
					var e: int = c + 20
					for index in range(first, last + 1):
						var flags: int = data.decode_u16(e)
						palette[index] = Color8(data[e + 2], data[e + 3], data[e + 4], data[e + 5])
						e += 6
						if flags & 1:
							e = _string(data, e)[1]
				0x2018:
					var count: int = data.decode_u16(c)
					var t: int = c + 10
					for n in count:
						var from: int = data.decode_u16(t)
						var to: int = data.decode_u16(t + 2)
						var tag: Array = _string(data, t + 17)
						tags.append("%s %d-%d" % [tag[0], from, to])
						t = tag[1]
				0x2005:
					var cel: Dictionary = {Layer = data.decode_u16(c), X = data.decode_s16(c + 2), Y = data.decode_s16(c + 4), Opacity = data[c + 6], Type = data.decode_u16(c + 7)}
					var body: int = c + 16
					if cel["Type"] == 1:
						cel["Link"] = data.decode_u16(body)
					elif cel["Type"] == 0 or cel["Type"] == 2:
						cel["W"] = data.decode_u16(body)
						cel["H"] = data.decode_u16(body + 2)
						var pixels: PackedByteArray = data.slice(body + 4, chunk_at + chunk_size)
						if cel["Type"] == 2:
							pixels = pixels.decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
						cel["Pixels"] = pixels
					cels.append(cel)
			chunk_at += chunk_size
		frame_cels.append(cels)
		at += frame_size
	# Кадр = видимые обычные слои снизу вверх
	for frame in frames:
		var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
		var cels: Array = frame_cels[frame].duplicate()
		cels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["Layer"] < b["Layer"])
		for cel in cels:
			var source: Dictionary = cel
			if cel["Type"] == 1:
				for linked in frame_cels[cel["Link"]]:
					if linked["Layer"] == cel["Layer"]:
						source = linked
			var layer: Dictionary = layers[cel["Layer"]]
			if not source.has("Pixels") or layer["Flags"] & 1 == 0 or layer["Type"] != 0:
				continue
			var opacity: float = cel["Opacity"] / 255.0 * layer["Opacity"] / 255.0
			var pixels: PackedByteArray = source["Pixels"]
			var bytes: int = depth / 8
			for y in source["H"]:
				for x in source["W"]:
					var i: int = (y * source["W"] + x) * bytes
					var color: Color
					if depth == 32:
						color = Color8(pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3])
					elif depth == 16:
						color = Color8(pixels[i], pixels[i], pixels[i], pixels[i + 1])
					else:
						color = Color.TRANSPARENT if pixels[i] == transparent_index else palette[pixels[i]]
					color.a *= opacity
					var px: int = cel["X"] + x
					var py: int = cel["Y"] + y
					if color.a <= 0.0 or px < 0 or py < 0 or px >= width or py >= height:
						continue
					image.set_pixel(px, py, image.get_pixel(px, py).blend(color))
		sheet.blit_rect(image, Rect2i(0, 0, width, height), Vector2i(width * frame, 0))
	var base_name: String = path.get_file().get_basename()
	sheet.save_png(out_dir + "/" + base_name + ".png")
	var big: Image = sheet.duplicate()
	big.resize(sheet.get_width() * 4, sheet.get_height() * 4, Image.INTERPOLATE_NEAREST)
	big.save_png(out_dir + "/" + base_name + "_x4.png")
	var layer_names: PackedStringArray = []
	for layer in layers:
		layer_names.append("%s%s" % [layer["Name"], "" if layer["Flags"] & 1 else " (hidden)"])
	print("%s: %dx%d, %d frames, depth %d, ms %s\n  layers: %s\n  tags: %s" % [base_name, width, height, frames, depth, durations, ", ".join(layer_names), ", ".join(tags)])
