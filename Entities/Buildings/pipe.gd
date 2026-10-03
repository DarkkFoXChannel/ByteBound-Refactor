class_name Pipe
extends Building

# Труба: соединяется с соседними трубами в сеть жидкостей. Может лежать под машиной
# и на одной клетке с проводом. Цвет середины — чего в ней больше: вода или пар

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const OUTLINE: Color = Color("131327")
const BODY: Color = Color("8a93a6")
const BODY_LIGHT: Color = Color("b6bdcc")
const EMPTY: Color = Color("4a5160")

# Доля общего запаса сети: нужна, чтобы сеть пересобиралась и сохранялась без потерь
var fluids: Dictionary[String, float] = {}
var drawn_color: Color = EMPTY
var drawn_steam: bool = false

# Перерисовка только когда сменилась жидкость; соседей пересчитывает пересборка сетей
func _process(_delta: float) -> void:
	if _get_fluid_color() != drawn_color or _has_steam() != drawn_steam:
		queue_redraw()

func _draw() -> void:
	var arms: Array[Vector2i] = []
	for direction in DIRECTIONS:
		if GameManager.buildings.get_pipe(cell + direction):
			arms.append(direction)
	draw_rect(Rect2(-5, -5, 10, 10), OUTLINE)
	for arm in arms:
		draw_rect(_get_arm_rect(arm, 4.0), OUTLINE)
	draw_rect(Rect2(-4, -4, 8, 8), BODY)
	for arm in arms:
		draw_rect(_get_arm_rect(arm, 3.0), BODY)
	draw_rect(Rect2(-4, -4, 8, 1), BODY_LIGHT)
	# Жидкость внутри: линия — вода (или пар, если воды нет), узел в центре — пар
	var color: Color = _get_fluid_color()
	drawn_color = color
	draw_rect(Rect2(-2, -2, 4, 4), color)
	for arm in arms:
		draw_rect(_get_arm_rect(arm, 1.0), color)
	drawn_steam = _has_steam()
	if drawn_steam:
		draw_rect(Rect2(-2, -2, 4, 4), FluidNetwork.FLUID_COLORS["Steam"])

func _get_arm_rect(direction: Vector2i, half_width: float) -> Rect2:
	match direction:
		Vector2i.UP:
			return Rect2(-half_width, -16.0, half_width * 2.0, 16.0)
		Vector2i.DOWN:
			return Rect2(-half_width, 0.0, half_width * 2.0, 16.0)
		Vector2i.LEFT:
			return Rect2(-16.0, -half_width, 16.0, half_width * 2.0)
		_:
			return Rect2(0.0, -half_width, 16.0, half_width * 2.0)

func _get_fluid_color() -> Color:
	if fluid_network == null:
		return EMPTY
	for fluid in FluidNetwork.FLUID_COLORS:
		if fluid_network.get_amount(fluid) > 0.5:
			return FluidNetwork.FLUID_COLORS[fluid]
	return EMPTY

func _has_steam() -> bool:
	return fluid_network != null and fluid_network.get_amount("Steam") > 0.5

func get_info() -> String:
	return item_name + ("\n" + fluid_network.get_summary() if fluid_network else "")

func get_save_data() -> Dictionary:
	return {Fluids = fluids}

func load_save_data(data: Dictionary) -> void:
	fluids.assign(data.get("Fluids", {}))
