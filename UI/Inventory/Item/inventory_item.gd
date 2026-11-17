extends HBoxContainer

# Строка кармана: иконка, название, число. Под курсором — подсветка, у постройки, которую ставим, —
# оранжевая рамка (рисуются в _draw позади содержимого)

@onready var icon: TextureRect = get_node("Icon")
@onready var name_label: Label = get_node("Name")
@onready var amount_label: Label = get_node("Amount")

var is_hovered: bool = false
var is_selected: bool = false

@export var amount: int:
	get:
		return int(amount_label.text)

func _ready() -> void:
	# Свои настройки текста: цвет названия меняется при наведении
	name_label.label_settings = name_label.label_settings.duplicate()
	name_label.label_settings.font_color = UiStyle.LIGHT

func set_item(item_name: String, item_amount: int) -> void:
	icon.texture = Database.get_item_icon(item_name)
	name_label.text = item_name
	amount_label.text = str(item_amount)

func add_item(added_amount: int) -> void:
	var current_amount: int = int(amount_label.text)
	amount_label.text = str(current_amount + added_amount)

func remove_item(removed_amount: int) -> void:
	var current_amount: int = int(amount_label.text)
	amount_label.text = str(current_amount - removed_amount)
	if amount <= 0:
		# Убрать из списка сразу: если предмет вернётся в этом же кадре,
		# новый слот должен получить то же имя
		get_parent().remove_child(self)
		queue_free()

func set_hovered(value: bool) -> void:
	if value != is_hovered:
		is_hovered = value
		name_label.label_settings.font_color = UiStyle.WHITE if is_hovered else UiStyle.LIGHT
		UiJuice.hover(self, is_hovered)
		queue_redraw()

func set_selected(value: bool) -> void:
	if value != is_selected:
		is_selected = value
		queue_redraw()

func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2(-2, 0), size + Vector2(4, 0))
	if is_hovered:
		draw_rect(rect, UiStyle.NAVY_3)
	if is_selected or is_hovered:
		_draw_outline(rect, UiStyle.ORANGE if is_selected else UiStyle.STEEL)

# Рамка в пиксель четырьмя прямоугольниками: линии с шириной на холсте с пиксельным шейдером не рисуются
func _draw_outline(rect: Rect2, color: Color) -> void:
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1)), color)
	draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - 1), Vector2(rect.size.x, 1)), color)
	draw_rect(Rect2(rect.position, Vector2(1, rect.size.y)), color)
	draw_rect(Rect2(rect.position + Vector2(rect.size.x - 1, 0), Vector2(1, rect.size.y)), color)
