extends PanelContainer

signal pressed(item: String)

# У диска с ячейкой вместо числа — заполнение: процент и полоска внизу клетки
const FILL_REFRESH: float = 0.25
const FILL_BACK: Color = Color(0, 0, 0, 0.5)

@onready var button: Button = get_node("Button")
@onready var icon: TextureRect = get_node("MarginContainer/HBoxContainer/Icon")
@onready var amount_label: Label = get_node("MarginContainer/HBoxContainer/Amount")
@onready var fill: Control = get_node("Fill")

var item: String = ""
var disk_cell: StorageCell = null
var fill_timer: float = 0.0

func _ready() -> void:
	fill.draw.connect(_draw_fill)
	set_process(false)

func setup(new_item: String, amount: int) -> void:
	item = new_item
	icon.texture = Database.get_item_icon(item)
	disk_cell = GameManager.disks.get_cell(item)
	# Заполнение диска меняется само: машины кладут в сеть
	set_process(disk_cell != null)
	set_amount(amount)
	button.pressed.connect(func() -> void: pressed.emit(item))
	# Новая ячейка проявляется, а не выскакивает
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0 if amount > 0 else 0.45, 0.15)

func _process(delta: float) -> void:
	fill_timer += delta
	if fill_timer >= FILL_REFRESH:
		fill_timer = 0.0
		_update_fill()

# Закончившийся предмет остаётся на месте бледным нулём, чтобы ячейки не прыгали
func set_amount(amount: int) -> void:
	amount_label.text = str(amount)
	modulate.a = 1.0 if amount > 0 else 0.45
	if disk_cell:
		_update_fill()

func _update_fill() -> void:
	amount_label.text = "%d%%" % floori(_get_fill_ratio() * 100.0)
	fill.queue_redraw()

func _get_fill_ratio() -> float:
	return float(disk_cell.get_total_amount()) / disk_cell.capacity

func _draw_fill() -> void:
	if disk_cell == null:
		return
	# Под процентом, правее иконки (иконка 32 с отступом 4)
	var bar: Rect2 = Rect2(40, fill.size.y - 7, fill.size.x - 46, 3)
	fill.draw_rect(bar, FILL_BACK)
	fill.draw_rect(Rect2(bar.position, Vector2(bar.size.x * _get_fill_ratio(), bar.size.y)), StorageDrive.get_fill_color(disk_cell))
