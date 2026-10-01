class_name Beacon
extends Building

# Метка на местности: иконка и цвет на выбор, стрелка у края экрана и значок на карте (M)

const ICONS: Texture2D = preload("res://UI/Markers/Marker Icons.png")
const ICON_SIZE: int = 12
const ICON_COUNT: int = 8
const ICON_HOME: int = 0
const ICON_FLAG: int = 1
const COLORS: Array[Color] = [
	Color("f2e27a"), Color("ff6b6b"), Color("ffa94d"), Color("8cf08c"),
	Color("4fd0d8"), Color("6f9cff"), Color("d68cff"), Color("f4f1f2"),
]

# -1 — маяк только что поставили и ещё не настроили
var icon_index: int = -1
var color_index: int = 0
var show_arrow: bool = true

func _ready() -> void:
	# Первый маяк по умолчанию отмечает дом, остальные — флажки разных цветов
	if icon_index == -1:
		var count: int = GameManager.buildings.get_beacons().size()
		icon_index = ICON_HOME if count <= 1 else ICON_FLAG
		color_index = (count - 1) % COLORS.size()

func _draw() -> void:
	draw_texture_rect_region(ICONS, Rect2(-6, -12, ICON_SIZE, ICON_SIZE), get_icon_region(icon_index), get_color())

static func get_icon_region(index: int) -> Rect2:
	return Rect2(index * ICON_SIZE, 0, ICON_SIZE, ICON_SIZE)

func get_color() -> Color:
	return COLORS[color_index]

func set_marker(new_icon: int, new_color: int, new_show_arrow: bool) -> void:
	icon_index = new_icon
	color_index = new_color
	show_arrow = new_show_arrow
	queue_redraw()

func interact() -> void:
	EventBus.beacon_opened.emit(self)

func get_info() -> String:
	return item_name + "\nF  icon and color"

func get_save_data() -> Dictionary:
	return {Icon = icon_index, Color = color_index, Arrow = show_arrow}

func load_save_data(data: Dictionary) -> void:
	icon_index = data.get("Icon", ICON_FLAG)
	color_index = data.get("Color", 0)
	show_arrow = data.get("Arrow", true)
