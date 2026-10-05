extends Node2D

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const GHOST_OK: Color = Color(0.6, 1.0, 0.6, 0.75)
const GHOST_BLOCKED: Color = Color(1.0, 0.35, 0.35, 0.6)
const RANGE_COLOR: Color = Color(0.3, 0.9, 0.95, 0.85)
const REACH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)
# Метки руки: синий — импорт (откуда берёт), оранжевый — экспорт (куда кладёт)
const TAKE_COLOR: Color = Color("4aa8ff")
const PUT_COLOR: Color = Color("ff9a3c")
const MARK_OUTLINE: Color = Color("2a1f3d")
# Белые уголки — основание постройки на залежи (бура): клетки, которые она занимает и копает
const BASE_COLOR: Color = Color.WHITE
const BASE_CORNER: float = 7.0

@onready var terrain: TileMapLayer = get_node("../Terrain")
@onready var gather_layer: TileMapLayer = get_node("../GatherableLayer")
@onready var cables_layer: Node2D = get_node("../Cables")
@onready var ghost: Sprite2D = get_node("Ghost")

var buildings: Dictionary[Vector2i, Building] = {}
# Провода и трубы — отдельные слои: лежат и под машиной, и на одной клетке друг с другом
var cables: Dictionary[Vector2i, Cable] = {}
var pipes: Dictionary[Vector2i, Pipe] = {}
var pipes_layer: Node2D = null
var conveyors_layer: Node2D = null
var networks: Array[PowerNetwork] = []
var data_networks: Array[DataNetwork] = []
var fluid_networks: Array[FluidNetwork] = []
# Что сейчас ставим ("" — режим строительства выключен)
var build_item: String = ""
var is_dragging: bool = false
var last_placed_cell: Vector2i = Vector2i.MAX
# Куда смотрит новый конвейер (R)
var build_direction: Vector2i = Vector2i.RIGHT
# Отражена ли новая несимметричная машина (R)
var build_mirrored: bool = false
# Метки руки, жёлоба и основания бура рисуются отдельным слоем поверх построек: у призрака и у постройки
# под курсором
var marks_layer: Node2D = null
var hovered: Building = null
# Как выглядит призрак постройки: [картинка, смещение] — по предмету
var ghost_looks: Dictionary = {}

func _ready() -> void:
	GameManager.buildings = self
	EventBus.build_mode_requested.connect(set_build_item)
	ghost.visible = false
	marks_layer = Node2D.new()
	marks_layer.name = "Marks"
	marks_layer.z_index = 10
	marks_layer.use_parent_material = true
	add_child(marks_layer)
	marks_layer.draw.connect(_draw_marks)
	# Трубы лежат под проводами, конвейеры — над ними, но под машинами
	pipes_layer = Node2D.new()
	pipes_layer.name = "Pipes"
	pipes_layer.use_parent_material = true
	conveyors_layer = Node2D.new()
	conveyors_layer.name = "Conveyors"
	conveyors_layer.use_parent_material = true
	_add_layers.call_deferred()

func _add_layers() -> void:
	get_parent().add_child(pipes_layer)
	get_parent().move_child(pipes_layer, cables_layer.get_index())
	get_parent().add_child(conveyors_layer)
	get_parent().move_child(conveyors_layer, cables_layer.get_index() + 1)

func _process(_delta: float) -> void:
	hovered = null
	if build_item == "" and GameManager.is_mouse_over_world():
		hovered = buildings.get(get_mouse_cell())
	marks_layer.queue_redraw()
	if build_item == "":
		return
	queue_redraw()
	ghost.visible = GameManager.is_mouse_over_world()
	var cell: Vector2i = get_build_cell()
	var can_build: bool = can_place(build_item, cell)
	ghost.position = get_center(cell, Database.get_building_size(build_item))
	ghost.modulate = GHOST_OK if can_build else GHOST_BLOCKED
	_update_ghost_look()

	# Зажатая ЛКМ тянет постройку за курсором — удобно для проводов
	if is_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		is_dragging = false
	if is_dragging and ghost.visible and cell != last_placed_cell and can_place(build_item, cell, true):
		place(build_item, cell)

# В режиме стройки виден квадрат дотягивания, а для антенны — ещё и радиусы
func _draw() -> void:
	if build_item == "":
		return
	var tile_size: Vector2 = Vector2(terrain.tile_set.tile_size)
	var player_cell: Vector2i = terrain.local_to_map(GameManager.player.global_position)
	var reach_start: Vector2 = Vector2(player_cell - Vector2i.ONE * GameManager.REACH) * tile_size
	_draw_dotted_rect(Rect2(reach_start, tile_size * (GameManager.REACH * 2 + 1)))
	if not Database.items[build_item].has("Range"):
		return
	var radius: float = Database.items[build_item]["Range"] * float(terrain.tile_set.tile_size.x)
	_draw_dotted_circle(ghost.position, radius)
	for building in get_placed_buildings():
		if building.item_name == build_item:
			_draw_dotted_circle(building.position, radius)

func _draw_marks() -> void:
	if build_item != "":
		if ghost.visible and is_arm_item(build_item):
			_draw_arm_marks(get_mouse_cell(), build_direction)
		elif ghost.visible:
			var size: Vector2i = Database.get_building_size(build_item)
			if Database.items[build_item].get("Place_On", "") == "Deposit":
				_draw_corners(get_build_cell(), BASE_COLOR, size, BASE_CORNER)
			if Database.items[build_item].get("Chute", false):
				_draw_chute_mark(get_build_cell() + Vector2i(0 if build_mirrored else size.x - 1, size.y))
	elif is_instance_valid(hovered):
		if hovered is RobotArm:
			_draw_arm_marks(hovered.cell, hovered.direction)
		if Database.items[hovered.item_name].get("Place_On", "") == "Deposit":
			_draw_corners(hovered.cell, BASE_COLOR, hovered.size, BASE_CORNER)
		if hovered is Drill:
			_draw_chute_mark(hovered.get_chute_cell())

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

# Пунктир из квадратиков: линии draw_arc пиксельный шейдер мира не рисует
func _draw_dotted_circle(center: Vector2, radius: float) -> void:
	var dots: int = roundi(TAU * radius / 6.0)
	for n in dots:
		var point: Vector2 = center + Vector2.from_angle(TAU * n / dots) * radius
		draw_rect(Rect2(point.round() - Vector2(1, 1), Vector2(2, 2)), RANGE_COLOR)

func _physics_process(delta: float) -> void:
	for network in networks:
		network.update(delta)
	for data_network in data_networks:
		data_network.update()
	for fluid_network in fluid_networks:
		fluid_network.update(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_rotate()
		get_viewport().set_input_as_handled()
		return
	if build_item == "":
		return
	var is_click: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if is_click:
		if event.button_index == MOUSE_BUTTON_LEFT:
			is_dragging = true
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
func _update_ghost_look() -> void:
	var look: Array = []
	if is_conveyor_item(build_item):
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
	is_dragging = false
	last_placed_cell = Vector2i.MAX
	ghost.visible = item != ""
	if item != "":
		_update_ghost_look()
	_update_cable_overlay()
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

# Верхняя постройка клетки, а если её нет — провод, потом труба
func get_building(cell: Vector2i) -> Building:
	if buildings.has(cell):
		return buildings[cell]
	if cables.has(cell):
		return cables[cell]
	return pipes.get(cell)

func get_cable(cell: Vector2i) -> Cable:
	return cables.get(cell)

func get_pipe(cell: Vector2i) -> Pipe:
	return pipes.get(cell)

func is_cable_item(item: String) -> bool:
	return Database.items[item].has("Cable")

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

func is_holding_cable() -> bool:
	return build_item != "" and is_cable_item(build_item)

func is_holding_pipe() -> bool:
	return build_item != "" and is_pipe_item(build_item)

func get_beacons() -> Array[Beacon]:
	var beacons: Array[Beacon] = []
	for building in get_placed_buildings():
		var beacon: Beacon = building as Beacon
		if beacon:
			beacons.append(beacon)
	return beacons

# Точка доступа, до которой дотягивается Network Link на игроке
func get_linked_access_point() -> WirelessAccessPoint:
	var player: CharacterBody2D = GameManager.player
	if not player.equipment.is_equipped("Network Link"):
		return null
	for building in get_placed_buildings():
		var access_point: WirelessAccessPoint = building as WirelessAccessPoint
		if access_point and access_point.is_data_online() and access_point.is_in_range(player.global_position):
			return access_point
	return null

# Сеть, из которой крафт берёт ингредиенты: по беспроводной связи или от терминала рядом
func get_crafting_network() -> DataNetwork:
	var access_point: WirelessAccessPoint = get_linked_access_point()
	if access_point:
		return access_point.data_network
	for building in get_placed_buildings():
		var terminal: NetworkTerminal = building as NetworkTerminal
		if terminal and terminal.is_data_online() and GameManager.is_in_reach(terminal.global_position):
			return terminal.data_network
	return null

# is_drag — протяжка: заменяет только провод уровнем ниже, чтобы не перерезать дата-линии медью
func can_place(item: String, cell: Vector2i, is_drag: bool = false) -> bool:
	var size: Vector2i = Database.get_building_size(item)
	if not GameManager.is_in_reach(get_center(cell, size)):
		return false
	var area: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			area.append(cell + Vector2i(x, y))
	if is_cable_item(item):
		var old_cable: Cable = cables.get(cell)
		if old_cable:
			var old_level: int = Database.items[old_cable.item_name]["Cable"]
			var new_level: int = Database.items[item]["Cable"]
			if old_level == new_level or (is_drag and new_level < old_level):
				return false
			return GameManager.player.inventory.can_exchange({item: 1}, {old_cable.item_name: 1})
		# Под машину и конвейер провод можно, под саженец — нет
		if buildings.has(cell):
			return not _is_sapling_like(buildings[cell].item_name)
	elif is_pipe_item(item):
		if pipes.has(cell):
			return false
		if buildings.has(cell):
			return not _is_sapling_like(buildings[cell].item_name)
	else:
		# Машина и конвейер на провод или трубу — можно (дальше обычные проверки), саженец — нет
		for area_cell in area:
			if buildings.has(area_cell) or ((cables.has(area_cell) or pipes.has(area_cell)) and _is_sapling_like(item)):
				return false
	# На деревья и глыбы не ставится ничего, бур тоже: глыбы на залежи сначала ломают руками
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

# По ней ходят, и провод с ней клетку не делит (саженец). Конвейер — не такой: под него кладут провод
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
	if building is Cable:
		cables[building.cell] = building
		cables_layer.add_child(building)
	elif building is Pipe:
		pipes[building.cell] = building
		pipes_layer.add_child(building)
	else:
		for cell in building.get_cells():
			buildings[cell] = building
		if building is Conveyor:
			conveyors_layer.add_child(building)
		else:
			add_child(building)

func place(item: String, cell: Vector2i) -> void:
	var building: Building = create_building(item, cell)

	if building is Conveyor:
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

	EventBus.remove_item_from_inventory.emit(item, 1)
	# Провод поверх другого провода заменяет его, старый возвращается в инвентарь
	var old_cable: Cable = cables.get(cell) if building is Cable else null
	if old_cable:
		cables.erase(cell)
		old_cable.queue_free()
		EventBus.add_item_to_inventory.emit(old_cable.item_name, 1)
		GameManager.show_text("+1 %s" % old_cable.item_name, building.position)
	_add_building(building)
	last_placed_cell = cell
	rebuild_networks()

	if GameManager.player.inventory.get_amount(item) <= 0:
		set_build_item("")

# С проводом (трубой) в руке X убирает только провод (трубу): машина над ним остаётся со всеми настройками
func dismantle(cell: Vector2i) -> void:
	var building: Building = get_building(cell)
	if is_holding_cable():
		building = cables.get(cell)
	elif is_holding_pipe():
		building = pipes.get(cell)
	if building == null:
		return
	var returned: Dictionary = building.get_contents()
	returned[building.item_name] = returned.get(building.item_name, 0) + 1
	if not GameManager.player.inventory.can_exchange({}, returned):
		GameManager.show_text("Inventory full", building.global_position, GameManager.TEXT_BAD)
		return

	for item in returned:
		EventBus.add_item_to_inventory.emit(item, returned[item])
	GameManager.show_text("+1 %s" % building.item_name, building.global_position)

	var machine: Machine = building as Machine
	if machine:
		machine.release_owned_jobs()
	if building is Cable:
		cables.erase(cell)
	elif building is Pipe:
		pipes.erase(cell)
	else:
		for area_cell in building.get_cells():
			buildings.erase(area_cell)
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
	_rebuild_data_networks()
	_rebuild_fluid_networks()
	for cable in cables.values():
		cable.queue_redraw()
	for pipe in pipes.values():
		pipe.queue_redraw()
	_update_cable_overlay()
	EventBus.networks_rebuilt.emit()

# С проводом (трубой) в руке провода (трубы) под машинами видны поверх них
func _update_cable_overlay() -> void:
	for layer in [cables, pipes]:
		var is_overlay: bool = is_holding_cable() if layer == cables else is_holding_pipe()
		for cell in layer:
			var is_covered: bool = is_overlay and buildings.has(cell)
			layer[cell].z_index = 1 if is_covered else 0
			layer[cell].modulate.a = 0.85 if is_covered else 1.0

# Энергия общая на весь мир, как в Captain of Industry: всё, что делает, тратит или хранит
# энергию, — в одной сети, провода не нужны
func _rebuild_power_networks() -> void:
	networks.clear()
	var network: PowerNetwork = PowerNetwork.new()
	for building in _get_all_buildings():
		building.network = null
		if building.is_power_node:
			_join_power_network(network, building)
	networks.append(network)

func _join_power_network(network: PowerNetwork, building: Building) -> void:
	building.network = network
	network.members.append(building)

# Сеть данных — дата-кабели по соседним клеткам и постройки, под которыми они лежат
func _rebuild_data_networks() -> void:
	data_networks.clear()
	for building in _get_all_buildings():
		building.data_network = null

	var visited: Dictionary[Vector2i, bool] = {}
	for start in cables:
		if visited.has(start) or not cables[start].is_data_node:
			continue
		var data_network: DataNetwork = DataNetwork.new()
		var stack: Array[Vector2i] = [start]
		visited[start] = true
		while not stack.is_empty():
			var current: Vector2i = stack.pop_back()
			cables[current].data_network = data_network
			data_network.nodes.append(cables[current])
			# Постройку 2x2 провод может пройти не одной клеткой: в сеть она входит один раз
			var building: Building = buildings.get(current)
			if building and building.is_data_node and not data_network.nodes.has(building):
				building.data_network = data_network
				data_network.nodes.append(building)
			elif building and building.is_data_endpoint and not data_network.endpoints.has(building):
				building.data_network = data_network
				data_network.endpoints.append(building)
			for direction in DIRECTIONS:
				var next: Vector2i = current + direction
				if not visited.has(next) and cables.has(next) and cables[next].is_data_node:
					visited[next] = true
					stack.append(next)
		data_networks.append(data_network)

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
	result.assign(get_placed_buildings() + cables.values() + pipes.values())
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
	for entry in data:
		# Постройку могли убрать из Database после сохранения
		if not Database.items.has(entry["Item"]):
			continue
		var building: Building = create_building(entry["Item"], entry["Cell"])
		building.mirrored = entry.get("Mirrored", false)
		building.load_save_data(entry["Data"])
		_add_building(building)
	rebuild_networks()

