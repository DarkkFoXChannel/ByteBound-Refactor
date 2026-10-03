extends Node2D

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const GHOST_OK: Color = Color(0.6, 1.0, 0.6, 0.75)
const GHOST_BLOCKED: Color = Color(1.0, 0.35, 0.35, 0.6)
const RANGE_COLOR: Color = Color(0.3, 0.9, 0.95, 0.85)
const REACH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)

@onready var terrain: TileMapLayer = get_node("../Terrain")
@onready var gather_layer: TileMapLayer = get_node("../GatherableLayer")
@onready var cables_layer: Node2D = get_node("../Cables")
@onready var ghost: Sprite2D = get_node("Ghost")

var buildings: Dictionary[Vector2i, Building] = {}
# Провода и трубы — отдельные слои: лежат и под машиной, и на одной клетке друг с другом
var cables: Dictionary[Vector2i, Cable] = {}
var pipes: Dictionary[Vector2i, Pipe] = {}
var pipes_layer: Node2D = null
var networks: Array[PowerNetwork] = []
var data_networks: Array[DataNetwork] = []
var fluid_networks: Array[FluidNetwork] = []
# Что сейчас ставим ("" — режим строительства выключен)
var build_item: String = ""
var is_dragging: bool = false
var last_placed_cell: Vector2i = Vector2i.MAX

func _ready() -> void:
	GameManager.buildings = self
	EventBus.build_mode_requested.connect(set_build_item)
	ghost.visible = false
	# Трубы лежат под проводами
	pipes_layer = Node2D.new()
	pipes_layer.name = "Pipes"
	pipes_layer.use_parent_material = true
	get_parent().add_child.call_deferred(pipes_layer)
	get_parent().move_child.call_deferred(pipes_layer, cables_layer.get_index())

func _process(_delta: float) -> void:
	if build_item == "":
		return
	queue_redraw()
	ghost.visible = GameManager.is_mouse_over_world()
	var cell: Vector2i = get_mouse_cell()
	var can_build: bool = can_place(build_item, cell)
	ghost.position = terrain.map_to_local(cell)
	ghost.modulate = GHOST_OK if can_build else GHOST_BLOCKED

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
	for building in buildings.values():
		if building.item_name == build_item:
			_draw_dotted_circle(building.position, radius)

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
	if build_item == "":
		return
	var is_click: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if is_click:
		if event.button_index == MOUSE_BUTTON_LEFT:
			is_dragging = true
			var cell: Vector2i = get_mouse_cell()
			if can_place(build_item, cell):
				place(build_item, cell)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			set_build_item("")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		set_build_item("")
		get_viewport().set_input_as_handled()

func set_build_item(item: String) -> void:
	build_item = item
	is_dragging = false
	last_placed_cell = Vector2i.MAX
	ghost.visible = item != ""
	if item != "":
		ghost.texture = Database.get_item_icon(item)
	_update_cable_overlay()
	queue_redraw()
	EventBus.build_mode_changed.emit(item)

func get_mouse_cell() -> Vector2i:
	return terrain.local_to_map(terrain.get_local_mouse_position())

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

func is_pipe_item(item: String) -> bool:
	return Database.items[item].get("Pipe", false)

func is_holding_cable() -> bool:
	return build_item != "" and is_cable_item(build_item)

func is_holding_pipe() -> bool:
	return build_item != "" and is_pipe_item(build_item)

func get_beacons() -> Array[Beacon]:
	var beacons: Array[Beacon] = []
	for building in buildings.values():
		var beacon: Beacon = building as Beacon
		if beacon:
			beacons.append(beacon)
	return beacons

# Точка доступа, до которой дотягивается Network Link на игроке
func get_linked_access_point() -> WirelessAccessPoint:
	var player: CharacterBody2D = GameManager.player
	if not player.equipment.is_equipped("Network Link"):
		return null
	for building in buildings.values():
		var access_point: WirelessAccessPoint = building as WirelessAccessPoint
		if access_point and access_point.is_data_online() and access_point.is_in_range(player.global_position):
			return access_point
	return null

# Сеть, из которой крафт берёт ингредиенты: по беспроводной связи или от терминала рядом
func get_crafting_network() -> DataNetwork:
	var access_point: WirelessAccessPoint = get_linked_access_point()
	if access_point:
		return access_point.data_network
	for building in buildings.values():
		var terminal: NetworkTerminal = building as NetworkTerminal
		if terminal and terminal.is_data_online() and GameManager.is_in_reach(terminal.global_position):
			return terminal.data_network
	return null

# is_drag — протяжка: заменяет только провод уровнем ниже, чтобы не перерезать дата-линии медью
func can_place(item: String, cell: Vector2i, is_drag: bool = false) -> bool:
	if not GameManager.is_in_reach(terrain.map_to_local(cell)):
		return false
	if is_cable_item(item):
		var old_cable: Cable = cables.get(cell)
		if old_cable:
			var old_level: int = Database.items[old_cable.item_name]["Cable"]
			var new_level: int = Database.items[item]["Cable"]
			if old_level == new_level or (is_drag and new_level < old_level):
				return false
			return GameManager.player.inventory.can_exchange({item: 1}, {old_cable.item_name: 1})
		# Под машину провод можно, под саженец — нет
		if buildings.has(cell):
			return not Database.items[buildings[cell].item_name].get("Walkable", false)
	elif is_pipe_item(item):
		if pipes.has(cell):
			return false
		if buildings.has(cell):
			return not Database.items[buildings[cell].item_name].get("Walkable", false)
	# Машина на провод или трубу — можно (дальше обычные проверки), саженец — нет
	elif buildings.has(cell) or ((cables.has(cell) or pipes.has(cell)) and Database.items[item].get("Walkable", false)):
		return false
	var tile_data: TileData = terrain.get_cell_tile_data(cell)
	if tile_data == null or tile_data.terrain != 0:
		return false

	var item_data: Dictionary = Database.items[item]
	var object: String = get_parent().get_object_at(cell)
	if item_data.get("Place_On", "") == "Deposit":
		return object != "" and Database.objects[object].get("Drillable", false)
	if object != "":
		return false
	# Насос — только на берегу: рядом должна быть вода
	if item_data.get("Place_On", "") == "Shore" and not _is_shore(cell):
		return false
	return item_data.get("Walkable", false) or not _is_player_in_cell(cell)

func _is_shore(cell: Vector2i) -> bool:
	for direction in DIRECTIONS:
		if not get_parent().is_land(cell + direction):
			return true
	return false

func _is_player_in_cell(cell: Vector2i) -> bool:
	var cell_rect: Rect2 = Rect2(terrain.map_to_local(cell) - Vector2(16.0, 16.0), Vector2(32.0, 32.0))
	# Ноги игрока — капсула коллизии из player.tscn
	var feet_rect: Rect2 = Rect2(GameManager.player.global_position - Vector2(4.0, 0.0), Vector2(8.0, 8.0))
	return cell_rect.intersects(feet_rect)

func create_building(item: String, cell: Vector2i) -> Building:
	var building: Building = load(Database.items[item]["Scene"]).instantiate()
	building.item_name = item
	building.cell = cell
	building.position = terrain.map_to_local(cell)
	return building

func _add_building(building: Building) -> void:
	if building is Cable:
		cables[building.cell] = building
		cables_layer.add_child(building)
	elif building is Pipe:
		pipes[building.cell] = building
		pipes_layer.add_child(building)
	else:
		buildings[building.cell] = building
		add_child(building)

func place(item: String, cell: Vector2i) -> void:
	var building: Building = create_building(item, cell)

	# Бур забирает плитку руды себе и рисует её под собой
	var drill: Drill = building as Drill
	if drill:
		drill.deposit = get_parent().get_object_at(cell)
		drill.deposit_atlas = gather_layer.get_cell_atlas_coords(cell)
		gather_layer.set_cell(cell, -1)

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
	var drill: Drill = building as Drill
	if drill:
		gather_layer.set_cell(cell, 0, drill.deposit_atlas)
	if building is Cable:
		cables.erase(cell)
	elif building is Pipe:
		pipes.erase(cell)
	else:
		buildings.erase(cell)
	building.queue_free()
	rebuild_networks()

# Саженец дорос: на его месте появляется дерево
func grow_tree(sapling: Sapling) -> void:
	if _is_player_in_cell(sapling.cell):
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

# Энергосеть — провода по соседним клеткам и постройки, под которыми лежит провод.
# Постройка без провода ни с чем не соединяется, даже если стоит вплотную
func _rebuild_power_networks() -> void:
	networks.clear()
	for building in _get_all_buildings():
		building.network = null

	var visited: Dictionary[Vector2i, bool] = {}
	for start in cables:
		if visited.has(start):
			continue
		var network: PowerNetwork = PowerNetwork.new()
		var stack: Array[Vector2i] = [start]
		visited[start] = true
		while not stack.is_empty():
			var current: Vector2i = stack.pop_back()
			_join_power_network(network, cables[current])
			if buildings.has(current) and buildings[current].is_power_node:
				_join_power_network(network, buildings[current])
			for direction in DIRECTIONS:
				var next: Vector2i = current + direction
				if not visited.has(next) and cables.has(next) and cables[current].connects_power(cables[next]):
					visited[next] = true
					stack.append(next)
		networks.append(network)

	# Без провода постройка сама по себе: генератор вхолостую, машина без энергии
	for building in buildings.values():
		if building.is_power_node and building.network == null:
			var network: PowerNetwork = PowerNetwork.new()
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
			var building: Building = buildings.get(current)
			if building and building.is_data_node:
				building.data_network = data_network
				data_network.nodes.append(building)
			elif building and building.is_data_endpoint:
				building.data_network = data_network
				data_network.endpoints.append(building)
				if building is Storage:
					data_network.storages.append(building)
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
			if buildings.has(current) and buildings[current].is_fluid_node:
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
	result.assign(buildings.values() + cables.values() + pipes.values())
	return result

func get_save_data() -> Array:
	_store_fluids_to_pipes()
	var data: Array = []
	for building in _get_all_buildings():
		data.append({Item = building.item_name, Cell = building.cell, Data = building.get_save_data()})
	return data

# is_old_layout — сохранение из версии, где постройки подключались соседством
func load_save_data(data: Array, is_old_layout: bool = false) -> void:
	for entry in data:
		# Постройку могли убрать из Database после сохранения
		if not Database.items.has(entry["Item"]):
			continue
		var building: Building = create_building(entry["Item"], entry["Cell"])
		building.load_save_data(entry["Data"])
		_add_building(building)
	if is_old_layout:
		_add_cables_under_old_layout()
	rebuild_networks()

# Раньше постройка подключалась, если рядом провод (или для энергии — соседняя машина).
# Подкладываем провод под всё, что было подключено, чтобы база работала как раньше
func _add_cables_under_old_layout() -> void:
	var added: Dictionary[Vector2i, String] = {}
	for cell in buildings:
		var building: Building = buildings[cell]
		if cables.has(cell):
			continue
		for direction in DIRECTIONS:
			var neighbour: Building = get_building(cell + direction)
			if neighbour == null:
				continue
			if building.connects_data(neighbour):
				added[cell] = "Data Cable"
				break
			if building.connects_power(neighbour):
				added[cell] = "Copper Cable"
	for cell in added:
		_add_building(create_building(added[cell], cell))
