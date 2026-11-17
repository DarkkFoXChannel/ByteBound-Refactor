extends Control

# Карман игрока — компактный список слева внизу: заголовок с числом типов, полоска заполнения и строки
# «иконка, название, число». Щелчки, колесо, перетаскивание и Q над строками —
# UI/Inventory/item_transfer.gd (он же переносит между карманом и хранилищем)
const ITEM_TRANSFER: GDScript = preload("res://UI/Inventory/item_transfer.gd")
const WIDTH: float = 208.0

@onready var inventory_item: Resource = preload("res://UI/Inventory/Item/inventory_item.tscn")

# Строки предметов: имя строки — название предмета
var inventory_item_container: VBoxContainer = null
var panel: PanelContainer = null
var types_label: Label = null
var items_label: Label = null
var bar_fill: ColorRect = null
var bar_ratio: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	EventBus.add_item_to_new_slot.connect(_on_add_item_to_new_slot)
	EventBus.add_item_to_existing_slot.connect(_on_add_item_to_existing_slot)
	EventBus.remove_item_from_existing_slot.connect(_on_remove_item_from_existing_slot)
	EventBus.update_limits_data_label.connect(_on_update_limits_data_label)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)

	GameManager.player_inventory_ui = self

	EventBus.request_limits_labels_info.emit()
	# Слой переноса стопок рисуется поверх всех окон: последним в слое интерфейса
	var transfer: Control = ITEM_TRANSFER.new()
	transfer.name = "ItemTransfer"
	get_parent().add_child.call_deferred(transfer)

func _process(_delta: float) -> void:
	var hovered: Control = get_hovered_inv_slot()
	for slot in inventory_item_container.get_children():
		slot.set_hovered(slot == hovered)

# Панель растёт вверх от левого нижнего угла: парящая плашка, заголовок, полоска, строки
func _build() -> void:
	panel = PanelContainer.new()
	var style: StyleBoxFlat = UiStyle.floating_style()
	style.set_content_margin_all(1)
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 10.0
	panel.offset_bottom = -10.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	add_child(panel)
	var margin: MarginContainer = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 4 if side != "left" else 5)
	panel.add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)

	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	var backpack: TextureRect = UiStyle.make_icon(header, "Backpack", Rect2())
	backpack.custom_minimum_size = Vector2(24, 24)
	var title: Label = UiStyle.make_label(header, "Pockets", Vector2.ZERO)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	types_label = UiStyle.make_label(header, "0/0", Vector2.ZERO, UiStyle.LIGHT)
	types_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var limits: HBoxContainer = HBoxContainer.new()
	limits.add_theme_constant_override("separation", 6)
	column.add_child(limits)
	var bar: ColorRect = ColorRect.new()
	bar.color = UiStyle.NAVY_0
	bar.custom_minimum_size = Vector2(0, 5)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	limits.add_child(bar)
	bar_fill = ColorRect.new()
	bar_fill.color = UiStyle.STEEL
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(bar_fill)
	bar.resized.connect(_resize_bar)
	items_label = UiStyle.make_label(limits, "0/0", Vector2.ZERO, UiStyle.LIGHT)

	inventory_item_container = VBoxContainer.new()
	inventory_item_container.add_theme_constant_override("separation", 0)
	column.add_child(inventory_item_container)

func get_hovered_inv_slot() -> HBoxContainer:
	if not GameManager.is_mouse_in_window:
		return null
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var slots: Array = inventory_item_container.get_children()
	for slot in slots:
		if slot.get_global_rect().has_point(mouse_pos):
			return slot
	return null

# Для переноса мышью: куда можно отпустить стопку
func get_drop_rect() -> Rect2:
	return panel.get_global_rect()

# Куда прилетает предмет: его строка, а если её нет — середина кармана
func get_drop_point(item: String) -> Vector2:
	var slot: Control = inventory_item_container.get_node_or_null(NodePath(item)) as Control
	return slot.get_global_rect().get_center() if slot else get_drop_rect().get_center()

func _on_add_item_to_new_slot(item: String, amount: int) -> void:
	var item_instance: Node = inventory_item.instantiate()
	item_instance.name = item

	inventory_item_container.add_child(item_instance)
	item_instance.set_item(item, amount)
	# Новая строка проявляется, а не выскакивает
	item_instance.modulate.a = 0.0
	item_instance.create_tween().tween_property(item_instance, "modulate:a", 1.0, 0.15)

func _on_add_item_to_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory_item_container.get_node(item)
	item_slot.add_item(amount)

func _on_remove_item_from_existing_slot(item: String, amount: int) -> void:
	var item_slot: HBoxContainer = inventory_item_container.get_node(item)
	item_slot.remove_item(amount)

func _on_update_limits_data_label(current_items_amount: int, current_types_amount: int, default_stacksize: int, max_item_types: int):
	var limit: int = default_stacksize * max_item_types
	types_label.text = "%d/%d" % [current_types_amount, max_item_types]
	items_label.text = "%d/%d" % [current_items_amount, limit]
	types_label.label_settings.font_color = UiStyle.ORANGE if current_types_amount >= max_item_types else UiStyle.LIGHT
	bar_ratio = clampf(float(current_items_amount) / maxf(limit, 1.0), 0.0, 1.0)
	_resize_bar()

# Заполненная часть полоски; полоску раскладывает контейнер, поэтому пересчёт и при её изменении
func _resize_bar() -> void:
	var bar: Control = bar_fill.get_parent()
	bar_fill.size = Vector2(roundf(bar.size.x * bar_ratio), bar.size.y)

# Подсветить постройку, которую сейчас ставим
func _on_build_mode_changed(item: String) -> void:
	for slot in inventory_item_container.get_children():
		slot.set_selected(slot.name == item)
