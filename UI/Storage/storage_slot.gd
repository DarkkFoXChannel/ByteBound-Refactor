extends Control

signal pressed(item: String)

# Ячейка предмета в окнах хранилищ (ящик, накопитель, склад сети, верстак дисков): вдавленный квадрат
# UiStyle, иконка по центру, число — в правом нижнем углу с чёрной обводкой, большие числа короче (12k).
# У диска с ячейкой вместо числа — заполнение: процент и полоска по верху клетки
const SIZE := Vector2(48, 48)
const FILL_REFRESH: float = 0.25
const FILL_BACK: Color = Color(0, 0, 0, 0.6)

var item: String = ""
var disk_cell: StorageCell = null
var fill_timer: float = 0.0
var icon: TextureRect = null
var amount_label: Label = null
var fill: Control = null
var hover_frame: Panel = null

func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.make_slot(self, Rect2(Vector2.ZERO, SIZE)).mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon = TextureRect.new()
	icon.position = Vector2(8, 6)
	icon.size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	amount_label = UiStyle.make_label(self, "", Vector2(2, SIZE.y - 17))
	amount_label.size = Vector2(SIZE.x - 5.0, 16)
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fill = Control.new()
	fill.size = SIZE
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.draw.connect(_draw_fill)
	add_child(fill)
	hover_frame = UiStyle.make_frame(self, Rect2(Vector2(-1, -1), SIZE + Vector2(2, 2)), UiStyle.STEEL)
	hover_frame.visible = false
	# Кнопка поверх ячейки: наведение и щелчок (верстак дисков ловит pressed)
	var button: Button = Button.new()
	button.name = "Button"
	button.size = SIZE
	button.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(func() -> void: pressed.emit(item))
	button.mouse_entered.connect(func() -> void: hover_frame.visible = true)
	button.mouse_exited.connect(func() -> void: hover_frame.visible = false)
	UiJuice.attach(button, self)
	add_child(button)
	set_process(false)

func setup(new_item: String, amount: int) -> void:
	item = new_item
	icon.texture = Database.get_item_icon(item)
	disk_cell = GameManager.disks.get_cell(item)
	# Заполнение диска меняется само: машины кладут в сеть
	set_process(disk_cell != null)
	set_amount(amount)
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
	amount_label.text = UiStyle.format_count(amount)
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
	var bar: Rect2 = Rect2(4, 4, SIZE.x - 8.0, 3)
	fill.draw_rect(bar, FILL_BACK)
	fill.draw_rect(Rect2(bar.position, Vector2(bar.size.x * _get_fill_ratio(), bar.size.y)), StorageDrive.get_fill_color(disk_cell))
