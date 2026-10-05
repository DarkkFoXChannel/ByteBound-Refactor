extends SceneTree

# Рука пака без изменений, для клетки 16: слой руки по позам (влево, вверх-влево, вверх, вверх-вправо,
# вправо, вниз-вправо, вниз) — кадры 48x48, и основание отдельно
const PATH := "res://Tiny Factory/Source/Robotic_Arms.aseprite"

var width: int
var height: int
var depth: int
var transparent_index: int
var palette: Array[Color] = []
var layers: Array[Dictionary] = []
var frame_cels: Array = []

func _initialize() -> void:
	_read(PATH)
	var poses: Array[int] = [8, 9, 10, 11, 12, 14, 15]
	var sheet: Image = Image.create(48 * poses.size(), 48, false, Image.FORMAT_RGBA8)
	for index in poses.size():
		sheet.blit_rect(_compose(poses[index], 1), Rect2i(0, 0, 48, 48), Vector2i(48 * index, 0))
	var base: Image = _compose(8, 0).get_region(Rect2i(16, 16, 16, 16))
	sheet.save_png(ProjectSettings.globalize_path("res://Entities/Buildings/RobotArm/Robot Arm.png"))
	base.save_png(ProjectSettings.globalize_path("res://Entities/Buildings/RobotArm/Robot Arm Base.png"))
	print("arm sheet ", sheet.get_size())
	quit()

func _string(data: PackedByteArray, at: int) -> Array:
	var length: int = data.decode_u16(at)
	return [data.slice(at + 2, at + 2 + length).get_string_from_utf8(), at + 2 + length]

func _read(path: String) -> void:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var frames: int = data.decode_u16(6)
	width = data.decode_u16(8)
	height = data.decode_u16(10)
	depth = data.decode_u16(12)
	transparent_index = data[28]
	var at: int = 128
	for frame in frames:
		var frame_size: int = data.decode_u32(at)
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

func _compose(frame: int, only_layer: int) -> Image:
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	for cel in frame_cels[frame]:
		if cel["Layer"] != only_layer:
			continue
		var source: Dictionary = cel
		if cel["Type"] == 1:
			for linked in frame_cels[cel["Link"]]:
				if linked["Layer"] == cel["Layer"]:
					source = linked
		if not source.has("Pixels"):
			continue
		var pixels: PackedByteArray = source["Pixels"]
		var bytes: int = depth / 8
		for y in source["H"]:
			for x in source["W"]:
				var i: int = (y * source["W"] + x) * bytes
				var color: Color
				if depth == 32:
					color = Color8(pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3])
				else:
					color = Color.TRANSPARENT if pixels[i] == transparent_index else palette[pixels[i]]
				var px: int = cel["X"] + x
				var py: int = cel["Y"] + y
				if color.a <= 0.0 or px < 0 or py < 0 or px >= width or py >= height:
					continue
				image.set_pixel(px, py, image.get_pixel(px, py).blend(color))
	return image
