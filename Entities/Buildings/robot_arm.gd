class_name RobotArm
extends Building

# Рука: берёт предмет из клетки сзади и кладёт в клетку спереди. Направление своё, как у ленты
# (R поворачивает), поэтому у машины может стоять с любой стороны: смотрит в машину — подаёт,
# от машины — забирает готовое. Берёт только то, что цель примет: нужное рецепту машины и то, на
# что есть место в ящике, — когда место есть; для ленты — сразу, не дожидаясь пробела: ждёт
# с предметом над лентой и кладёт в первый же пробел. Keep amount — держать в цели не больше
# N штук этого предмета (0 — без ограничения). Двигается только при энергии

const POWER_USE: float = 5.0
# Полвзмаха: от источника к цели или обратно
const SWING_TIME: float = 0.5
const ITEM_SIZE: float = 12.0
const MAX_KEEP: int = 9999
# Рука из пака Tiny Factory: захват достаёт до середины соседней клетки. Кадры 48x48, позы: влево,
# вверх-влево, вверх, вверх-вправо, вправо, вниз-вправо, вниз. Взмах слева направо через верх
# и сверху вниз через правый бок; обратные направления — те же кадры задом наперёд.
# Основание рисует сама постройка, а руку — слой Arm поверх лент и предметов на них
const SHEET: Texture2D = preload("res://Entities/Buildings/RobotArm/Robot Arm.png")
const BASE: Texture2D = preload("res://Entities/Buildings/RobotArm/Robot Arm Base.png")
const FRAME_SIZE: float = 48.0
const SWING_LEFT_TO_RIGHT: Array[int] = [0, 1, 2, 3, 4]
const SWING_TOP_TO_BOTTOM: Array[int] = [2, 3, 4, 5, 6]
const SWING_STEPS: int = 4
# Где захват на каждой позе, от центра клетки: у источника и цели — над их серединой (вверх
# рука тянется чуть дальше, вниз — чуть ближе: вид сверху наискось)
const HAND_POINTS: Array[Vector2] = [Vector2(-16.5, -4.5), Vector2(-15, -17), Vector2(0, -22), Vector2(15, -17), Vector2(16.5, -4.5), Vector2(15, 12.5), Vector2(0, 20)]
const CELL: float = 16.0

static var ghost_textures: Dictionary = {}

@onready var arm_layer: Node2D = get_node("Arm")

var direction: Vector2i = Vector2i.RIGHT
# Предмет в руке ("" — пусто)
var held: String = ""
# 0 — рука у источника (сзади), 1 — у цели (спереди)
var swing: float = 0.0
var keep_amount: int = 0
var drawn_frame: int = 0
var drawn_held: String = ""
var drawn_direction: Vector2i = Vector2i.ZERO

func _ready() -> void:
	arm_layer.draw.connect(_draw_arm)

func _physics_process(delta: float) -> void:
	var step: float = delta * get_power_ratio() / SWING_TIME
	if held == "":
		if swing > 0.0:
			swing = maxf(swing - step, 0.0)
		elif step > 0.0:
			_pick()
	elif swing < 1.0:
		swing = minf(swing + step, 1.0)
	else:
		_drop()

func _process(_delta: float) -> void:
	var frame: int = roundi(swing * SWING_STEPS)
	if frame != drawn_frame or held != drawn_held or direction != drawn_direction:
		drawn_frame = frame
		drawn_held = held
		drawn_direction = direction
		arm_layer.queue_redraw()

# Провода и трубы под соседней клеткой руке не нужны — только постройки
func _get_source() -> Building:
	return GameManager.buildings.buildings.get(cell - direction)

func _get_front() -> Building:
	return GameManager.buildings.buildings.get(cell + direction)

func _get_target() -> Building:
	var target: Building = _get_front()
	return target if target and target.accepts_items_from(-direction) else null

func _pick() -> void:
	var source: Building = _get_source()
	var target: Building = _get_target()
	if source == null or target == null:
		return
	var filter: String = source.filters.get(cell - source.cell, "") if source is Warehouse else ""
	for item in source.get_takeable_items():
		if filter != "" and item != filter:
			continue
		if _wants(target, item) and source.extract_item(item, 1) == 1:
			held = item
			return

# В момент прихода груза на склад рука может получить его в общей очереди
# с лентами. В остальное время она забирает из запаса обычным способом.
func take_from_warehouse(item: String) -> bool:
	if held != "" or swing > 0.0 or get_power_ratio() <= 0.0:
		return false
	var target: Building = _get_target()
	if target == null or not _wants(target, item):
		return false
	held = item
	return true

func _wants(target: Building, item: String) -> bool:
	return not _is_kept(target, item) and target.can_accept_item(item)

func _is_kept(target: Building, item: String) -> bool:
	return keep_amount > 0 and target.get_stock(item) >= keep_amount

# Цель не берёт (её убрали, она полна или в ней уже Keep amount) — рука ждёт с предметом.
# На ленту рука кладёт в середину, под захват
func _drop() -> void:
	var target: Building = _get_target()
	if target == null or _is_kept(target, held):
		return
	var belt: Conveyor = target as Conveyor
	var hand: Vector2 = HAND_POINTS[get_swing_frames(direction)[SWING_STEPS]] - Vector2(direction) * CELL
	if (belt and belt.receive_from(held, -direction, hand)) or (not belt and target.insert_item(held, 1) == 1):
		EventBus.arm_delivered.emit(target.item_name, held)
		held = ""

func rotate_clockwise() -> void:
	direction = Vector2i(-direction.y, direction.x)

func set_keep_amount(amount: int) -> void:
	keep_amount = clampi(amount, 0, MAX_KEEP)

func is_moving() -> bool:
	return (held != "" and swing < 1.0) or (held == "" and swing > 0.0)

func get_power_demand() -> float:
	return POWER_USE if is_moving() else 0.0

func get_power_ratio() -> float:
	return network.satisfaction if network else 0.0

func shows_energy() -> bool:
	return false

func interact() -> void:
	EventBus.robot_arm_opened.emit(self)

func can_interact() -> bool:
	return true

# ---------- вид ----------

func _draw() -> void:
	draw_texture(BASE, -BASE.get_size() / 2.0)

# Предмет — под захватом, размером как на ленте: на ленту он ложится там же, где был в захвате
func _draw_arm() -> void:
	var frame: int = get_swing_frames(direction)[drawn_frame]
	if held != "":
		var hand: Vector2 = HAND_POINTS[frame].round()
		arm_layer.draw_texture_rect(Database.get_item_icon(held), Rect2(hand - Vector2.ONE * ITEM_SIZE / 2.0, Vector2.ONE * ITEM_SIZE), false)
	arm_layer.draw_texture_rect_region(SHEET, Rect2(-FRAME_SIZE / 2.0, -FRAME_SIZE / 2.0, FRAME_SIZE, FRAME_SIZE), Rect2(frame * FRAME_SIZE, 0, FRAME_SIZE, FRAME_SIZE))

# Кадры взмаха от источника к цели
static func get_swing_frames(forward: Vector2i) -> Array[int]:
	var frames: Array[int] = SWING_LEFT_TO_RIGHT.duplicate() if forward.y == 0 else SWING_TOP_TO_BOTTOM.duplicate()
	if forward == Vector2i.LEFT or forward == Vector2i.UP:
		frames.reverse()
	return frames

# Призрак при стройке: основание и рука в покое, захват над источником
static func get_ghost_texture(forward: Vector2i) -> Texture2D:
	if not ghost_textures.has(forward):
		var frame_size: int = int(FRAME_SIZE)
		var image: Image = Image.create(frame_size, frame_size, false, Image.FORMAT_RGBA8)
		var base: Image = BASE.get_image()
		base.convert(Image.FORMAT_RGBA8)
		image.blend_rect(base, Rect2i(Vector2i.ZERO, base.get_size()), Vector2i(Vector2(Vector2i.ONE * frame_size - base.get_size()) / 2.0))
		var sheet: Image = SHEET.get_image()
		sheet.convert(Image.FORMAT_RGBA8)
		image.blend_rect(sheet, Rect2i(get_swing_frames(forward)[0] * frame_size, 0, frame_size, frame_size), Vector2i.ZERO)
		ghost_textures[forward] = ImageTexture.create_from_image(image)
	return ghost_textures[forward]

# ---------- инфо и сохранение ----------

func get_contents() -> Dictionary:
	return {held: 1} if held != "" else {}

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if get_power_ratio() <= 0.0:
		lines.append("No power")
	if held != "":
		lines.append("Holding: %s" % held)
	var source: Building = _get_source()
	var front: Building = _get_front()
	lines.append("From: %s" % (source.item_name if source else "nothing"))
	if front and _get_target() == null:
		lines.append("To: %s  (takes no items)" % front.item_name)
	else:
		lines.append("To: %s" % (front.item_name if front else "nothing"))
	lines.append("Keep amount: %s" % (str(keep_amount) if keep_amount > 0 else "no limit"))
	return "\n".join(lines)

func get_info() -> String:
	return item_name + "\n" + get_status_text()

func get_save_data() -> Dictionary:
	return {Direction = direction, Held = held, Swing = swing, Keep = keep_amount}

func load_save_data(data: Dictionary) -> void:
	direction = data.get("Direction", Vector2i.RIGHT)
	held = data.get("Held", "")
	if held != "" and not Database.items.has(held):
		held = ""
	swing = data.get("Swing", 0.0)
	keep_amount = data.get("Keep", 0)
