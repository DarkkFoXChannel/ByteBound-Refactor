extends Node2D

# false — играть на нарисованной в редакторе карте (удобно для тестов)
@export var use_generated_map: bool = true
# Раз в сколько секунд на свободной траве вырастает дерево или камень
@export var respawn_interval: float = 30.0

@onready var terrain: TileMapLayer = get_node("Terrain")
@onready var gather_layer: TileMapLayer = get_node("GatherableLayer")
@onready var buildings: Node2D = get_node("Buildings")

var map_seed: int = 0
var is_started: bool = false
# Больше объектов, чем было в начале, не вырастет
var object_limit: int = 0
var respawn_timer: float = 0.0
var water_body: StaticBody2D = null
# Весь остров в мировых координатах — для карты (M)
var map_rect: Rect2 = Rect2()

func _ready() -> void:
	GameManager.world = self
	EventBus.cell_interaction.connect(_on_cell_interaction)
	EventBus.cell_dismantle.connect(_on_cell_dismantle)
	# Игрок и интерфейс готовы только после _ready всей сцены
	_start_game.call_deferred()

func _start_game() -> void:
	if not GameManager.save_manager.load_game():
		if use_generated_map:
			map_seed = randi()
			var spawn: Vector2i = MapGenerator.new().generate(map_seed, terrain, gather_layer)
			GameManager.player.global_position = terrain.map_to_local(spawn)
		object_limit = gather_layer.get_used_cells().size()
	_setup_water()
	var used_rect: Rect2i = terrain.get_used_rect()
	var tile_size: Vector2 = terrain.tile_set.tile_size
	map_rect = Rect2(Vector2(used_rect.position) * tile_size, Vector2(used_rect.size) * tile_size)
	GameManager.camera.snap_to_player()
	is_started = true

func _physics_process(delta: float) -> void:
	if not is_started:
		return
	respawn_timer += delta
	if respawn_timer >= respawn_interval:
		respawn_timer = 0.0
		_respawn_object()

func _on_cell_interaction(mouse_pos: Vector2):
	var map_mouse_pos: Vector2i = gather_layer.local_to_map(mouse_pos)

	# «Too far» и над пустой клеткой: иначе по надписи видно, что там что-то есть
	if not GameManager.is_in_reach(mouse_pos):
		GameManager.show_text("Too far", gather_layer.map_to_local(map_mouse_pos), GameManager.TEXT_BAD)
		return
	var building: Building = buildings.get_building(map_mouse_pos)
	var object: String = get_object_at(map_mouse_pos)
	# Провод не мешает собрать руду, вернувшуюся из-под разобранного бура
	if building is Cable and object != "":
		building = null
	if building == null and object == "":
		return
	if building:
		building.interact()
		return

	var object_data: Dictionary = Database.objects[object]
	var drop: String = object_data["Drop"]
	var database_drop_amount: Array = object_data["Drop_Amount"]
	var drop_amount: int = randi_range(database_drop_amount[0], database_drop_amount[1])
	var inventory: Node = GameManager.player.inventory
	var text_pos: Vector2 = gather_layer.map_to_local(map_mouse_pos)

	# Берём столько, сколько влезает в инвентарь, остальное пропадает
	var free_space: int = inventory.get_free_space(drop)
	if free_space <= 0:
		GameManager.show_text("Inventory full", mouse_pos, GameManager.TEXT_BAD)
		return
	drop_amount = mini(drop_amount, free_space)
	EventBus.add_item_to_inventory.emit(drop, drop_amount)
	GameManager.show_text("+%d %s" % [drop_amount, drop], text_pos)

	# Дополнительный дроп, например саженцы с деревьев
	if object_data.has("Bonus_Drop"):
		var bonus: String = object_data["Bonus_Drop"]
		var bonus_amount: int = mini(randi_range(object_data["Bonus_Amount"][0], object_data["Bonus_Amount"][1]), inventory.get_free_space(bonus))
		if bonus_amount > 0:
			EventBus.add_item_to_inventory.emit(bonus, bonus_amount)
			GameManager.show_text("+%d %s" % [bonus_amount, bonus], text_pos, GameManager.TEXT_GOOD)

	#TODO: 	Когда дроп будет выпадать в мир, удаление объекта переместить
	#		выше эмитирования сигнала, чтобы объект всё равно удалялся
	gather_layer.set_cell(map_mouse_pos, -1)

func _on_cell_dismantle(mouse_pos: Vector2):
	var cell: Vector2i = gather_layer.local_to_map(mouse_pos)
	if buildings.get_building(cell) and not GameManager.is_in_reach(mouse_pos):
		GameManager.show_text("Too far", gather_layer.map_to_local(cell), GameManager.TEXT_BAD)
		return
	buildings.dismantle(cell)

# Название объекта из Database.objects в клетке или ""
func get_object_at(cell: Vector2i) -> String:
	var atlas_coords: Vector2i = gather_layer.get_cell_atlas_coords(cell)
	if atlas_coords == Vector2i(-1, -1):
		return ""
	for object in Database.objects:
		if Database.objects[object]["Atlas_Coords"].has(atlas_coords):
			return object
	return ""

func is_land(cell: Vector2i) -> bool:
	var tile_data: TileData = terrain.get_cell_tile_data(cell)
	return tile_data != null and tile_data.terrain == 0

func _respawn_object() -> void:
	if gather_layer.get_used_cells().size() >= object_limit:
		return
	var player_cell: Vector2i = terrain.local_to_map(GameManager.player.global_position)
	var cells: Array[Vector2i] = terrain.get_used_cells()
	for attempt in 10:
		var cell: Vector2i = cells.pick_random()
		if not is_land(cell) or get_object_at(cell) != "" or buildings.get_building(cell):
			continue
		if absi(cell.x - player_cell.x) <= 2 and absi(cell.y - player_cell.y) <= 2:
			continue
		var object: String = "Tree" if randf() < 0.7 else "Rock"
		gather_layer.set_cell(cell, 0, Database.objects[object]["Atlas_Coords"].pick_random())
		return

# Океан — цвет фона (цвет воды берём из тайла берега), по воде ходить нельзя
func _setup_water() -> void:
	var atlas: TileSetAtlasSource = terrain.tile_set.get_source(0)
	RenderingServer.set_default_clear_color(atlas.texture.get_image().get_pixel(2, 2))

	if water_body:
		water_body.queue_free()
	water_body = StaticBody2D.new()
	add_child(water_body)
	# Прямоугольник на каждый отрезок воды в строке
	var tile_size: Vector2 = terrain.tile_set.tile_size
	var rect: Rect2i = terrain.get_used_rect().grow(2)
	for y in range(rect.position.y, rect.end.y):
		var run_start: int = -1
		for x in range(rect.position.x, rect.end.x + 1):
			var is_water: bool = x < rect.end.x and not is_land(Vector2i(x, y))
			if is_water and run_start == -1:
				run_start = x
			elif not is_water and run_start != -1:
				var shape: RectangleShape2D = RectangleShape2D.new()
				shape.size = Vector2(x - run_start, 1) * tile_size
				var collision: CollisionShape2D = CollisionShape2D.new()
				collision.shape = shape
				collision.position = Vector2(run_start + (x - run_start) / 2.0, y + 0.5) * tile_size
				water_body.add_child(collision)
				run_start = -1

func get_save_data() -> Dictionary:
	return {
		Seed = map_seed,
		Terrain = terrain.tile_map_data,
		Objects = gather_layer.tile_map_data,
		Object_Limit = object_limit,
	}

func load_save_data(data: Dictionary) -> void:
	map_seed = data["Seed"]
	terrain.tile_map_data = data["Terrain"]
	gather_layer.tile_map_data = data["Objects"]
	object_limit = data["Object_Limit"]
