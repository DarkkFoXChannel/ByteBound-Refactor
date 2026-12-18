class_name UiStyle
extends RefCounted

# Общий вид окон: тёмно-синие панели в цветах пака, чёрная обводка в пиксель, светлая фаска сверху
# и слева, углы скруглены на 2 пикселя без сглаживания. Оранжевый — выбранное, красный — чего не хватает

const NAVY_0: Color = Color("0d111c")
const NAVY_1: Color = Color("161c2e")
const NAVY_2: Color = Color("1f2740")
const NAVY_3: Color = Color("2c3756")
const STEEL: Color = Color("5d6c93")
const LIGHT: Color = Color("a9b1c7")
const WHITE: Color = Color("eef1f7")
const ORANGE: Color = Color("ff9a3c")
const RED: Color = Color("ef6a4c")
const GREEN: Color = Color("8fdc6a")
# Тень внутри вдавленной ячейки
const SLOT_SHADOW: Color = Color("05070c")
const RADIUS: int = 2
# Окна: обводка толще, чем у панелей внутри, и линия под шапкой
const WINDOW_BORDER: int = 2
const WINDOW_BORDER_COLOR: Color = Color("05070c")
const DIVIDER: Color = Color("3d4b72")
# Парящие плашки: прозрачность фона и скругление
const FLOATING_ALPHA: float = 0.8
const FLOATING_RADIUS: int = 4
const HUD_CORNER := Vector2(16, 6)
const HUD_BUTTON_SIZE := 28.0
const HUD_BUTTON_STEP := HUD_BUTTON_SIZE + 4.0
# Мягкие окна (макет B3, 2026-11-20): плотный синий, скругления, группы выделены фоном, а не рамками.
# Строки — NAVY_2, выбранная строка — NAVY_3 с оранжевой рамкой, второстепенный текст — LIGHT
const SOFT_WINDOW: Color = Color("1c2337")
const SOFT_SECTION: Color = Color("151b2c")
const SOFT_EDGE: Color = Color("0a0e19")
const SOFT_SLOT: Color = Color("0e1320")
const YELLOW: Color = Color("f2c224")
const FIRE: Color = Color("ff7a3c")

# Отображение в инвентаре, стройке и при обмене. Идентификаторы в мире и сейвах прежние.
const ITEM_NAMES_RU := {
	"Wood": "Древесина", "Stone": "Камень", "Coal": "Уголь", "Sand": "Песок", "Glass": "Стекло",
	"Raw Copper": "Медная руда", "Raw Tin": "Оловянная руда", "Raw Iron": "Железная руда", "Raw Gold": "Золотая руда",
	"Crushed Copper": "Дроблёная медь", "Crushed Tin": "Дроблёное олово", "Crushed Iron": "Дроблёное железо", "Crushed Gold": "Дроблёное золото",
	"Copper Ingot": "Медный слиток", "Tin Ingot": "Оловянный слиток", "Iron Ingot": "Железный слиток",
	"Gold Ingot": "Золотой слиток", "Bronze Ingot": "Бронзовый слиток", "Steel Ingot": "Стальной слиток",
	"Copper Wire": "Медная проволока", "Iron Gear": "Железная шестерня", "Blank Board": "Пустая плата",
	"Circuit": "Электросхема", "Processor": "Процессор", "Motor": "Мотор", "Heating Coil": "Нагревательная спираль",
	"Data Disk 1K": "Диск 1К", "Data Disk 4K": "Диск 4К", "Data Tape 16K": "Лента данных 16К",
	"Conveyor Belt": "Конвейер", "Underground Belt": "Подземная лента", "Robot Arm": "Манипулятор",
	"Pipe": "Труба", "Water Pump": "Водяной насос", "Boiler": "Котёл", "Steam Turbine": "Паровая турбина",
	"Backpack": "Рюкзак", "Network Link": "Сетевой модуль", "Beacon": "Маяк", "Storage Crate": "Ящик",
	"Planetary Terminal": "Планетарный терминал", "Warehouse": "Склад", "Advanced Warehouse": "Большой склад",
	"Forestry": "Лесхоз", "Stone Furnace": "Каменная печь", "Workbench": "Верстак", "Burner Generator": "Топливный генератор",
	"Crusher": "Дробилка", "Electric Drill": "Электробур", "Sapling": "Саженец", "Electric Furnace": "Электропечь",
	"Alloy Smelter": "Печь для сплавов", "Battery": "Аккумулятор", "Solar Panel": "Солнечная панель",
	"Network Core": "Ядро сети", "Storage Drive": "Накопитель", "Disk Workbench": "Верстак дисков", "CPU": "ЦП",
	"Assembler": "Сборщик", "Advanced Assembler": "Улучшенный сборщик", "Network Terminal": "Сетевой терминал",
	"Printer": "Принтер", "Scanner": "Сканер",
}

static func item_title(item: String) -> String:
	return GameManager.settings.menu_text(ITEM_NAMES_RU.get(item, item), item)
const MAGNIFIER: PackedStringArray = ["..XXX....", ".X...X...", "X.....X..", "X.....X..", "X.....X..", ".X...X...", "..XXX.X..", ".......X.", "........X"]

static func panel_style(bg: Color = NAVY_1, border: Color = Color.BLACK) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.set_border_width_all(1)
	style.border_color = border
	style.set_corner_radius_all(RADIUS)
	style.anti_aliasing = false
	return style

# Мягкая плашка: фон и скругление, рамка — только у выбранного. Отступов внутри нет
static func soft_style(bg: Color, radius: int, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_content_margin_all(0)
	style.anti_aliasing = false
	return style

# Панель с фаской: внешняя обводка и светлая линия по верху и левому краю внутри
static func make_panel(parent: Control, rect: Rect2, bg: Color = NAVY_1, light: Color = NAVY_3) -> Panel:
	var panel: Panel = Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel", panel_style(bg))
	parent.add_child(panel)
	var bevel: Panel = Panel.new()
	bevel.position = Vector2.ONE
	bevel.size = rect.size - Vector2(2, 2)
	bevel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bevel.add_theme_stylebox_override("panel", bevel_style(light))
	panel.add_child(bevel)
	return panel

# Парящая плашка (боковая панель машины, вкладки построек, карман): полупрозрачный фон,
# тонкая рамка, скругление и лёгкая тень — мир за ней виден
static func floating_style(bg: Color = NAVY_1, alpha: float = FLOATING_ALPHA, border: Color = DIVIDER) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(bg, alpha)
	style.set_border_width_all(1)
	style.border_color = border
	style.set_corner_radius_all(FLOATING_RADIUS)
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 2)
	style.anti_aliasing = false
	return style

# Боковые окна машин и сетевых устройств. После раскладки длинный текст может
# увеличить окно. Оно растёт влево, а при смене разрешения следует за правым краем.
static func dock_right(window: Control, animate: bool) -> void:
	const MARGIN: float = 10.0
	const TOP_LIMIT: float = 44.0
	const BOTTOM_LIMIT: float = 60.0
	window.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	window.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	window.grow_vertical = Control.GROW_DIRECTION_BOTH
	var area: Vector2 = window.get_parent_area_size()
	var bottom: float = maxf(area.y - BOTTOM_LIMIT - window.size.y, TOP_LIMIT)
	window.position.y = clampf(roundf((area.y - window.size.y) / 2.0), TOP_LIMIT, bottom)
	var inset := func(margin: float) -> void:
		window.position.x = window.get_parent_area_size().x - window.size.x - roundf(margin)
	inset.call(0.0 if animate else MARGIN)
	if animate:
		window.modulate.a = 0.0
		var tween: Tween = window.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_method(inset, 0.0, MARGIN, 0.12)
		tween.tween_property(window, "modulate:a", 1.0, 0.12)

# Окно: как панель, но обводка толще — отделяет окно от травы и построек
static func window_style(bg: Color = NAVY_1) -> StyleBoxFlat:
	var style: StyleBoxFlat = panel_style(bg, WINDOW_BORDER_COLOR)
	style.set_border_width_all(WINDOW_BORDER)
	style.set_corner_radius_all(RADIUS + 1)
	return style

static func make_window(parent: Control, rect: Rect2) -> Panel:
	var window: Panel = Panel.new()
	window.position = rect.position
	window.size = rect.size
	window.add_theme_stylebox_override("panel", window_style())
	parent.add_child(window)
	var bevel: Panel = Panel.new()
	bevel.position = Vector2.ONE * WINDOW_BORDER
	bevel.size = rect.size - Vector2.ONE * WINDOW_BORDER * 2
	bevel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bevel.add_theme_stylebox_override("panel", bevel_style())
	window.add_child(bevel)
	return window

# Новый размер панели или окна вместе с фаской (первый ребёнок)
static func resize_panel(panel: Panel, new_size: Vector2) -> void:
	panel.size = new_size
	var bevel: Control = panel.get_child(0)
	bevel.size = new_size - bevel.position * 2.0

# Заголовок окна — крупнее заголовков внутри окна (21 — шрифт Monocraft на нём ровный)
static func make_window_title(parent: Control, text: String, position: Vector2) -> Label:
	var label: Label = make_label(parent, text, position)
	label.label_settings = load("res://UI/Theme/window_title.tres")
	return label

# Линия в пиксель под шапкой окна
static func make_divider(parent: Control, rect: Rect2) -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.position = rect.position
	line.size = rect.size
	line.color = DIVIDER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	return line

# Фаска — светлая линия по верху и левому краю внутри обводки
static func bevel_style(light: Color = NAVY_3) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_width_top = 1
	style.border_width_left = 1
	style.border_color = light
	style.set_corner_radius_all(RADIUS - 1)
	style.anti_aliasing = false
	return style

# Вдавленная ячейка предмета: тёмное дно, тень по верху и левому краю внутри, светлая кромка снизу и справа
static func make_slot(parent: Control, rect: Rect2) -> Panel:
	var slot: Panel = Panel.new()
	slot.position = rect.position
	slot.size = rect.size
	slot.add_theme_stylebox_override("panel", panel_style(NAVY_0))
	parent.add_child(slot)
	for edge in [[2, 2, 0, 0, SLOT_SHADOW], [0, 0, 1, 1, NAVY_3]]:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color.TRANSPARENT
		style.border_width_top = edge[0]
		style.border_width_left = edge[1]
		style.border_width_bottom = edge[2]
		style.border_width_right = edge[3]
		style.border_color = edge[4]
		var inset: Panel = Panel.new()
		inset.position = Vector2.ONE
		inset.size = rect.size - Vector2(2, 2)
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.add_theme_stylebox_override("panel", style)
		slot.add_child(inset)
	return slot

# Рамка выделения вокруг rect
static func make_frame(parent: Control, rect: Rect2, color: Color = ORANGE, width: int = 2) -> Panel:
	var panel: Panel = Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.set_border_width_all(width)
	style.border_color = color
	style.set_corner_radius_all(RADIUS + 1)
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

static func make_label(parent: Control, text: String, position: Vector2, color: Color = WHITE, is_title: bool = false) -> Label:
	var label: Label = Label.new()
	var settings: LabelSettings = load("res://UI/Theme/title.tres" if is_title else "res://UI/Theme/text.tres").duplicate()
	settings.font_color = color
	label.label_settings = settings
	label.text = text
	label.position = position
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

# Обозначение клавиши внутри кнопки. При снятой привязке остаётся сама кнопка.
static func make_keycap(parent: Control, action: String) -> Label:
	var key := make_label(parent, "", Vector2.ZERO)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var style := panel_style(NAVY_0, STEEL)
	style.set_content_margin_all(0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	key.add_theme_stylebox_override("normal", style)
	update_keycap(key, action)
	return key

static func update_keycap(key: Label, action: String) -> void:
	const NAMES := {
		"PageUp": "PgUp", "PageDown": "PgDn", "Backspace": "Bksp", "Delete": "Del",
		"Insert": "Ins", "Space": "Spc", "Enter": "Ent", "CapsLock": "Caps",
	}
	var binding: String = GameManager.settings.get_binding_text(action)
	key.text = NAMES.get(binding, binding.replace("Kp ", "K"))
	key.visible = GameManager.settings.get_binding_key(action) != 0
	key.size = Vector2(maxf(18, key.get_minimum_size().x + 8), 18)

# Поле поиска: тёмное, в фокусе рамка светлее, шрифт окон
static func make_search_field(parent: Control, rect: Rect2, placeholder: String) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.position = rect.position
	field.size = rect.size
	field.placeholder_text = placeholder
	field.add_theme_stylebox_override("normal", panel_style(NAVY_0, NAVY_3))
	field.add_theme_stylebox_override("focus", panel_style(NAVY_0, STEEL))
	field.add_theme_font_override("font", load("res://Core/Fonts/Monocraft.ttf"))
	field.add_theme_font_size_override("font_size", 12)
	parent.add_child(field)
	return field

# Лупа для полей поиска: пиксельный рисунок 9×9, увеличенный вдвое
static func make_magnifier(parent: Control, position: Vector2, color: Color = STEEL) -> TextureRect:
	return make_pixel_icon(parent, MAGNIFIER, position, color)

# Значок из пиксельного рисунка строками («X» — пиксель цвета color), увеличенный в pixel раз
static func make_pixel_icon(parent: Control, pattern: PackedStringArray, position: Vector2, color: Color, pixel: int = 2) -> TextureRect:
	var texture: ImageTexture = make_pixel_texture(pattern, color)
	var icon: TextureRect = TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.position = position
	icon.size = texture.get_size() * pixel
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon

# Текстура из пиксельного рисунка; pixel — во сколько раз крупнее (для значков на кнопках)
static func make_pixel_texture(pattern: PackedStringArray, color: Color, pixel: int = 1) -> ImageTexture:
	var image: Image = Image.create(pattern[0].length() * pixel, pattern.size() * pixel, false, Image.FORMAT_RGBA8)
	for y in pattern.size():
		for x in pattern[y].length():
			if pattern[y][x] == "X":
				image.fill_rect(Rect2i(x * pixel, y * pixel, pixel, pixel), color)
	return ImageTexture.create_from_image(image)

static func make_icon(parent: Control, item: String, rect: Rect2, faded: bool = false) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.texture = Database.get_item_icon(item)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.position = rect.position
	icon.size = rect.size
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if faded:
		icon.modulate = Color(0.55, 0.55, 0.6, 0.8)
	parent.add_child(icon)
	return icon

# Число в ячейке: большие — короче (12k, 2M), чтобы влезали в угол
static func format_count(amount: int) -> String:
	if amount >= 1000000:
		return "%dM" % floori(amount / 1000000.0)
	if amount >= 10000:
		return "%dk" % floori(amount / 1000.0)
	return str(amount)
