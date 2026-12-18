extends Node2D

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const GHOST_OK: Color = Color(0.6, 1.0, 0.6, 0.75)
const GHOST_BLOCKED: Color = Color(1.0, 0.35, 0.35, 0.6)
const REACH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)
# Метки руки: синий — импорт (откуда берёт), оранжевый — экспорт (куда кладёт)
const TAKE_COLOR: Color = Color("4aa8ff")
const PUT_COLOR: Color = Color("ff9a3c")
const MARK_OUTLINE: Color = Color("2a1f3d")
# Уголки отмечают занятые клетки. Верх спрайта может выступать за их границу.
const BASE_COLOR: Color = Color.WHITE
const BASE_CORNER: float = 7.0

@onready var terrain: TileMapLayer = get_node("../Terrain")
@onready var gather_layer: TileMapLayer = get_node("../GatherableLayer")
# Пустой слой из World/world.tscn (раньше там лежали провода): между ним и соседями встают трубы и ленты
@onready var layers_anchor: Node2D = get_node("../Cables")
@onready var ghost: Sprite2D = get_node("Ghost")

var buildings: Dictionary[Vector2i, Building] = {}
# Трубы — отдельный слой: лежат и под машиной
var pipes: Dictionary[Vector2i, Pipe] = {}
var pipes_layer: Node2D = null
var conveyors_layer: Node2D = null
var networks: Array[PowerNetwork] = []
var history := preload("res://Core/Managers/factory_history.gd").new()
# Сеть данных одна на весь мир, как энергия: в ней все устройства сети (Building.is_data_endpoint)
var data_network: DataNetwork = DataNetwork.new()
var fluid_networks: Array[FluidNetwork] = []
# Что сейчас ставим ("" — режим строительства выключен)
var demolition := preload("res://World/demolition.gd").new()
var demolishing := false:
	set(value):
		demolishing = value
		demolition.set_active(value)
		queue_redraw()
var build_item: String = ""
var is_dragging: bool = false
var last_placed_cell: Vector2i = Vector2i.MAX
# Куда смотрит новый конвейер (R)
var build_direction: Vector2i = Vector2i.RIGHT
var tunnel_start: Vector2i = Vector2i.MAX
# Отражена ли новая несимметричная машина (R)
var build_mirrored: bool = false
# Метки руки, жёлоба и основания рисуются отдельным слоем поверх построек: у призрака и у постройки
# под курсором
var marks_layer: Node2D = null
var hovered: Building = null
var hovered_object: Vector2i = Vector2i(-1, -1)
# Как выглядит призрак постройки: [картинка, смещение] — по предмету
var ghost_looks: Dictionary = {}

func _exit_tree() -> void:
	EventBus.factory_flow.disconnect(history.record)

func _ready() -> void:
	GameManager.buildings = self
	EventBus.factory_flow.connect(history.record)
	EventBus.build_mode_requested.connect(set_build_item)
	ghost.visible = false
	marks_layer = Node2D.new()
	marks_layer.name = "Marks"
	marks_layer.z_index = 10
	marks_layer.use_parent_material = true
	add_child(marks_layer)
	marks_layer.draw.connect(_draw_marks)
	add_child(demolition)
	# Трубы лежат ниже всего, конвейеры — над ними, но под машинами
	pipes_layer = Node2D.new()
	pipes_layer.name = "Pipes"
	pipes_layer.use_parent_material = true
	conveyors_layer = Node2D.new()
	conveyors_layer.name = "Conveyors"
	conveyors_layer.use_parent_material = true
	_add_layers.call_deferred()

func _add_layers() -> void:
	get_parent().add_child(pipes_layer)
	get_parent().move_child(pipes_layer, layers_anchor.get_index())
	get_parent().add_child(conveyors_layer)
	get_parent().move_child(conveyors_layer, layers_anchor.get_index() + 1)

func _process(_delta: float) -> void:
	hovered = null
	hovered_object = Vector2i(-1, -1)
	if build_item == "" and not demolishing and GameManager.is_mouse_over_world():
		var mouse_cell: Vector2i = get_mouse_cell()
		if GameManager.is_in_reach(terrain.map_to_local(mouse_cell)):
			hovered = buildings.get(mouse_cell)
		if hovered == null:
			var object_cell: Vector2i = get_parent().get_object_cell_at_mouse(get_global_mouse_position())
			if object_cell != Vector2i(-1, -1) and GameManager.is_in_reach(terrain.map_to_local(object_cell)):
				hovered_object = object_cell
	get_parent().set_hovered_object(hovered_object, hovered)
	marks_layer.queue_redraw()
	if demolishing:
		queue_redraw()
	if build_item == "":
		return
	queue_redraw()
	ghost.visible = GameManager.is_mouse_over_world()
	var cell: Vector2i = get_build_cell()
	var can_build: bool = can_place(build_item, cell)
	ghost.position = get_center(cell, Database.get_building_size(build_item))
	ghost.modulate = GHOST_OK if can_build else GHOST_BLOCKED
	_update_ghost_look()

	# Зажатая ЛКМ тянет постройку за курсором — удобно для лент и труб
	if is_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		is_dragging = false
	if is_dragging and ghost.visible and cell != last_placed_cell and can_place(build_item, cell):
		place(build_item, cell)

# В режиме стройки виден квадрат дотягивания
func _draw() -> void:
	if build_item == "" and not demolishing:
		return
	var tile_size: Vector2 = Vector2(terrain.tile_set.tile_size)
	var player_cell: Vector2i = terrain.local_to_map(GameManager.player.global_position)
	var reach_start: Vector2 = Vector2(player_cell - Vector2i.ONE * GameManager.REACH) * tile_size
	_draw_dotted_rect(Rect2(reach_start, tile_size * (GameManager.REACH * 2 + 1)))

func _draw_marks() -> void:
	if build_item != "":
		if ghost.visible and build_item == UndergroundBelt.ITEM:
			_draw_tunnel_preview(get_build_cell())
		elif ghost.visible and is_arm_item(build_item):
			_draw_arm_marks(get_mouse_cell(), build_direction)
		elif ghost.visible:
			var size: Vector2i = Database.get_building_size(build_item)
			var cell := get_build_cell()
			if size != Vector2i.ONE:
				_draw_corners(cell, BASE_COLOR, size, BASE_CORNER)
			elif is_conveyor_item(build_item):
				var obstacle: Building = buildings.get(cell)
				if obstacle and obstacle.size != Vector2i.ONE:
					_draw_corners(obstacle.cell, BASE_COLOR, obstacle.size, BASE_CORNER)
			if Database.items[build_item].get("Chute", false):
				_draw_chute_mark(cell + Vector2i(0 if build_mirrored else size.x - 1, size.y))
	elif is_instance_valid(hovered):
		if hovered is UndergroundBelt:
			_draw_tunnel_link(hovered.cell, hovered.outlet, hovered.direction)
		if hovered is RobotArm:
			_draw_arm_marks(hovered.cell, hovered.direction)
		if hovered.size != Vector2i.ONE:
			_draw_corners(hovered.cell, BASE_COLOR, hovered.size, BASE_CORNER)
		if hovered is Drill:
			_draw_chute_mark(hovered.get_chute_cell())
		if hovered is Warehouse:
			_draw_warehouse_marks(hovered)

func _draw_tunnel_preview(cursor: Vector2i) -> void:
	if tunnel_start == Vector2i.MAX:
		_draw_corners(cursor, TAKE_COLOR)
		_draw_arrow(terrain.map_to_local(cursor) - Vector2(build_direction) * 8, build_direction, TAKE_COLOR)
		return
	var frame := UndergroundBelt.texture(build_direction, false)
	marks_layer.draw_texture(frame, terrain.map_to_local(tunnel_start) + _tunnel_offset(frame) - frame.get_size() * 0.5)
	for distance in range(2, UndergroundBelt.MAX_DISTANCE + 1):
		var candidate := tunnel_start + build_direction * distance
		if candidate != cursor and can_place(build_item, candidate):
			_draw_corners(candidate, PUT_COLOR, Vector2i.ONE, 2.0)
	var valid := can_place(build_item, cursor)
	var end := cursor if valid else tunnel_start + build_direction * UndergroundBelt.MAX_DISTANCE
	_draw_tunnel_link(tunnel_start, end, build_direction, valid)

func _draw_tunnel_link(start: Vector2i, end: Vector2i, forward: Vector2i, valid: bool = true) -> void:
	_draw_corners(start, TAKE_COLOR)
	_draw_arrow(terrain.map_to_local(start) - Vector2(forward) * 8, forward, TAKE_COLOR)
	for distance in range(1, roundi((end - start).length()) + 1):
		var center := terrain.map_to_local(start + forward * distance)
		_draw_arrow(center - Vector2(forward) * 8, forward, BASE_COLOR)
	if valid:
		_draw_corners(end, PUT_COLOR)
		_draw_arrow(terrain.map_to_local(end) + Vector2(forward) * 8, forward, PUT_COLOR)

func _draw_warehouse_marks(warehouse: Warehouse) -> void:
	for port in Warehouse.PORTS:
		var flow: int = warehouse.connection(port)
		if flow == 0:
			continue
		var side: Vector2i = Warehouse.outward(port)
		var center: Vector2 = terrain.map_to_local(warehouse.cell + port)
		_draw_arrow(center - Vector2(side) * 8.0, side * flow, PUT_COLOR if flow > 0 else TAKE_COLOR)
		if flow > 0 and warehouse.filters.has(port):
			_draw_corners(warehouse.cell + port, PUT_COLOR)
			marks_layer.draw_texture_rect(Database.get_item_icon(warehouse.filters[port]), Rect2(center - Vector2(6, 6), Vector2(12, 12)), false)

# Клетка под жёлобом бура: туда падает руда, ленту ставить сюда
func _draw_chute_mark(cell: Vector2i) -> void:
	_draw_corners(cell, PUT_COLOR)
	_draw_arrow(terrain.map_to_local(cell), Vector2i.DOWN, PUT_COLOR)

# Уголки на клетках источника и цели и стрелки на стыках: откуда рука берёт и куда кладёт
func _draw_arm_marks(cell: Vector2i, direction: Vector2i) -> void:
	_draw_corners(cell - direction, TAKE_COLOR)
	_draw_corners(cell + direction, PUT_COLOR)
	var center: Vector2 = terrain.map_to_local(cell)
	_draw_arrow(center - Vector2(direction) * 8.0, direction, TAKE_COLOR)
	_draw_arrow(center + Vector2(direction) * 8.0, direction, PUT_COLOR)

# Уголки по краям клеток от cell размером size (по умолчанию одна клетка), arm — длина уголка
func _draw_corners(cell: Vector2i, color: Color, size: Vector2i = Vector2i.ONE, arm: float = 4.0) -> void:
	var half: Vector2 = Vector2(size * terrain.tile_set.tile_size) / 2.0
	var center: Vector2 = terrain.map_to_local(cell) - Vector2(terrain.tile_set.tile_size) / 2.0 + half
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for shade in [MARK_OUTLINE, color]:
		var grow: float = 1.0 if shade == MARK_OUTLINE else 0.0
		for corner in corners:
			var tip: Vector2 = center + corner * (half - Vector2.ONE)
			marks_layer.draw_rect(Rect2(tip, -corner * Vector2(arm, 1)).abs().grow(grow), shade)
			marks_layer.draw_rect(Rect2(tip, -corner * Vector2(1, arm)).abs().grow(grow), shade)

# Треугольная стрелка остриём по направлению, с обводкой. Середина клетки — между пикселями,
# поэтому высота стрелки чётная, а остриё в два пикселя: иначе она съезжает на полпикселя вбок
func _draw_arrow(at: Vector2, direction: Vector2i, color: Color) -> void:
	marks_layer.draw_set_transform(at, Vector2(direction).angle())
	for column in 4:
		marks_layer.draw_rect(Rect2(column - 3, column - 4, 1, 8 - column * 2), MARK_OUTLINE)
	for column in 2:
		marks_layer.draw_rect(Rect2(column - 2, column - 2, 1, 4 - column * 2), color)
	marks_layer.draw_set_transform(Vector2.ZERO)

func _draw_dotted_rect(rect: Rect2) -> void:
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for side in 4:
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		var dots: int = roundi(from.distance_to(to) / 6.0)
		for n in dots:
			draw_rect(Rect2(from.lerp(to, float(n) / dots).round() - Vector2(1, 1), Vector2(2, 2)), REACH_COLOR)

func _physics_process(delta: float) -> void:
	for network in networks:
		network.update(delta)
	history.advance(delta)
	data_network.update()
	for fluid_network in fluid_networks:
		fluid_network.update(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rotate"):
		_rotate()
		get_viewport().set_input_as_handled()
		return
	if build_item == "":
		return
	var is_click: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if is_click:
		if event.button_index == MOUSE_BUTTON_LEFT:
			is_dragging = build_item != UndergroundBelt.ITEM
			# Новая протяжка: прошлый конвейер не поворачивается к этому
			last_placed_cell = Vector2i.MAX
			var cell: Vector2i = get_build_cell()
			if can_place(build_item, cell):
				place(build_item, cell)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			set_build_item("")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		set_build_item("")
		get_viewport().set_input_as_handled()

# R: ленту и руку повернуть, несимметричную машину отразить — призрак в режиме стройки или
# постройку под курсором. Остальные постройки не поворачиваются
func _rotate() -> void:
	if build_item != "":
		if is_directional_item(build_item):
			build_direction = Vector2i(-build_direction.y, build_direction.x)
		elif is_mirror_item(build_item):
			build_mirrored = not build_mirrored
			_update_ghost_look()
		return
	var cell: Vector2i = get_mouse_cell()
	if not GameManager.is_mouse_over_world() or not GameManager.is_in_reach(terrain.map_to_local(cell)):
		return
	var building: Building = buildings.get(cell)
	if building and building.has_method("rotate_clockwise"):
		building.call("rotate_clockwise")
	elif building is Machine and is_mirror_item(building.item_name):
		(building as Machine).set_mirrored(not building.mirrored)

# Призрак — картинка самой постройки: у ленты и руки своя на каждое направление, у постройки
# с одной картинкой (спрайты пака) — её спрайт, стоящий на клетке, у остальных — иконка. Если иконка
# крупнее постройки (саженец на одной клетке), — первый кадр её листа, иначе призрак вышел бы вдвое больше
func _tunnel_offset(frame: Texture2D) -> Vector2:
	return Vector2(0, 8 - frame.get_height() * 0.5)

func _update_ghost_look() -> void:
	var look: Array = []
	if build_item == UndergroundBelt.ITEM:
		var frame := UndergroundBelt.texture(build_direction, tunnel_start != Vector2i.MAX)
		look = [frame, _tunnel_offset(frame)]
	elif is_conveyor_item(build_item):
		look = [Conveyor.get_ghost_texture(build_direction), Vector2.ZERO]
	elif is_arm_item(build_item):
		look = [RobotArm.get_ghost_texture(build_direction), Vector2.ZERO]
	else:
		look = _get_scene_look(build_item)
	ghost.texture = look[0]
	ghost.offset = look[1]
	ghost.flip_h = is_mirror_item(build_item) and build_mirrored
	if ghost.flip_h:
		ghost.offset.x = -ghost.offset.x

func _get_scene_look(item: String) -> Array:
	if not ghost_looks.has(item):
		var icon: Texture2D = Database.get_item_icon(item)
		ghost_looks[item] = [icon, Vector2.ZERO]
		var building: Node = load(Database.items[item]["Scene"]).instantiate()
		var sprite: Sprite2D = building.get_node_or_null("Sprite2D") as Sprite2D
		if sprite and sprite.texture and not sprite.region_enabled:
			var frames: Vector2i = Vector2i(sprite.hframes, sprite.vframes)
			var width: int = Database.get_building_size(item).x * terrain.tile_set.tile_size.x
			if frames == Vector2i.ONE:
				ghost_looks[item] = [sprite.texture, sprite.offset]
			elif icon.get_width() > width:
				var frame: AtlasTexture = AtlasTexture.new()
				frame.atlas = sprite.texture
				frame.region = Rect2(Vector2.ZERO, sprite.texture.get_size() / Vector2(frames))
				ghost_looks[item] = [frame, sprite.offset]
		building.free()
	return ghost_looks[item]

func set_build_item(item: String) -> void:
	build_item = item
	tunnel_start = Vector2i.MAX
	is_dragging = false
	last_placed_cell = Vector2i.MAX
	ghost.visible = item != ""
	if item != "":
		_update_ghost_look()
	_update_pipe_overlay()
	queue_redraw()
	EventBus.build_mode_changed.emit(item)

func get_mouse_cell() -> Vector2i:
	return terrain.local_to_map(terrain.get_local_mouse_position())

# Левая верхняя клетка новой постройки: курсор у её середины (у 2x2 — в углу между клетками)
func get_build_cell() -> Vector2i:
	var half: Vector2 = Vector2(Database.get_building_size(build_item) - Vector2i.ONE) * terrain.tile_set.tile_size.x / 2.0
	return terrain.local_to_map(terrain.get_local_mouse_position() - half)

func get_center(cell: Vector2i, size: Vector2i) -> Vector2:
	return terrain.map_to_local(cell) + Vector2(size - Vector2i.ONE) * terrain.tile_set.tile_size.x / 2.0

# Каждая постройка один раз (в buildings она записана во всех своих клетках)
func get_placed_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for cell in buildings:
		if buildings[cell].cell == cell:
			result.append(buildings[cell])
	return result

# Верхняя постройка клетки, а если её нет — труба
func get_building(cell: Vector2i) -> Building:
	if buildings.has(cell):
		return buildings[cell]
	return pipes.get(cell)

func get_pipe(cell: Vector2i) -> Pipe:
	return pipes.get(cell)

func is_conveyor_item(item: String) -> bool:
	return Database.items[item].get("Conveyor", false)

# Ставится в направлении build_direction и поворачивается на R: лента, рука
func is_directional_item(item: String) -> bool:
	return Database.items[item].get("Directional", false)

# Несимметричная машина: R отражает её по горизонтали (бур, котёл)
func is_mirror_item(item: String) -> bool:
	return Database.items[item].get("Mirror", false)

func is_arm_item(item: String) -> bool:
	return is_directional_item(item) and not is_conveyor_item(item)

func is_pipe_item(item: String) -> bool:
	return Database.items[item].get("Pipe", false)

func is_holding_pipe() -> bool:
	return build_item != "" and is_pipe_item(build_item)

func get_beacons() -> Array[Beacon]:
	var beacons: Array[Beacon] = []
	for building in get_placed_buildings():
		var beacon: Beacon = building as Beacon
		if beacon:
			beacons.append(beacon)
	return beacons

# Терминал, через который Network Link на игроке открывает склад сети (T) откуда угодно. null — нет Link,
# сеть офлайн или на базе нет терминала
func get_link_terminal() -> NetworkTerminal:
	if GameManager.player == null or not GameManager.player.equipment.is_equipped("Network Link"):
		return null
	for building in get_placed_buildings():
		var terminal: NetworkTerminal = building as NetworkTerminal
		if terminal and terminal.is_data_online():
			return terminal
	return null

func can_place(item: String, cell: Vector2i) -> bool:
	if item == UndergroundBelt.ITEM and tunnel_start != Vector2i.MAX:
		var offset := cell - tunnel_start
		var distance := absi(offset.x) + absi(offset.y)
		if distance < 2 or distance > UndergroundBelt.MAX_DISTANCE or offset != build_direction * distance:
			return false
		if not _can_place_surface(item, tunnel_start):
			return false
	return _can_place_surface(item, cell)

func _can_place_surface(item: String, cell: Vector2i) -> bool:
	var size: Vector2i = Database.get_building_size(item)
	if not GameManager.is_in_reach(get_center(cell, size)) or not can_pay(item):
		return false
	var area: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			area.append(cell + Vector2i(x, y))
	if is_pipe_item(item):
		if pipes.has(cell):
			return false
		# Под машину и конвейер трубу можно, под саженец — нет
		if buildings.has(cell):
			return not _is_sapling_like(buildings[cell].item_name)
	else:
		# Машина и конвейер на трубу — можно (дальше обычные проверки), саженец — нет
		for area_cell in area:
			if buildings.has(area_cell) or (pipes.has(area_cell) and _is_sapling_like(item)):
				return false
	# Деревья и отдельные камни мешают строительству.
	for area_cell in area:
		if not get_parent().is_land(area_cell) or get_parent().get_object_at(area_cell) != "":
			return false

	var item_data: Dictionary = Database.items[item]
	# Бур — на залежь: под ним хоть одна её клетка
	if item_data.get("Place_On", "") == "Deposit" and not _has_deposit(area):
		return false
	# Насос — только на берегу: рядом должна быть вода
	if item_data.get("Place_On", "") == "Shore" and not _is_shore(cell, size):
		return false
	return item_data.get("Walkable", false) or not _is_player_in_area(cell, size)

# По ней ходят, и труба с ней клетку не делит (саженец). Конвейер — не такой: под него кладут трубу
func _is_sapling_like(item: String) -> bool:
	return Database.items[item].get("Walkable", false) and not is_conveyor_item(item)

func _has_deposit(area: Array[Vector2i]) -> bool:
	var deposits: Deposits = get_parent().deposits
	if deposits == null:
		return false
	for area_cell in area:
		if deposits.get_deposit(area_cell) != "":
			return true
	return false

func _is_shore(cell: Vector2i, size: Vector2i = Vector2i.ONE) -> bool:
	for y in range(-1, size.y + 1):
		for x in range(-1, size.x + 1):
			if not get_parent().is_land(cell + Vector2i(x, y)):
				return true
	return false

func _is_player_in_area(cell: Vector2i, size: Vector2i) -> bool:
	var tile_size: Vector2 = Vector2(terrain.tile_set.tile_size)
	var cell_rect: Rect2 = Rect2(terrain.map_to_local(cell) - tile_size / 2.0, Vector2(size) * tile_size)
	# Ноги игрока — капсула коллизии из player.tscn
	var feet_rect: Rect2 = Rect2(GameManager.player.global_position - Vector2(4.0, 0.0), Vector2(8.0, 8.0))
	return cell_rect.intersects(feet_rect)

func create_building(item: String, cell: Vector2i) -> Building:
	var building: Building = load(Database.items[item]["Scene"]).instantiate()
	building.item_name = item
	building.cell = cell
	building.size = Database.get_building_size(item)
	building.position = get_center(cell, building.size)
	return building

func _add_building(building: Building) -> void:
	if building is Pipe:
		pipes[building.cell] = building
		pipes_layer.add_child(building)
	else:
		for cell in building.get_cells():
			buildings[cell] = building
		if building is Conveyor or building is UndergroundBelt:
			conveyors_layer.add_child(building)
		else:
			add_child(building)

func place(item: String, cell: Vector2i) -> void:
	if item == UndergroundBelt.ITEM:
		if not can_place(item, cell):
			return
		if tunnel_start == Vector2i.MAX:
			tunnel_start = cell
			return
	var building: Building = create_building(item, tunnel_start if item == UndergroundBelt.ITEM else cell)

	if building is UndergroundBelt:
		building.setup(build_direction, roundi((cell - tunnel_start).length()))
		tunnel_start = Vector2i.MAX
	elif building is Conveyor:
		# Протяжка: лента смотрит туда, куда тянут, а предыдущая поворачивается к новой
		if is_dragging and (cell - last_placed_cell).length_squared() == 1:
			build_direction = cell - last_placed_cell
			var previous: Conveyor = buildings.get(last_placed_cell) as Conveyor
			if previous:
				previous.direction = build_direction
		building.direction = build_direction
	elif building is RobotArm:
		building.direction = build_direction
	elif is_mirror_item(item):
		building.mirrored = build_mirrored

	_pay(item)
	_add_building(building)
	last_placed_cell = cell
	rebuild_networks()
	EventBus.building_placed.emit(building)

	if not can_pay(item):
		set_build_item("")

# Постройку оплачивают предметом-постройкой из кармана (так остались в старых сохранениях), иначе её
# ценой в материалах (Database.get_build_cost). Разборка возвращает цену, а без цены — саму постройку
func can_pay(item: String) -> bool:
	if GameManager.player == null or GameManager.player.inventory == null:
		return false
	var inventory: Node = GameManager.player.inventory
	if inventory.get_amount(item) > 0:
		return true
	if Database.items.get(item, {}).get("Legacy_Network", false):
		return false
	var cost: Dictionary = Database.get_build_cost(item)
	if cost.is_empty():
		return false
	for ingredient in cost:
		if inventory.get_amount(ingredient) < cost[ingredient]:
			return false
	return true

func _pay(item: String) -> void:
	if GameManager.player.inventory.get_amount(item) > 0:
		EventBus.remove_item_from_inventory.emit(item, 1)
		return
	var cost: Dictionary = Database.get_build_cost(item)
	for ingredient in cost:
		EventBus.remove_item_from_inventory.emit(ingredient, cost[ingredient])

func get_refund(item: String) -> Dictionary:
	var cost: Dictionary = Database.get_build_cost(item)
	return {item: 1} if cost.is_empty() else cost.duplicate()

# Вернуть предметы в инвентарь одной всплывающей строкой «+12 Stone, +2 Iron Gear»
func _give(items: Dictionary, at: Vector2) -> void:
	var parts: PackedStringArray = []
	for item in items:
		EventBus.add_item_to_inventory.emit(item, items[item])
		parts.append("+%d %s" % [items[item], item])
	GameManager.show_text(", ".join(parts), at)

func can_dismantle(building: Building) -> bool:
	return building != null and not Database.items[building.item_name].get("Fixed", false)

func dismantle_returns(building: Building) -> Dictionary:
	var returned := get_refund(building.item_name)
	var contents := building.get_contents()
	for item in contents:
		returned[item] = returned.get(item, 0) + contents[item]
	return returned

# С трубой в руке снимается только труба под машиной.
func dismantle(cell: Vector2i) -> void:
	var building: Building = get_building(cell)
	if is_holding_pipe():
		building = pipes.get(cell)
	if not can_dismantle(building):
		return
	if not GameManager.player.inventory.can_exchange({}, dismantle_returns(building)):
		GameManager.show_text("Inventory full", building.global_position, GameManager.TEXT_BAD)
		return

	var contents := building.get_contents()
	for item in contents:
		EventBus.add_item_to_inventory.emit(item, contents[item])
	_give(get_refund(building.item_name), building.global_position)

	if building is Pipe:
		pipes.erase(cell)
	else:
		for area_cell in building.get_cells():
			buildings.erase(area_cell)
	EventBus.building_removed.emit(building.item_name, building.global_position, building.size)
	building.queue_free()
	rebuild_networks()

# Саженец дорос: на его месте появляется дерево
func grow_tree(sapling: Sapling) -> void:
	if _is_player_in_area(sapling.cell, sapling.size):
		return
	buildings.erase(sapling.cell)
	sapling.queue_free()
	var tree_tiles: Array = Database.objects["Tree"]["Atlas_Coords"]
	gather_layer.set_cell(sapling.cell, 0, tree_tiles.pick_random())

func rebuild_networks() -> void:
	_rebuild_power_networks()
	_rebuild_data_network()
	_rebuild_fluid_networks()
	for pipe in pipes.values():
		pipe.queue_redraw()
	_update_pipe_overlay()
	EventBus.networks_rebuilt.emit()

# С трубой в руке трубы под машинами видны поверх них
func _update_pipe_overlay() -> void:
	var is_overlay: bool = is_holding_pipe()
	for cell in pipes:
		var is_covered: bool = is_overlay and buildings.has(cell)
		pipes[cell].z_index = 1 if is_covered else 0
		pipes[cell].modulate.a = 0.85 if is_covered else 1.0

# Энергия общая на весь мир, как в Captain of Industry: всё, что делает, тратит или хранит
# энергию, — в одной сети, провода не нужны
func _rebuild_power_networks() -> void:
	networks.clear()
	var network: PowerNetwork = PowerNetwork.new()
	network.meter = history
	for building in _get_all_buildings():
		building.network = null
		if building.is_power_node:
			_join_power_network(network, building)
	networks.append(network)

func _join_power_network(network: PowerNetwork, building: Building) -> void:
	building.network = network
	network.members.append(building)

# Сеть данных одна на весь мир, как энергия: все устройства сети в ней, провода не нужны.
# Объект сети тот же, меняется только список устройств — окна могут держать на него ссылку
func _rebuild_data_network() -> void:
	data_network.endpoints.clear()
	for building in _get_all_buildings():
		building.data_network = null
		if building.is_data_endpoint:
			building.data_network = data_network
			data_network.endpoints.append(building)

# Сеть жидкостей — трубы по соседним клеткам и постройки, под которыми лежит труба.
# Запас живёт в трубах: старые сети раздают его трубам, новые складывают обратно
func _rebuild_fluid_networks() -> void:
	_store_fluids_to_pipes()
	fluid_networks.clear()
	for building in _get_all_buildings():
		building.fluid_network = null

	var visited: Dictionary[Vector2i, bool] = {}
	for start in pipes:
		if visited.has(start):
			continue
		var fluid_network: FluidNetwork = FluidNetwork.new()
		var stack: Array[Vector2i] = [start]
		visited[start] = true
		while not stack.is_empty():
			var current: Vector2i = stack.pop_back()
			var pipe: Pipe = pipes[current]
			pipe.fluid_network = fluid_network
			fluid_network.pipes.append(pipe)
			for fluid in pipe.fluids:
				fluid_network.fluids[fluid] = fluid_network.get_amount(fluid) + pipe.fluids[fluid]
			if buildings.has(current) and buildings[current].is_fluid_node and not fluid_network.members.has(buildings[current]):
				buildings[current].fluid_network = fluid_network
				fluid_network.members.append(buildings[current])
			for direction in DIRECTIONS:
				var next: Vector2i = current + direction
				if not visited.has(next) and pipes.has(next):
					visited[next] = true
					stack.append(next)
		fluid_networks.append(fluid_network)

func _store_fluids_to_pipes() -> void:
	for fluid_network in fluid_networks:
		fluid_network.store_to_pipes()

func _get_all_buildings() -> Array[Building]:
	var result: Array[Building] = []
	result.assign(get_placed_buildings() + pipes.values())
	return result

func get_save_data() -> Array:
	_store_fluids_to_pipes()
	var data: Array = []
	for building in _get_all_buildings():
		var entry: Dictionary = {Item = building.item_name, Cell = building.cell, Data = building.get_save_data()}
		if building.mirrored:
			entry["Mirrored"] = true
		data.append(entry)
	return data

func load_save_data(data: Array) -> void:
	history.reset()
	for entry in data:
		# Постройку могли убрать из Database после сохранения (дата-кабель, точка доступа) или переименовать
		var item: String = Database.get_current_name(entry["Item"])
		if not Database.items.has(item):
			continue
		var building: Building = create_building(item, entry["Cell"])
		building.mirrored = entry.get("Mirrored", false)
		building.load_save_data(entry["Data"])
		_add_building(building)
	rebuild_networks()
