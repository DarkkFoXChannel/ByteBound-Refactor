class_name UiIcons
extends RefCounted

# Белые значки разделов — тема, а не конкретный предмет: молния — энергия, кирка — добыча, шестерня —
# производство. Верхняя панель и вкладки построек. Пиксельные рисунки 9×9 («X» — пиксель), рисуются
# вдвое крупнее, как буквы шрифта. Значок вкладки задаётся данными: Database.build_categories, третье поле

const SIZE: float = 18.0
const PATTERNS: Dictionary[String, PackedStringArray] = {
	"energy": [
		".....XXX.",
		"....XXX..",
		"...XXX...",
		"..XXXXXX.",
		".XXXXXX..",
		"....XXX..",
		"...XXX...",
		"..XX.....",
		".X.......",
	],
	"processes": [
		"..X.X.X..",
		".XXXXXXX.",
		"XX.....XX",
		".X.XXX.X.",
		"XX.XXX.XX",
		".X.XXX.X.",
		"XX.....XX",
		".XXXXXXX.",
		"..X.X.X..",
	],
	"storage": [
		".XXXXXXX.",
		"XXXXXXXXX",
		"XXXXXXXXX",
		"X.XXXXX.X",
		"XX.....XX",
		"XXXXXXXXX",
		"X.XXXXX.X",
		"XX.....XX",
		".XXXXXXX.",
	],
	"alerts": [
		"....X....",
		"...XXX...",
		"..XXXXX..",
		"..XXXXX..",
		"..XXXXX..",
		".XXXXXXX.",
		"XXXXXXXXX",
		".........",
		"...XXX...",
	],
	"mining": [
		"..XXXX...",
		".....XX..",
		".....XXX.",
		"....XX.X.",
		"...XX..XX",
		"..XX....X",
		".XX......",
		"XX.......",
		"X........",
	],
	"logistics": [
		"XX..XX...",
		".XX..XX..",
		"..XX..XX.",
		"...XX..XX",
		"....XX..X",
		"...XX..XX",
		"..XX..XX.",
		".XX..XX..",
		"XX..XX...",
	],
	"production": [
		"...X.X...",
		".X.XXX.X.",
		"..XXXXX..",
		"XXX...XXX",
		".XX...XX.",
		"XXX...XXX",
		"..XXXXX..",
		".X.XXX.X.",
		"...X.X...",
	],
	"base": [
		"....X....",
		"...XXX...",
		"..XXXXX..",
		".XXXXXXX.",
		"XXXXXXXXX",
		".XXXXXXX.",
		".XX...XX.",
		".XX...XX.",
		".XX...XX.",
	],
	"network": [
		"...XXX...",
		"...XXX...",
		"....X....",
		"....X....",
		".XXXXXXX.",
		".X.....X.",
		"XXX...XXX",
		"XXX...XXX",
		".........",
	],
	"lock": [
		"...XXX...",
		"..X...X..",
		"..X...X..",
		".XXXXXXX.",
		".XXXXXXX.",
		".XXX.XXX.",
		".XXX.XXX.",
		".XXXXXXX.",
		".XXXXXXX.",
	],
	"questbook": [
		".XXXXXXX.",
		"XX.....XX",
		"XX.XXX.XX",
		"XX.X.X.XX",
		"XX.XXX.XX",
		"XX.....XX",
		"XX.XXX.XX",
		"XX.....XX",
		".XXXXXXX.",
	],
}

static var textures: Dictionary[String, Texture2D] = {}

static func has_icon(id: String) -> bool:
	return PATTERNS.has(id)

# Текстура 9×9; показывать в TextureRect размером SIZE с фильтром NEAREST. Цвет — через modulate
static func get_texture(id: String) -> Texture2D:
	if not textures.has(id):
		textures[id] = UiStyle.make_pixel_texture(PATTERNS.get(id, PATTERNS["alerts"]), Color.WHITE)
	return textures[id]

static func make_icon(parent: Control, id: String, position: Vector2, color: Color = UiStyle.WHITE) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.texture = get_texture(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.position = position
	icon.size = Vector2.ONE * SIZE
	icon.modulate = color
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon
