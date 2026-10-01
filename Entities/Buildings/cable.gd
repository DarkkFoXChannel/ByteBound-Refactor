class_name Cable
extends Building

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const OUTLINE: Color = Color("131327")

@export var color_main: Color = Color("b35b09")
@export var color_light: Color = Color("d9822b")
@export var color_spark: Color = Color("f2e27a")

func _process(_delta: float) -> void:
	if is_active():
		queue_redraw()

# По проводу идёт ток (генераторы и работающие машины) или данные (сеть онлайн)
func is_active() -> bool:
	if is_data_node:
		return is_data_online()
	return network != null and network.supply > 0.0 and network.demand > 0.0

func _draw() -> void:
	# Провод тянется только к соседним проводам. Под машиной его закрывает её спрайт
	var arms: Array[Vector2i] = []
	for direction in DIRECTIONS:
		var neighbour: Cable = GameManager.buildings.get_cable(cell + direction)
		if neighbour and (connects_power(neighbour) or connects_data(neighbour)):
			arms.append(direction)

	# Сначала контур, потом жила поверх
	draw_rect(Rect2(-3, -3, 6, 6), OUTLINE)
	for arm in arms:
		draw_rect(_get_arm_rect(arm, 16.0, 2.0), OUTLINE)
	draw_rect(Rect2(-2, -2, 4, 4), color_main)
	for arm in arms:
		draw_rect(_get_arm_rect(arm, 16.0, 1.0), color_main)
	draw_rect(Rect2(-2, -2, 2, 2), color_light)

	# Искры (или пакеты данных) бегут от узла к краям клетки
	if is_active():
		var phase: float = fposmod(Time.get_ticks_msec() / 600.0 + (cell.x + cell.y) * 0.5, 1.0)
		for arm in arms:
			var spark_pos: Vector2 = Vector2(arm) * round(phase * 15.0)
			draw_rect(Rect2(spark_pos - Vector2(1, 1), Vector2(2, 2)), color_spark)

func _get_arm_rect(direction: Vector2i, length: float, half_width: float) -> Rect2:
	match direction:
		Vector2i.UP:
			return Rect2(-half_width, -length, half_width * 2.0, length)
		Vector2i.DOWN:
			return Rect2(-half_width, 0.0, half_width * 2.0, length)
		Vector2i.LEFT:
			return Rect2(-length, -half_width, length, half_width * 2.0)
		_:
			return Rect2(0.0, -half_width, length, half_width * 2.0)

func get_info() -> String:
	var lines: PackedStringArray = [item_name]
	if network:
		lines.append(network.get_summary())
	if is_data_node:
		lines.append(data_network.get_summary() if data_network else "Data: not connected")
	return "\n".join(lines)
