extends Control

# Вид сверху: 12 соседей тех же клеток, что в мире. Линию можно настроить
# до её прокладки и до прихода груза. Кнопки не трогают предметы в кармане.
const ARROW := ["...X...", "...XX..", "XXXXXX.", "XXXXXXX", "XXXXXX.", "...XX..", "...X..."]
const INPUT := Color("4aa8ff")
const PITCH := 30
const PALETTE_X := 158
const COLUMNS := 6

var warehouse: Warehouse
var selected: Vector2i
var ports: Dictionary[Vector2i, Button] = {}
var flows: Dictionary[Vector2i, int] = {}
var goods: Dictionary[String, Button] = {}
var status: Label
var cargo: Label
var hovered_item: String = ""
var fill: ColorRect

func setup(target: Warehouse) -> void:
	warehouse = target
	custom_minimum_size = Vector2(324, 202)
	UiStyle.make_divider(self, Rect2(0, 0, custom_minimum_size.x, 1))
	UiStyle.make_label(self, _t("1. Выход", "1. Outlet"), Vector2(0, 8), UiStyle.LIGHT, &"Category")
	UiStyle.make_label(self, _t("2. Груз", "2. Cargo"), Vector2(PALETTE_X, 8), UiStyle.LIGHT, &"Category")
	UiStyle.make_icon(self, warehouse.item_name, Rect2(34, 58, 80, 80))
	UiStyle.make_divider(self, Rect2(42, 138, 64, 5))
	fill = UiStyle.make_divider(self, Rect2(42, 138, 0, 5))
	var footer := HBoxContainer.new()
	footer.position = Vector2(0, 183)
	footer.size.x = custom_minimum_size.x
	footer.add_theme_constant_override("separation", 8)
	add_child(footer)
	status = UiStyle.make_label(footer, "", Vector2.ZERO, UiStyle.ORANGE)
	cargo = UiStyle.make_label(footer, "", Vector2.ZERO)
	cargo.size_flags_horizontal = SIZE_EXPAND_FILL
	cargo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	selected = Warehouse.PORTS.front()
	for port in Warehouse.PORTS:
		if warehouse.connection(port) > 0:
			selected = port
			break
	for port in Warehouse.PORTS:
		var pos := Vector2(port + Vector2i.ONE) * PITCH + Vector2(0, 28)
		var button := _button(pos)
		ports[port] = button
		button.gui_input.connect(_port_input.bind(port))
		var arrow := UiStyle.make_pixel_icon(button, ARROW, Vector2(7, 7), Color.WHITE)
		arrow.name = "Arrow"
		arrow.pivot_offset = Vector2(7, 7)
		var icon := UiStyle.make_icon(button, warehouse.item_name, Rect2(2, 2, 24, 24))
		icon.name = "Cargo"
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.position = Vector2(PALETTE_X, 28)
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)
	for item: String in Database.items:
		if Database.items[item]["Type"] not in ["Material", "Component"] or not Database.is_item_open(item):
			continue
		var button := _button(Vector2.ZERO, grid)
		button.custom_minimum_size = Vector2(26, 26)
		goods[item] = button
		var icon := UiStyle.make_icon(button, item, Rect2(1, 1, 24, 24))
		icon.name = "Cargo"
		button.pressed.connect(_pick.bind(item))
		button.mouse_entered.connect(func() -> void: hovered_item = item)
		button.mouse_exited.connect(func() -> void: hovered_item = "")
	refresh()

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func _button(pos: Vector2, parent: Control = self) -> Button:
	var button := Button.new()
	button.position = pos
	button.custom_minimum_size = Vector2.ONE * (PITCH - 2)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.NAVY_3, 3))
	button.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.STEEL, 3))
	button.add_theme_stylebox_override("disabled", UiStyle.soft_style(UiStyle.NAVY_0, 3))
	parent.add_child(button)
	return button

func _port_input(event: InputEvent, port: Vector2i) -> void:
	if not event is InputEventMouseButton or not event.pressed or warehouse.connection(port) < 0:
		return
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	selected = port
	if event.button_index == MOUSE_BUTTON_RIGHT:
		warehouse.set_filter(selected, "")
	refresh()

func _pick(item: String) -> void:
	if warehouse.connection(selected) < 0:
		return
	warehouse.set_filter(selected, "" if warehouse.filters.get(selected) == item else item)
	refresh()

func refresh() -> void:
	for port in ports:
		var button := ports[port]
		var flow: int = warehouse.connection(port)
		flows[port] = flow
		var item: String = warehouse.filters.get(port, "")
		button.disabled = flow < 0
		var bg := Color("405073") if selected == port else UiStyle.NAVY_0
		button.add_theme_stylebox_override("normal", UiStyle.soft_style(bg, 3))
		var arrow: TextureRect = button.get_node("Arrow")
		arrow.visible = flow < 0 or item == ""
		arrow.rotation = Vector2(Warehouse.outward(port) * (-1 if flow < 0 else 1)).angle()
		arrow.modulate = INPUT if flow < 0 else UiStyle.ORANGE if flow > 0 else UiStyle.LIGHT
		var icon: TextureRect = button.get_node("Cargo")
		icon.visible = not arrow.visible
		if icon.visible:
			icon.texture = Database.get_item_icon(item)
			icon.modulate.a = 1.0 if flow > 0 else 0.55
	for item in goods:
		var chosen: bool = warehouse.filters.get(selected) == item
		goods[item].add_theme_stylebox_override("normal", UiStyle.soft_style(Color("405073") if chosen else UiStyle.NAVY_0, 3))
	update_stock()

func update_stock() -> void:
	var total: int = warehouse.get_total_amount()
	fill.size.x = ceilf(64.0 * total / warehouse.capacity)
	fill.color = UiStyle.ORANGE if total >= warehouse.capacity else UiStyle.GREEN
	for item in goods:
		goods[item].get_node("Cargo").modulate.a = 1.0 if warehouse.get_stock(item) > 0 else 0.5

func _process(_delta: float) -> void:
	if not is_instance_valid(warehouse):
		return
	for port in ports:
		if flows[port] != warehouse.connection(port):
			refresh()
			break
	var item: String = warehouse.filters.get(selected, "")
	var arm: bool = GameManager.buildings.get_building(warehouse.cell + selected) is RobotArm
	if flows[selected] < 0:
		status.text = _t("Вход", "Input")
		cargo.text = "—"
		return
	if flows[selected] == 0:
		status.text = _t("Нет линии", "Disconnected")
	elif arm:
		status.text = _t("Рука", "Arm")
	else:
		status.text = _t("Лента", "Belt")
	if hovered_item != "":
		item = hovered_item
	if item != "":
		cargo.text = "%s ×%d" % [UiStyle.item_title(item), warehouse.get_stock(item)]
	else:
		cargo.text = _t("Автовыбор", "Automatic") if arm else _t("Без фильтра", "No filter")
