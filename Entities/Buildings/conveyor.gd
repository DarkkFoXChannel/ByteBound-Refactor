class_name Conveyor
extends Building

# Конвейер: везёт предметы в сторону direction и отдаёт тому, что стоит впереди: следующему
# конвейеру, машине (только на её вход) или ящику. Берёт сзади и с боков, но не спереди.
# Место на ленте одно — её середина: все ленты двигаются общими шагами, и за шаг предмет
# переезжает в середину следующей ленты, если она освобождается, поэтому предметы всегда идут
# ровно, по одному на клетку. Предмет — {Id, Item, From}: From — откуда (от середины ленты)
# он едет к середине за текущий шаг. Предметы рисует дочерний слой Items поверх всех лент,
# чтобы на стыке клеток их не закрывала соседняя лента

# Шаг — четверть секунды игрового времени: за шаг предмет проходит клетку
const STEP_TIME: float = 0.25
# Лента из пака Tiny Factory: лист из 8 кадров по 96x64. В кадре два квадрата поворотов 32x32
# (по часовой и против), отрезки 16x48 вверх и вниз и 48x16 влево и вправо — с торцами на концах.
# Шевроны бегут медленнее предметов, иначе лента рябит
const SHEET: Texture2D = preload("res://Tiny Factory/Assets/Automation Components/Conveyor_Belt.png")
const SHEET_FRAME_WIDTH: float = 96.0
const FRAMES: int = 8
const FPS: float = 10.0
const TILE: float = 16.0
const ITEM_SIZE: float = 12.0
const CAP_START: int = 1
const CAP_END: int = 2
# Стыки с постройками: лента несёт в постройку впереди, лента забирает из машины сзади
const EDGE_INPUT: int = 1
const EDGE_OUTPUT: int = 2
# Предмет, который сейчас разбирается, для дошедших до него по кругу: STACK_MOVING — считается, что
# уедет, STACK_RELIED — на это уже положились, STACK_STAYING — считается, что стоит
const STACK_MOVING: int = 0
const STACK_RELIED: int = 1
const STACK_STAYING: int = 2

static var ghost_textures: Dictionary = {}
# Шаг лент: какой шаг уже разобран, и решения этого шага по номерам предметов
static var resolved_step: int = -1
# Часы лент — игровое время, которое прибавляет первый конвейер в каждом тике физики (с учётом
# Engine.time_scale: при ускорении тиков столько же, но каждый длиннее)
static var clock: float = 0.0
static var clock_frame: int = -1
static var clock_delta: float = 0.0
static var next_item_id: int = 0
static var step_moves: Dictionary = {}
static var step_targets: Dictionary = {}
static var step_stack: Dictionary = {}
static var step_claims: Dictionary = {}

@onready var items_layer: Node2D = get_node("Items")

var direction: Vector2i = Vector2i.RIGHT
# Предмет на ленте — не больше одного
var items: Array[Dictionary] = []
# В старых сохранениях на одной клетке могли оказаться несколько грузов.
# Они выходят по одному, прежде чем лента примет новый предмет.
var _legacy_items: Array[String] = []
# Поворот: 0 — лента прямая, -1 — заходит слева от направления движения, 1 — справа
var bend: int = 0
# Направление, для которого найдена форма ленты
var shape_direction: Vector2i = Vector2i.ZERO
var drawn_key: Vector4i = Vector4i.MAX
var drew_items: bool = false
var edges: int = 0

func _ready() -> void:
	items_layer.draw.connect(_draw_items)

func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() != clock_frame:
		clock_frame = Engine.get_physics_frames()
		clock += delta
		clock_delta = delta
	var step: int = floori(clock / STEP_TIME)
	if step != resolved_step:
		_resolve_step(step)

func _process(_delta: float) -> void:
	# Форма ленты держится, пока её прежний вход её кормит: новая лента сзади не превращает
	# поворот в прямую (кольцо остаётся кольцом, а новая лента подаёт в поворот сбоку),
	# а новая лента сбоку не превращает прямую в поворот. Повёрнутая лента ищет форму заново
	if direction != shape_direction or not _is_fed_from(get_entry_cell(), bend == 0):
		bend = _find_bend()
		shape_direction = direction
	var key: Vector4i = _get_texture_key()
	if key != drawn_key:
		drawn_key = key
		queue_redraw()
	var new_edges: int = _find_edges()
	if drew_items or not items.is_empty() or new_edges != edges:
		items_layer.queue_redraw()
	edges = new_edges
	drew_items = not items.is_empty()

# Сколько пройдено от начала текущего шага (0..1) — для плавного рисования между тиками
static func get_step_phase() -> float:
	var since_step: float = clock - floorf(clock / STEP_TIME) * STEP_TIME + Engine.get_physics_interpolation_fraction() * clock_delta
	return clampf(since_step / STEP_TIME, 0.0, 1.0)

# ---------- шаг всех лент ----------

# Новый шаг: предметы доезжают до середин своих лент, потом решается, кто куда едет дальше.
# Решение идёт от головы очереди: предмет едет, если следующая лента пуста или её предмет тоже
# уезжает, поэтому место, освобождённое передним, в том же шаге занимает задний и пробелов не
# остаётся. Кольцо, где все ленты заняты, крутится целиком. На ленту сначала въезжает предмет с её
# входа (основная линия), а уже потом — с ленты сбоку
static func _resolve_step(step: int) -> void:
	resolved_step = step
	var belts: Array[Conveyor] = []
	var warehouses: Array[Warehouse] = []
	var grid: Dictionary = GameManager.buildings.buildings
	step_targets.clear()
	for tile: Vector2i in grid:
		var building: Building = grid[tile]
		if building is Warehouse and building.cell == tile:
			warehouses.append(building)
		if building is UndergroundBelt and building.cell == tile:
			for segment in building.segments:
				_schedule_belt(segment, belts)
		elif building is Conveyor:
			_schedule_belt(building, belts)
	step_moves.clear()
	step_stack.clear()
	step_claims.clear()
	# Откат решений может стереть уже разобранные предметы — их разбирают заново
	var pending: bool = true
	while pending:
		pending = false
		for belt in belts:
			if not step_moves.has(belt.items[0]["Id"]):
				pending = true
				_can_move(belt)
	# Сначала все уезжающие снимаются с лент, потом встают на новые места
	var moving: Array = []
	for belt in belts:
		var entry: Dictionary = belt.items[0]
		if step_moves[entry["Id"]]:
			moving.append([belt, belt._take_item(), step_targets[entry["Id"]]])
	for move in moving:
		move[0]._apply_move(move[1], move[2])
	for warehouse in warehouses:
		warehouse.dispatch()

static func _schedule_belt(belt: Conveyor, belts: Array[Conveyor]) -> void:
	if belt.items.is_empty():
		return
	belt.items[0]["From"] = Vector2.ZERO
	var next := belt._get_next_belt()
	if next:
		step_targets[belt.items[0]["Id"]] = next
		belts.append(belt)
	else:
		# Сначала реально отдаём груз. Каждый вход видит остаток места
		# после предыдущих, а очередь поедет только на свободную клетку.
		belt._hand_over()

static func _can_move(belt: Conveyor) -> bool:
	var entry: Dictionary = belt.items[0]
	var id: int = entry["Id"]
	if step_moves.has(id):
		return step_moves[id]
	if step_stack.has(id):
		if step_stack[id] == STACK_STAYING:
			return false
		step_stack[id] = STACK_RELIED
		return true
	var result: bool = false
	var next: Conveyor = step_targets.get(id)
	if next != null:
		var moves_before: int = step_moves.size()
		var claims_before: int = step_claims.size()
		step_stack[id] = STACK_MOVING
		result = _can_take(belt, next, id)
		# Предметы по кругу рассчитывали, что этот уедет, а он стоит — их решения неверны
		if not result and step_stack[id] == STACK_RELIED:
			_roll_back(moves_before, claims_before)
		step_stack.erase(id)
	step_moves[id] = result
	return result

static func _can_take(belt: Conveyor, next: Conveyor, id: int) -> bool:
	if not next._legacy_items.is_empty():
		return false
	# Сбоку въезжают, только если предмет с входа ленты не может уехать, пока этот стоит. Если же
	# его путь идёт по кругу через этот боковой, первым едет боковой
	if next.get_entry_cell() != belt.cell:
		var main: Conveyor = _surface_belt(next.get_entry_cell())
		if main and not main.items.is_empty() and main._get_next_belt() == next:
			var moves_before: int = step_moves.size()
			var claims_before: int = step_claims.size()
			step_stack[id] = STACK_STAYING
			if _can_move(main):
				return false
			_roll_back(moves_before, claims_before)
			step_stack[id] = STACK_MOVING
	var slot: int = next.get_instance_id()
	if step_claims.has(slot):
		return false
	if (next.items.is_empty() or _can_move(next)) and not step_claims.has(slot):
		step_claims[slot] = id
		return true
	return false

# Стереть решения и занятые места, появившиеся с этого момента: их разберут заново
static func _roll_back(moves_before: int, claims_before: int) -> void:
	var ids: Array = step_moves.keys()
	for index in range(moves_before, ids.size()):
		step_moves.erase(ids[index])
	var slots: Array = step_claims.keys()
	for index in range(claims_before, slots.size()):
		step_claims.erase(slots[index])

static func _surface_belt(tile: Vector2i) -> Conveyor:
	var building: Building = GameManager.buildings.get_building(tile)
	if building is UndergroundBelt:
		return building.segments.front() if tile == building.cell else building.segments.back()
	return building as Conveyor

# Лента впереди, которая берёт с этой стороны (прямо, на поворот или сбоку), или null
func _get_next_belt() -> Conveyor:
	var next: Conveyor = _surface_belt(cell + direction)
	return next if next and next.accepts_items_from(-direction) else null

func _hand_over() -> void:
	var target: Building = GameManager.buildings.get_building(cell + direction)
	if target == null or target is Conveyor or not target.accepts_items_from(-direction) or not target.takes_from_belts():
		return
	if target.insert_item(items[0]["Item"], 1) != 1:
		return
	var entry: Dictionary = _take_item()
	if target is Storage and entry.get("FromDrill", false):
		EventBus.drill_delivery.emit()

func _take_item() -> Dictionary:
	var entry: Dictionary = items.pop_front()
	if not _legacy_items.is_empty():
		items.append(_new_item(_legacy_items.pop_front(), Vector2.ZERO))
	return entry

func _apply_move(entry: Dictionary, next: Conveyor) -> void:
	entry["From"] = Vector2(cell - next.cell) * TILE
	next.items.append(entry)

func _new_item(item: String, from: Vector2) -> Dictionary:
	next_item_id += 1
	GameManager.discover(item)
	return {Id = next_item_id, Item = item, From = from}

func accepts_items_from(from: Vector2i) -> bool:
	return from != direction

# Новый предмет выезжает от начала ленты к её середине за этот шаг, в ногу с остальными
func insert_item(item: String, amount: int) -> int:
	if amount <= 0 or not items.is_empty():
		return 0
	items.append(_new_item(item, Vector2(get_entry_cell() - cell) * TILE / 2.0))
	return 1

# Предмет от руки с этой стороны (from — от этой ленты к руке): рука держит его над серединой ленты,
# hand — где захват относительно середины ленты, оттуда предмет и опускается
func receive_from(item: String, from: Vector2i, hand: Vector2 = Vector2.ZERO, from_drill: bool = false) -> bool:
	if not can_receive_from(from):
		return false
	var entry: Dictionary = _new_item(item, hand)
	if from_drill:
		entry["FromDrill"] = true
	items.append(entry)
	return true

func can_receive_from(from: Vector2i) -> bool:
	return from != direction and items.is_empty()

func rotate_clockwise() -> void:
	direction = Vector2i(-direction.y, direction.x)

# Рука берёт с ленты то, что под её захватом: предмет у середины ленты (ближе полуклетки)
func get_takeable_items() -> Array[String]:
	var result: Array[String] = []
	if not items.is_empty() and _is_under_hand(items[0]):
		result.append(items[0]["Item"])
	return result

func extract_item(item: String, amount: int) -> int:
	if amount <= 0 or items.is_empty() or items[0]["Item"] != item or not _is_under_hand(items[0]):
		return 0
	_take_item()
	return 1

func _is_under_hand(entry: Dictionary) -> bool:
	return (entry["From"] * (1.0 - get_step_phase())).length() <= TILE / 2.0

func get_insert_space(_item: String) -> int:
	return 1 if items.is_empty() else 0

func can_accept_item(_item: String) -> bool:
	return true

func get_stock(item: String) -> int:
	return get_contents().get(item, 0)

# ---------- вид ----------

# Лента поворачивает, если сзади её никто не кормит, а сбоку в неё смотрит ровно одна лента
func _find_bend() -> int:
	if _is_fed_from(cell - direction, true):
		return 0
	var left: Vector2i = Vector2i(direction.y, -direction.x)
	var from_left: bool = _is_fed_from(cell + left, false)
	if from_left == _is_fed_from(cell - left, false):
		return 0
	return -1 if from_left else 1

func _is_fed_from(from: Vector2i, with_machines: bool) -> bool:
	var neighbor: Building = GameManager.buildings.get_building(from)
	if neighbor is UndergroundBelt:
		return neighbor.outlet == from and from + neighbor.direction == cell
	if neighbor is Conveyor:
		return from + (neighbor as Conveyor).direction == cell
	# Постройка кормит ленту, которая стоит у её выхода (бур — под жёлобом) и уходит от неё
	if with_machines and neighbor != null:
		if neighbor is Warehouse:
			return from == cell - direction and neighbor.filters.has(cell - neighbor.cell)
		return from == cell - direction and neighbor.get_output_belt() == self
	return false

# Клетка, со стороны которой лента начинается: сзади, а на повороте — сбоку
func get_entry_cell() -> Vector2i:
	return cell + Vector2i(direction.y, -direction.x) * -bend if bend != 0 else cell - direction

func _get_texture_key() -> Vector4i:
	var caps: int = 0
	if not _is_fed_from(cell - direction, false):
		caps |= CAP_START
	# Лента, которая смотрит в бок другой ленты, кончается без торца: упирается в её борт
	if _get_next_belt() == null:
		caps |= CAP_END
	var frame: int = int(Time.get_ticks_msec() / 1000.0 * FPS) % FRAMES
	return Vector4i(roundi(Vector2(direction).angle() / (PI / 2.0)), bend, caps, frame)

# Лента — кусок отрезка пака на всю клетку: торец в начале, середина или торец в конце, а одиночная
# лента — половинки обоих торцов. Поворот — плитка поворота из пака
func _draw() -> void:
	var frame_x: float = drawn_key.w * SHEET_FRAME_WIDTH
	if bend != 0:
		_draw_corner_tile(frame_x, get_entry_cell() - cell)
		return
	var caps: int = drawn_key.z
	var origin: Vector2 = _get_strip_origin(direction) + Vector2(frame_x, 0)
	if caps == CAP_START | CAP_END:
		_draw_strip_half(origin, 0, false)
		_draw_strip_half(origin, 2, true)
		return
	# Куски отрезка — по порядку слева направо (сверху вниз); у ленты влево и вверх начало справа (снизу)
	var forward_positive: bool = direction == Vector2i.RIGHT or direction == Vector2i.DOWN
	var piece: int = 1
	if caps == CAP_START:
		piece = 0 if forward_positive else 2
	elif caps == CAP_END:
		piece = 2 if forward_positive else 0
	_draw_strip_half(origin, piece, false)
	_draw_strip_half(origin, piece, true)

# Половина куска отрезка: 0 — левый (верхний) торец, 1 — середина, 2 — правый (нижний) торец
func _draw_strip_half(origin: Vector2, piece: int, second_half: bool) -> void:
	var shift: float = 8.0 if second_half else 0.0
	if direction.y == 0:
		draw_texture_rect_region(SHEET, Rect2(shift - 8.0, -8.0, 8, 16), Rect2(origin + Vector2(piece * 16 + shift, 0), Vector2(8, 16)))
	else:
		draw_texture_rect_region(SHEET, Rect2(-8.0, shift - 8.0, 16, 8), Rect2(origin + Vector2(0, piece * 16 + shift), Vector2(16, 8)))

# Плитка поворота 16x16 из пака. Каждый квадрат 32x32 в листе пака — это четыре плитки поворота,
# нарисованные вместе: в каждой четверти свой поворот со скруглённым внешним углом. В первом квадрате
# лента идёт по кругу по часовой (поворот направо), во втором — против. Нужна четверть, у которой
# внешний угол напротив входа и выхода
func _draw_corner_tile(frame_x: float, from_side: Vector2i) -> void:
	var outer: Vector2i = -from_side - direction
	var entering: Vector2i = -from_side
	var turns_right: bool = entering.x * direction.y - entering.y * direction.x > 0
	var quarter: Vector2 = Vector2(8 + outer.x * 8, 8 + outer.y * 8)
	var square: Vector2 = Vector2(frame_x + (0.0 if turns_right else 32.0), 0)
	draw_texture_rect_region(SHEET, Rect2(-8, -8, 16, 16), Rect2(square + quarter, Vector2(16, 16)))

static func _get_strip_origin(forward: Vector2i) -> Vector2:
	match forward:
		Vector2i.LEFT:
			return Vector2(0, 32)
		Vector2i.UP:
			return Vector2(64, 0)
		Vector2i.DOWN:
			return Vector2(80, 0)
	return Vector2(0, 48)

# Призрак при стройке: одиночная лента в этом направлении — половинки обоих торцов
static func get_ghost_texture(forward: Vector2i) -> Texture2D:
	if not ghost_textures.has(forward):
		var sheet: Image = SHEET.get_image()
		sheet.convert(Image.FORMAT_RGBA8)
		var origin: Vector2i = Vector2i(_get_strip_origin(forward))
		var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		if forward.y == 0:
			image.blit_rect(sheet, Rect2i(origin, Vector2i(8, 16)), Vector2i.ZERO)
			image.blit_rect(sheet, Rect2i(origin + Vector2i(40, 0), Vector2i(8, 16)), Vector2i(8, 0))
		else:
			image.blit_rect(sheet, Rect2i(origin, Vector2i(16, 8)), Vector2i.ZERO)
			image.blit_rect(sheet, Rect2i(origin + Vector2i(0, 40), Vector2i(16, 8)), Vector2i(0, 8))
		ghost_textures[forward] = ImageTexture.create_from_image(image)
	return ghost_textures[forward]

func _find_edges() -> int:
	var result: int = 0
	var target: Building = GameManager.buildings.get_building(cell + direction)
	if target and not target is Conveyor and target.accepts_items_from(-direction) and target.takes_from_belts():
		result |= EDGE_INPUT
	if _is_fed_from(cell - direction, true) and not GameManager.buildings.get_building(cell - direction) is Conveyor:
		result |= EDGE_OUTPUT
	return result

# Предмет уходит в постройку и выходит из машины на краю клетки: поверх постройки его не видно
func _draw_items() -> void:
	var clip: Rect2 = _get_item_clip()
	var phase: float = get_step_phase()
	for entry in items:
		var center: Vector2 = (entry["From"] * (1.0 - phase)).round()
		var rect: Rect2 = Rect2(center - Vector2.ONE * ITEM_SIZE / 2.0, Vector2.ONE * ITEM_SIZE)
		var visible_rect: Rect2 = rect.intersection(clip)
		if not visible_rect.has_area():
			continue
		var icon: Texture2D = Database.get_item_icon(entry["Item"])
		var ratio: Vector2 = icon.get_size() / rect.size
		items_layer.draw_texture_rect_region(icon, visible_rect, Rect2((visible_rect.position - rect.position) * ratio, visible_rect.size * ratio))

func _get_item_clip() -> Rect2:
	var from: float = -TILE / 2.0 if edges & EDGE_OUTPUT != 0 else -64.0
	var to: float = TILE / 2.0 if edges & EDGE_INPUT != 0 else 64.0
	var perp: Vector2 = Vector2(-direction.y, direction.x)
	return Rect2(Vector2(direction) * from + perp * 64.0, Vector2.ZERO).expand(Vector2(direction) * to - perp * 64.0)

# ---------- инфо и сохранение ----------

# При разборке предмет с ленты возвращается игроку
func get_contents() -> Dictionary:
	var contents: Dictionary = {}
	for entry in items:
		contents[entry["Item"]] = contents.get(entry["Item"], 0) + 1
	for item in _legacy_items:
		contents[item] = contents.get(item, 0) + 1
	return contents

func get_info() -> String:
	if items.is_empty():
		return item_name + "\nEmpty"
	return item_name + "\nCarrying: " + items[0]["Item"]

func get_save_data() -> Dictionary:
	var cargo: Array = items.map(func(entry: Dictionary) -> String: return entry["Item"])
	cargo.append_array(_legacy_items)
	return {Direction = direction, Items = cargo,
		FromDrill = not items.is_empty() and items[0].get("FromDrill", false), Bend = bend}

func load_save_data(data: Dictionary) -> void:
	direction = data.get("Direction", Vector2i.RIGHT)
	if data.has("Bend"):
		bend = data["Bend"]
		shape_direction = direction
	items.clear()
	_legacy_items.clear()
	for item in data.get("Items", []):
		if not Database.items.has(item):
			continue
		if items.is_empty():
			items.append(_new_item(item, Vector2.ZERO))
			if data.get("FromDrill", false):
				items[0]["FromDrill"] = true
		else:
			_legacy_items.append(item)
