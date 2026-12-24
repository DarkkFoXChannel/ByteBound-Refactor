class_name UiIcons
extends RefCounted

# Phosphor Bold. При импорте RGB задан белым, альфа берётся из SVG.
# Из 96×96 получаем в том числе 48×48 и 24×24 для сглаживания при масштабе ×1,5.
const SYMBOLS: Dictionary[String, Texture2D] = {
	"search": preload("res://UI/Theme/Phosphor/magnifying-glass-bold.svg"),
	"close": preload("res://UI/Theme/Phosphor/x-bold.svg"),
	"collapsed": preload("res://UI/Theme/Phosphor/caret-right-bold.svg"),
	"expanded": preload("res://UI/Theme/Phosphor/caret-down-bold.svg"),
	"recipe_arrow": preload("res://UI/Theme/Phosphor/arrow-right-bold.svg"),
	"settings": preload("res://UI/Theme/Phosphor/gear-six-bold.svg"),
	"bell": preload("res://UI/Theme/Phosphor/bell-bold.svg"),
	"hammer": preload("res://UI/Theme/Phosphor/hammer-bold.svg"),
	"backpack": preload("res://UI/Theme/Phosphor/backpack-bold.svg"),
	"book": preload("res://UI/Theme/Phosphor/book-open-bold.svg"),
	"book_quests": preload("res://UI/Theme/Phosphor/list-checks-bold.svg"),
	"book_recipes": preload("res://UI/Theme/Phosphor/tree-structure-bold.svg"),
	"book_production": preload("res://UI/Theme/Phosphor/chart-bar-bold.svg"),
	"book_grid": preload("res://UI/Theme/Phosphor/lightning-bold.svg"),
}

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
	return SYMBOLS.has(id) or PATTERNS.has(id)

# Для draw_texture_rect задавать фильтр самому рисующему Control при создании.
static func filter_for(id: String) -> CanvasItem.TextureFilter:
	return CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if SYMBOLS.has(id) else CanvasItem.TEXTURE_FILTER_NEAREST

static func get_texture(id: String) -> Texture2D:
	if SYMBOLS.has(id):
		return SYMBOLS[id]
	if not textures.has(id):
		textures[id] = UiStyle.make_pixel_texture(PATTERNS.get(id, PATTERNS["alerts"]), Color.WHITE)
	return textures[id]

static func set_button_icon(button: Button, id: String, side: int = int(SIZE)) -> void:
	button.icon = get_texture(id)
	button.texture_filter = filter_for(id)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", side)

static func set_close_icon(button: Button) -> void:
	set_button_icon(button, "close")
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_color_override("icon_" + state + "_color", UiStyle.LIGHT)

static func make_icon(parent: Control, id: String, position: Vector2, color: Color = UiStyle.WHITE, side: float = SIZE) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.texture = get_texture(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = filter_for(id)
	icon.position = position
	icon.size = Vector2.ONE * side
	icon.modulate = color
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon
