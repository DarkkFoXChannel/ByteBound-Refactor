class_name Warehouse
extends Storage

# Адрес выхода — соседняя клетка относительно левого верхнего угла склада.
# Фильтр остаётся на месте, когда игрок перекладывает линию или кончается товар.
const PORTS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(2, -1),
	Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2),
	Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(-1, 2),
]
var filters: Dictionary[Vector2i, String] = {}
var last_served: Dictionary[String, Vector2i] = {}

static func outward(port: Vector2i) -> Vector2i:
	return port - port.clamp(Vector2i.ZERO, Vector2i(2, 2))

# 1 — выход, -1 — вход, 0 — пусто или линия проходит мимо.
func connection(port: Vector2i) -> int:
	var neighbor: Building = GameManager.buildings.get_building(cell + port)
	if neighbor is Conveyor or neighbor is RobotArm:
		var side := outward(port)
		return 1 if neighbor.direction == side else -1 if neighbor.direction == -side else 0
	return 0

func set_filter(port: Vector2i, item: String) -> void:
	if not PORTS.has(port):
		return
	if item == "":
		filters.erase(port)
	elif Database.items.has(item):
		filters[port] = item

# Новая поставка с ленты может тут же уехать целиком. Включаем в очередь и
# готовые руки, иначе медленный бур никогда не накормит их рядом с длинной лентой.
# Каждая линия получает за шаг не больше одного предмета. Забитую пропускаем.
func dispatch() -> void:
	if storage_cell.contents.is_empty():
		return
	var outlets: Array[Vector2i] = []
	for port in PORTS:
		if connection(port) > 0:
			outlets.append(port)
	for item: String in storage_cell.contents.keys():
		var start: int = outlets.find(last_served.get(item, Vector2i.ZERO)) + 1
		for i in outlets.size():
			var port: Vector2i = outlets[(start + i) % outlets.size()]
			var target: Building = GameManager.buildings.get_building(cell + port)
			if target is Conveyor and filters.get(port) == item:
				if not target.receive_from(item, -target.direction, -Vector2(target.direction) * 8.0):
					continue
			elif target is RobotArm and filters.get(port, item) == item:
				if not target.take_from_warehouse(item):
					continue
			else:
				continue
			remove(item, 1)
			last_served[item] = port
			if get_stock(item) == 0:
				break

func add(item: String, amount: int) -> void:
	super.add(item, amount)
	queue_redraw()

func remove(item: String, amount: int) -> void:
	super.remove(item, amount)
	queue_redraw()

# Полоска над воротами и реальный груз на стеллажах.
func _draw() -> void:
	var total: int = get_total_amount()
	var width: int = ceili(32.0 * total / capacity)
	if width > 0:
		draw_rect(Rect2(-16, 1, width, 2), UiStyle.ORANGE if total >= capacity else UiStyle.GREEN)
	var index: int = 0
	for item in storage_cell.contents:
		var rect := Rect2(-20 + index * 14, 6, 12, 12)
		draw_texture_rect(Database.get_item_icon(item), rect, false)
		index += 1
		if index == 3:
			break

func get_save_data() -> Dictionary:
	var data: Dictionary = super.get_save_data()
	data["Filters"] = filters
	data["LastServed"] = last_served
	return data

func load_save_data(data: Dictionary) -> void:
	super.load_save_data(data)
	filters.clear()
	for port: Vector2i in data.get("Filters", {}):
		set_filter(port, Database.get_current_name(data["Filters"][port]))
	last_served.assign(data.get("LastServed", {}))
	queue_redraw()
