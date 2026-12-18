extends Node2D

# Ключ — сама постройка, значение — занятая клетка, по которой можно дотянуться.
enum Gesture { NONE, STROKE, BOX }
const RED := Color("ff505d")
const FILL := Color("ff213c57")
const EDGE := Color("370e20cc")

@onready var terrain: TileMapLayer = get_parent().terrain
var targets: Dictionary[Building, Vector2i] = {}
var gesture := Gesture.NONE
var start: Vector2
var cursor: Vector2
var shift := false
var blocked := false
var visited := {}
var pending_mouse := false

func _ready() -> void:
	z_index = 11
	set_active(false)
	get_window().mouse_exited.connect(_reset)
	get_window().focus_exited.connect(_reset)

func set_active(active: bool) -> void:
	_reset()
	visible = active
	process_mode = PROCESS_MODE_INHERIT if active else PROCESS_MODE_DISABLED
	shift = active and Input.is_key_pressed(KEY_SHIFT)

func _reset() -> void:
	gesture = Gesture.NONE
	pending_mouse = false
	targets.clear()
	visited.clear()
	blocked = false
	queue_redraw()

func _over_world(pos: Vector2) -> bool:
	return get_viewport_rect().has_point(pos) and GameManager.is_mouse_over_world() \
		and not GameManager.is_modal_ui_open() and not GameManager.is_typing() \
		and not GameManager.camera.is_map_view and not GameManager.player_inventory_ui.visible

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SHIFT:
		shift = event.pressed
	if event is InputEventMouse:
		shift = event.shift_pressed
		# Если предыдущий ввод забрал интерфейс, нельзя соединять точки через него.
		if pending_mouse:
			_reset()
		pending_mouse = gesture != Gesture.NONE

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	pending_mouse = false
	if not _over_world(event.position):
		_reset()
		return
	var pos: Vector2 = terrain.get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventMouseMotion:
		if gesture != Gesture.NONE and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_reset()
		_move_to(pos)
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_reset()
		start = pos
		cursor = pos
		if event.ctrl_pressed:
			gesture = Gesture.BOX
			_preview()
		elif shift:
			_preview()
			_apply()
			_reset()
		else:
			gesture = Gesture.STROKE
			_move_to(pos)
	elif gesture != Gesture.NONE:
		if gesture == Gesture.BOX:
			# Не добавлять цели, которых ещё не было в показанной рамке.
			var shown := targets.duplicate()
			_move_to(pos)
			if shown == targets:
				_apply()
		else:
			_move_to(pos)
		_reset()
	get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if pending_mouse or not _over_world(get_viewport().get_mouse_position()):
		_reset()
		return
	_move_to(terrain.get_local_mouse_position())

func _move_to(pos: Vector2) -> void:
	var previous := cursor
	cursor = pos
	if gesture == Gesture.STROKE:
		_stroke(previous, pos)
	else:
		_preview()
	queue_redraw()

func _preview() -> void:
	targets.clear()
	blocked = false
	var cell := terrain.local_to_map(cursor)
	if gesture == Gesture.BOX:
		var first := terrain.local_to_map(start)
		var lower := first.min(cell)
		var upper := first.max(cell)
		for y in range(lower.y, upper.y + 1):
			for x in range(lower.x, upper.x + 1):
				_pick(Vector2i(x, y))
		return
	var building: Building = GameManager.buildings.get_building(cell)
	if shift and (building is Conveyor or building is UndergroundBelt):
		_chain(building)
	else:
		_pick(cell)

func _pick(cell: Vector2i) -> void:
	if visited.has(cell) or not GameManager.is_in_reach(terrain.map_to_local(cell)):
		return
	var building: Building = GameManager.buildings.get_building(cell)
	if GameManager.buildings.can_dismantle(building):
		targets[building] = cell

# Пересекаем границы клеток в порядке движения. При точном проходе через угол
# боковые клетки, которых отрезок касается лишь одной точкой, не затрагиваем.
func _stroke(from: Vector2, to: Vector2) -> void:
	targets.clear()
	var cell := terrain.local_to_map(from)
	var last := terrain.local_to_map(to)
	var step := (last - cell).sign()
	var tile := Vector2(terrain.tile_set.tile_size)
	var edge := terrain.map_to_local(cell) + Vector2(step) * tile * 0.5
	var delta := (to - from).abs()
	_pick(cell)
	while cell != last:
		var dx := absf(edge.x - from.x) * delta.y
		var dy := absf(edge.y - from.y) * delta.x
		var advance_x := cell.x != last.x and (cell.y == last.y or dx <= dy)
		var advance_y := cell.y != last.y and (cell.x == last.x or dy <= dx)
		if advance_x:
			cell.x += step.x
			edge.x += step.x * tile.x
		if advance_y:
			cell.y += step.y
			edge.y += step.y * tile.y
		_pick(cell)
	for building in targets:
		for occupied in building.get_cells():
			visited[occupied] = true
		EventBus.cell_dismantle.emit(terrain.map_to_local(targets[building]))
	targets.clear()

# Реальные выходы лент, включая боковую подачу. Тоннель — одна постройка,
# связанная с поверхностью только через первый и последний сегменты.
func _chain(first: Building) -> void:
	var stack: Array[Building] = [first]
	while not stack.is_empty():
		var belt: Building = stack.pop_back()
		if targets.has(belt):
			continue
		targets[belt] = belt.cell
		for cell in belt.get_cells():
			if not GameManager.is_in_reach(terrain.map_to_local(cell)):
				blocked = true
		var inlet := Conveyor._surface_belt(belt.cell)
		var outlet: Conveyor = belt.segments.back() if belt is UndergroundBelt else inlet
		var next := outlet._get_next_belt()
		if next:
			stack.append(GameManager.buildings.get_building(next.cell))
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor := belt.cell + direction
			var source := Conveyor._surface_belt(neighbor)
			if source and source._get_next_belt() == inlet:
				stack.append(GameManager.buildings.get_building(neighbor))

func _apply() -> void:
	if blocked:
		GameManager.show_text("Too far", cursor, GameManager.TEXT_BAD)
		return
	var total := {}
	for building in targets:
		if not GameManager.buildings.can_dismantle(building):
			return
		var returned: Dictionary = GameManager.buildings.dismantle_returns(building)
		for item in returned:
			total[item] = total.get(item, 0) + returned[item]
	if not GameManager.player.inventory.can_exchange({}, total):
		GameManager.show_text("Inventory full", cursor, GameManager.TEXT_BAD)
		return
	for cell in targets.values():
		EventBus.cell_dismantle.emit(terrain.map_to_local(cell))

func _draw() -> void:
	if gesture == Gesture.BOX:
		var box := Rect2(start, cursor - start).abs()
		draw_rect(box, Color("ff314627"))
		draw_rect(box, EDGE, false, 2.0)
		draw_rect(box, RED, false, 1.0)
	for building in targets:
		if not is_instance_valid(building):
			continue
		if building is UndergroundBelt:
			draw_dashed_line(terrain.map_to_local(building.cell), terrain.map_to_local(building.outlet), RED, 1.5, 3.0)
			_mark(building.outlet, Vector2i.ONE)
		_mark(building.cell, building.size)

func _mark(cell: Vector2i, size: Vector2i) -> void:
	var tile := Vector2(terrain.tile_set.tile_size)
	var rect := Rect2(terrain.map_to_local(cell) - tile * 0.5, tile * Vector2(size)).grow(-1)
	draw_rect(rect, FILL)
	draw_rect(rect, EDGE, false, 2.0)
	draw_rect(rect, RED, false, 1.0)
	if blocked:
		draw_line(rect.position, rect.end, RED, 1.5)
