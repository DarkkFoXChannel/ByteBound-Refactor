extends Node2D

# false — играть на нарисованной в редакторе карте (удобно для тестов)
@export var use_generated_map: bool = true
# Раз в сколько секунд на свободной траве вырастает дерево или камень
@export var respawn_interval: float = 30.0

# Удар (ЛКМ) достаёт на две клетки вокруг игрока — как размах анимации
const HIT_REACH: int = 2
# Обычный удар — короткая вспышка с лёгким покраснением, последний — красный, как в первой ByteBound
const HIT_FLASH: Color = Color(1.5, 1.15, 1.15)
const BREAK_FLASH: Color = Color(0.686, 0.237, 0.147)
# Добыча рассыпается на несколько кучек и притягивается к игроку через полсекунды
const LOOT_PILES: int = 3
const LOOT_PICKUP_DELAY: float = 0.5
const LOOT_SPREAD: float = 12.0
# Q роняет рядом с игроком вразброс на таком расстоянии
const DROP_RADIUS: Vector2 = Vector2(14.0, 22.0)

# Земля под всем, трава с проплешинами, украшения и вода поверх — плитки пака Tiny Factory
@onready var terrain: TileMapLayer = get_node("Terrain")
@onready var grass_layer: TileMapLayer = get_node("Grass")
@onready var decor_layer: TileMapLayer = get_node("Decor")
@onready var water_layer: TileMapLayer = get_node("Water")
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
# Здоровье начатых объектов; нетронутые берут Health из Database.objects
var object_health: Dictionary[Vector2i, float] = {}
# Единственный контур тайла переключается атомарно между целями; текстуры и альфа-маски кешируются.
var active_hover_outline: HoverOutlineRenderer = null
var active_hover_building: Building = null
var active_building_outline: Sprite2D = null
var hover_outline_textures: Dictionary[String, Texture2D] = {}
var hover_source_images: Dictionary[int, Image] = {}
var hover_tile_images: Dictionary[String, Image] = {}
# Предметы на земле
var drops: Node2D = null
# Залежи руды под постройками (World/Deposits).
var deposits: Deposits = null

func _ready() -> void:
	GameManager.world = self
	EventBus.cell_interaction.connect(_on_cell_interaction)
	EventBus.cell_dismantle.connect(_on_cell_dismantle)
	drops = Node2D.new()
	drops.name = "Drops"
	drops.y_sort_enabled = true
	drops.use_parent_material = true
	add_child(drops)
	deposits = Deposits.new()
	add_child(deposits)
	move_child(deposits, water_layer.get_index())
	# Игрок и интерфейс готовы только после _ready всей сцены
	_start_game.call_deferred()

func _start_game() -> void:
	var requested_seed: int = GameManager.save_manager.pending_seed
	GameManager.save_manager.pending_seed = -1
	if requested_seed >= 0:
		GameManager.disks.clear()
	var loaded: bool = requested_seed < 0 and GameManager.save_manager.load_game()
	if not loaded:
		if use_generated_map:
			map_seed = requested_seed if requested_seed >= 0 else randi()
			var settings: Dictionary = GameManager.save_manager.pending_settings if GameManager and GameManager.save_manager else {}
			var generator: MapGenerator = MapGenerator.new()
			var spawn: Vector2i = generator.generate(map_seed, get_layers(), settings)
			GameManager.player.global_position = terrain.map_to_local(spawn)
			for cell in generator.deposits:
				deposits.set_deposit(cell, generator.deposits[cell], generator.deposit_reserves.get(cell, -1))
		else:
			_convert_old_objects(true)
		object_limit = gather_layer.get_used_cells().size()
	if use_generated_map:
		_place_terminal()
	_setup_water()
	# Остров — клетки с землёй, море вокруг в карту не входит
	var used_rect: Rect2i = terrain.get_used_rect()
	var tile_size: Vector2 = terrain.tile_set.tile_size
	map_rect = Rect2(Vector2(used_rect.position) * tile_size, Vector2(used_rect.size) * tile_size)
	GameManager.camera.snap_to_player()
	is_started = true
	if requested_seed >= 0 and not GameManager.save_manager.save_game(false):
		GameManager.show_text(GameManager.settings.menu_text("Мир не сохранён", "Save failed"), GameManager.player.global_position, GameManager.TEXT_BAD)

func _place_terminal() -> void:
	for building in buildings.get_placed_buildings():
		if building.item_name == "Planetary Terminal":
			return
	# Старые острова могут быть застроены. Оставляем свободный периметр.
	var origin := MapGenerator.new().center + Vector2i(2, -5)
	for radius in range(WorldConfig.SIZE_LARGE.x):
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var site := origin + Vector2i(x, y)
				if _terminal_fits(site):
					buildings._add_building(buildings.create_building("Planetary Terminal", site))
					return

func _terminal_fits(site: Vector2i) -> bool:
	var player_cell := terrain.local_to_map(GameManager.player.global_position)
	for x in range(-1, 5):
		for y in range(-1, 4):
			var at := site + Vector2i(x, y)
			if at == player_cell or not is_land(at) or buildings.get_building(at) or buildings.pipes.has(at):
				return false
			if get_object_at(at) != "" or deposits.get_deposit(at) != "":
				return false
	return true

func get_layers() -> Dictionary:
	return {Ground = terrain, Grass = grass_layer, Decor = decor_layer, Water = water_layer, Objects = gather_layer}

func _physics_process(delta: float) -> void:
	if not is_started:
		return
	respawn_timer += delta
	if respawn_timer >= respawn_interval:
		respawn_timer = 0.0
		_respawn_object()

# F — использовать постройку. Объекты ломаются ударами (ЛКМ, hit_object)
func _on_cell_interaction(mouse_pos: Vector2):
	var cell: Vector2i = gather_layer.local_to_map(mouse_pos)
	# «Too far» и над пустой клеткой: иначе по надписи видно, что там что-то есть
	if not GameManager.is_in_reach(mouse_pos):
		GameManager.show_text("Too far", gather_layer.map_to_local(cell), GameManager.TEXT_BAD)
		return
	var building: Building = buildings.get_building(cell)
	if building:
		building.interact()

# ---------- удары и добыча ----------

func is_in_hit_reach(cell: Vector2i) -> bool:
	var player_cell: Vector2i = terrain.local_to_map(GameManager.player.global_position)
	return absi(cell.x - player_cell.x) <= HIT_REACH and absi(cell.y - player_cell.y) <= HIT_REACH

func get_max_health(cell: Vector2i) -> float:
	var object: String = get_object_at(cell)
	if object != "":
		return float(Database.objects[object]["Health"])
	return float(Database.DEPOSIT_HEALTH) if deposits.get_deposit(cell) != "" else 0.0

func get_object_health(cell: Vector2i) -> float:
	return object_health.get(cell, get_max_health(cell))

# У залежи полоска показывает отдельный цикл добычи, сама клетка не истощается.
func hit_object(world_pos: Vector2, damage: float = 1.0) -> void:
	var cell: Vector2i = get_object_cell_at_mouse(world_pos)
	if cell == Vector2i(-1, -1) or not is_in_hit_reach(cell) or damage <= 0.0:
		return
	var object: String = get_object_at(cell)
	var layer: TileMapLayer = gather_layer if object != "" else deposits
	var amount: int = 0
	if object == "":
		var deposit_name: String = deposits.get_deposit(cell)
		if deposit_name == "":
			return
		var data: Dictionary = Database.deposits[deposit_name]
		if GameManager.player.inventory.get_free_space(data.Drop) <= 0:
			return
		amount = 1
	var health: float = get_object_health(cell) - damage
	if health > 0.0:
		object_health[cell] = health
		_flash_object(layer, cell, HIT_FLASH, 0.2)
		return
	object_health.erase(cell)
	if object == "":
		_flash_object(layer, cell, HIT_FLASH, 0.3)
		deposits.mine_cell(cell, amount)
		spawn_loot(deposits.get_drop(cell), amount, layer.map_to_local(cell))
		return
	_flash_object(gather_layer, cell, BREAK_FLASH, 0.3)
	gather_layer.set_cell(cell, -1)
	_drop_loot(object, gather_layer.map_to_local(cell))

# Плитке отдельно цвет не задать, поэтому поверх кладём её копию: вспыхивает и гаснет
func _flash_object(layer: TileMapLayer, cell: Vector2i, color: Color, duration: float) -> void:
	var source: TileSetAtlasSource = layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
	var flash: Sprite2D = Sprite2D.new()
	flash.texture = source.texture
	flash.region_enabled = true
	flash.region_rect = source.get_tile_texture_region(layer.get_cell_atlas_coords(cell))
	# На полпикселя ниже плитки — рисуется сразу после неё, но под тем, кто стоит ниже.
	# Дерево выше своей клетки: его картинка сдвинута вверх, как у плитки
	var tile_data: TileData = layer.get_cell_tile_data(cell)
	flash.position = layer.map_to_local(cell) + Vector2(0.0, tile_data.y_sort_origin + 0.5)
	flash.offset = Vector2(0.0, -tile_data.y_sort_origin - 0.5) - Vector2(tile_data.texture_origin)
	flash.use_parent_material = true
	flash.modulate = color
	layer.add_child(flash)
	var tween: Tween = flash.create_tween()
	tween.tween_property(flash, "modulate:a", 0.0, duration)
	tween.tween_callback(flash.queue_free)

func _drop_loot(object: String, origin: Vector2) -> void:
	var object_data: Dictionary = Database.objects[object]
	var drop_amount: Array = object_data["Drop_Amount"]
	spawn_loot(object_data["Drop"], randi_range(drop_amount[0], drop_amount[1]), origin)
	# Дополнительный дроп, например саженцы с деревьев
	if object_data.has("Bonus_Drop"):
		var bonus_amount: Array = object_data["Bonus_Amount"]
		spawn_loot(object_data["Bonus_Drop"], randi_range(bonus_amount[0], bonus_amount[1]), origin)

# Добыча разлетается кучками вокруг точки, а если игрок рядом — к его ногам
func spawn_loot(item: String, amount: int, origin: Vector2) -> void:
	if amount <= 0:
		return
	var piles: int = mini(amount, LOOT_PILES)
	var player_pos: Vector2 = GameManager.player.global_position
	var is_player_near: bool = origin.distance_to(player_pos) < 48.0
	for pile in piles:
		var pile_amount: int = floori(amount / float(piles)) + (1 if pile < amount % piles else 0)
		var target: Vector2 = origin + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * LOOT_SPREAD
		if is_player_near:
			target = player_pos + player_pos.direction_to(origin) * 12.0 + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 4.0
		var loot := spawn_world_item(item, pile_amount, origin, LOOT_PICKUP_DELAY)
		loot.is_loot = true
		loot.throw_to(target, 0.3)

func spawn_world_item(item: String, amount: int, pos: Vector2, pickup_delay: float) -> WorldItem:
	var world_item: WorldItem = WorldItem.new()
	world_item.setup(item, amount, pickup_delay)
	world_item.position = pos
	drops.add_child(world_item)
	return world_item

# Стопка, отпущенная мышью над миром: летит от игрока к точке под курсором,
# но не дальше рабочего квадрата (как дотягивание)
func throw_item(item: String, amount: int, target: Vector2) -> void:
	var player_pos: Vector2 = GameManager.player.global_position
	var tile_size: Vector2 = Vector2(terrain.tile_set.tile_size)
	var center: Vector2 = terrain.map_to_local(terrain.local_to_map(player_pos))
	var half_reach: Vector2 = tile_size * (GameManager.REACH + 0.5) - Vector2(4.0, 4.0)
	target = target.clamp(center - half_reach, center + half_reach)
	var duration: float = clampf(player_pos.distance_to(target) / 300.0 + 0.2, 0.25, 0.6)
	_spawn_player_drop(item, amount, player_pos, duration).throw_to(target, duration)

# Q: предмет падает рядом с игроком в случайную сторону
func drop_near_player(item: String, amount: int) -> void:
	var player_pos: Vector2 = GameManager.player.global_position
	var target: Vector2 = player_pos + Vector2.from_angle(randf() * TAU) * randf_range(DROP_RADIUS.x, DROP_RADIUS.y)
	_spawn_player_drop(item, amount, player_pos, 0.3).throw_to(target, 0.3)

# Выброшенное игроком не притягивается обратно, пока он не отойдёт и не вернётся
func _spawn_player_drop(item: String, amount: int, pos: Vector2, flight_time: float) -> WorldItem:
	var world_item: WorldItem = spawn_world_item(item, amount, pos, flight_time)
	world_item.is_waiting_for_player_to_leave = true
	return world_item

func _on_cell_dismantle(mouse_pos: Vector2):
	var cell: Vector2i = gather_layer.local_to_map(mouse_pos)
	if buildings.get_building(cell) and not GameManager.is_in_reach(mouse_pos):
		GameManager.show_text("Too far", gather_layer.map_to_local(cell), GameManager.TEXT_BAD)
		return
	buildings.dismantle(cell)

# В картах до появления слоя залежей его задавали глыбы. В более новых убираем
# только глыбы над соответствующей залежью, сохраняя одиночные камни и деревья.
func _convert_old_objects(create_deposits: bool) -> void:
	for cell in gather_layer.get_used_cells():
		var coords: Vector2i = gather_layer.get_cell_atlas_coords(cell)
		var updated: Vector2i = Database.update_object_tile(coords)
		if updated != coords:
			gather_layer.set_cell(cell, 0, updated)
		var deposit: String = Database.get_boulder_deposit(get_object_at(cell))
		if deposit == "":
			continue
		if create_deposits:
			deposits.set_deposit(cell, deposit)
		if deposits.get_deposit(cell) == deposit:
			gather_layer.erase_cell(cell)
			object_limit = maxi(0, object_limit - 1)

# Название объекта из Database.objects в клетке или ""
func get_object_at(cell: Vector2i) -> String:
	var atlas_coords: Vector2i = gather_layer.get_cell_atlas_coords(cell)
	if atlas_coords == Vector2i(-1, -1):
		return ""
	for object in Database.objects:
		if Database.objects[object]["Atlas_Coords"].has(atlas_coords):
			return object
	return ""

# Курсор может попасть в крону выше клетки основания. Проверяем альфа-маски тайлов и выбираем
# верхний видимый объект в порядке Y-сортировки. Этот же результат используется для рубки.
func get_object_cell_at_mouse(world_pos: Vector2) -> Vector2i:
	var local_pos: Vector2 = gather_layer.to_local(world_pos)
	var center_cell: Vector2i = gather_layer.local_to_map(local_pos)
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_sort_y: float = -INF
	for y in range(center_cell.y - 3, center_cell.y + 2):
		for x in range(center_cell.x - 2, center_cell.x + 3):
			var cell: Vector2i = Vector2i(x, y)
			if get_object_at(cell) == "":
				continue
			var tile_data: TileData = gather_layer.get_cell_tile_data(cell)
			var tile_image: Image = _get_hover_tile_image(gather_layer, cell)
			if tile_data == null or tile_image == null:
				continue
			var texture_top_left: Vector2 = gather_layer.map_to_local(cell) - Vector2(tile_data.texture_origin) - Vector2(tile_image.get_size()) / 2.0
			var texture_pixel: Vector2 = local_pos - texture_top_left
			var pixel_x: int = floori(texture_pixel.x)
			var pixel_y: int = floori(texture_pixel.y)
			if pixel_x < 0 or pixel_y < 0 or pixel_x >= tile_image.get_width() or pixel_y >= tile_image.get_height():
				continue
			if tile_image.get_pixel(pixel_x, pixel_y).a <= 0.1:
				continue
			var sort_y: float = gather_layer.map_to_local(cell).y + tile_data.y_sort_origin
			# Y-сортировка рисует нижние объекты поверх верхних. При равной высоте используем
			# стабильный порядок клеток, чтобы выбор не зависел от направления движения мыши.
			var is_later_in_draw_order: bool = sort_y > best_sort_y
			if is_equal_approx(sort_y, best_sort_y):
				is_later_in_draw_order = cell.y > best_cell.y or (cell.y == best_cell.y and cell.x > best_cell.x)
			if is_later_in_draw_order:
				best_cell = cell
				best_sort_y = sort_y
	# Видимая крона имеет приоритет. По свободной залежи можно попасть всей клеткой.
	if best_cell == Vector2i(-1, -1) and deposits and deposits.get_deposit(center_cell) != "" and not buildings.get_building(center_cell):
		return center_cell
	return best_cell

# Верх спрайта над его настоящей клеткой, даже когда курсор на кроне.
func get_resource_anchor(cell: Vector2i) -> Vector2:
	var layer: TileMapLayer = gather_layer if get_object_at(cell) != "" else deposits
	var image: Image = _get_hover_tile_image(layer, cell)
	var pos: Vector2 = layer.map_to_local(cell) - Vector2(layer.get_cell_tile_data(cell).texture_origin)
	if image != null:
		pos.y += image.get_used_rect().position.y - image.get_height() * 0.5
	return layer.to_global(pos)

func set_hovered_object(cell: Vector2i, building: Building = null) -> void:
	var layer: TileMapLayer = gather_layer if get_object_at(cell) != "" else deposits
	if cell == Vector2i(-1, -1) or not layer or layer.get_cell_source_id(cell) == -1:
		if is_instance_valid(active_hover_outline):
			active_hover_outline.clear_outline()
	else:
		var texture_key: String = _hover_tile_key(layer, cell)
		if not hover_outline_textures.has(texture_key):
			var tile_image: Image = _get_hover_tile_image(layer, cell)
			hover_outline_textures[texture_key] = _make_silhouette_outline(tile_image) if tile_image != null else null
		if not is_instance_valid(active_hover_outline):
			active_hover_outline = HoverOutlineRenderer.new()
			active_hover_outline.name = "ActiveObjectHoverOutline"
			active_hover_outline.use_parent_material = true
			active_hover_outline.z_index = 0
			gather_layer.add_child(active_hover_outline)
		var tile_data: TileData = layer.get_cell_tile_data(cell)
		var target_position: Vector2 = layer.map_to_local(cell) + Vector2(0, tile_data.y_sort_origin + 0.5)
		var target_draw_offset: Vector2 = Vector2(0, -tile_data.y_sort_origin - 0.5) - Vector2(tile_data.texture_origin) - Vector2(hover_outline_textures[texture_key].get_size()) / 2.0
		active_hover_outline.show_outline(hover_outline_textures[texture_key], target_position, target_draw_offset)
	if is_instance_valid(active_hover_building) and active_hover_building != building and is_instance_valid(active_building_outline):
		active_building_outline.visible = false
		active_hover_building = null
		active_building_outline = null
	if is_instance_valid(building):
		var building_sprite: Sprite2D = building.get_node_or_null("Sprite2D") as Sprite2D
		if building_sprite:
			if active_hover_building != building or not is_instance_valid(active_building_outline):
				active_hover_building = building
				active_building_outline = building_sprite.get_node_or_null("HoverSilhouette") as Sprite2D
				if active_building_outline == null:
					active_building_outline = Sprite2D.new()
					active_building_outline.name = "HoverSilhouette"
					active_building_outline.use_parent_material = true
					active_building_outline.z_index = 0
					building_sprite.add_child(active_building_outline)
				active_building_outline.position = building_sprite.offset
				active_building_outline.offset = Vector2.ZERO
				active_building_outline.flip_h = building_sprite.flip_h
			active_building_outline.texture = _get_sprite_outline(building_sprite)
			active_building_outline.visible = active_building_outline.texture != null

func _hover_tile_key(layer: TileMapLayer, cell: Vector2i) -> String:
	return "%s:%d:%s" % [layer.name, layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell)]

func _get_hover_tile_image(layer: TileMapLayer, cell: Vector2i) -> Image:
	var tile_key: String = _hover_tile_key(layer, cell)
	if hover_tile_images.has(tile_key):
		return hover_tile_images[tile_key]
	var source: TileSetAtlasSource = layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
	if source == null or source.texture == null:
		return null
	var source_id: int = source.get_instance_id()
	if not hover_source_images.has(source_id):
		hover_source_images[source_id] = source.texture.get_image()
	var region: Rect2i = source.get_tile_texture_region(layer.get_cell_atlas_coords(cell))
	var tile_image: Image = hover_source_images[source_id].get_region(region)
	tile_image.convert(Image.FORMAT_RGBA8)
	hover_tile_images[tile_key] = tile_image
	return tile_image

func _get_sprite_outline(source_sprite: Sprite2D) -> Texture2D:
	if source_sprite.texture == null:
		return null
	var sprite_key: String = "sprite:%d:%s:%s:%d:%d:%d:%d" % [
		source_sprite.texture.get_instance_id(),
		str(source_sprite.region_enabled),
		str(source_sprite.region_rect),
		source_sprite.frame_coords.x,
		source_sprite.frame_coords.y,
		source_sprite.hframes,
		source_sprite.vframes,
	]
	if hover_outline_textures.has(sprite_key):
		return hover_outline_textures[sprite_key]
	var image: Image = source_sprite.texture.get_image()
	if source_sprite.region_enabled:
		image = image.get_region(Rect2i(source_sprite.region_rect))
	elif source_sprite.hframes > 1 or source_sprite.vframes > 1:
		@warning_ignore("integer_division")
		var frame_size := Vector2i(image.get_width() / source_sprite.hframes, image.get_height() / source_sprite.vframes)
		var frame_rect := Rect2i(Vector2i(source_sprite.frame_coords) * frame_size, frame_size)
		image = image.get_region(frame_rect)
	var outline: Texture2D = _make_silhouette_outline(image)
	hover_outline_textures[sprite_key] = outline
	return outline

func _make_silhouette_outline(source_image: Image) -> Texture2D:
	var tile_image: Image = source_image.duplicate()
	tile_image.convert(Image.FORMAT_RGBA8)
	var outline_image: Image = Image.create(tile_image.get_width() + 2, tile_image.get_height() + 2, false, Image.FORMAT_RGBA8)
	for y in tile_image.get_height():
		for x in tile_image.get_width():
			if tile_image.get_pixel(x, y).a <= 0.1:
				continue
			for offset_y in range(-1, 2):
				for offset_x in range(-1, 2):
					var outline_x: int = x + offset_x
					var outline_y: int = y + offset_y
					var source_x: int = outline_x
					var source_y: int = outline_y
					if source_x >= 0 and source_y >= 0 and source_x < tile_image.get_width() and source_y < tile_image.get_height() and tile_image.get_pixel(source_x, source_y).a > 0.1:
						continue
					outline_image.set_pixel(outline_x + 1, outline_y + 1, Color.WHITE)
	return ImageTexture.create_from_image(outline_image)

# Суша — клетка с землёй, на которую не заходит вода
func is_land(cell: Vector2i) -> bool:
	return terrain.get_cell_source_id(cell) != -1 and water_layer.get_cell_source_id(cell) == -1

func _respawn_object() -> void:
	if gather_layer.get_used_cells().size() >= object_limit:
		return
	var player_cell: Vector2i = terrain.local_to_map(GameManager.player.global_position)
	var cells: Array[Vector2i] = terrain.get_used_cells()
	for attempt in 10:
		var cell: Vector2i = cells.pick_random()
		if not is_land(cell) or get_object_at(cell) != "" or buildings.get_building(cell) or deposits.get_deposit(cell) != "":
			continue
		if absi(cell.x - player_cell.x) <= 4 and absi(cell.y - player_cell.y) <= 4:
			continue
		var object: String = "Tree" if randf() < 0.7 else "Rock"
		gather_layer.set_cell(cell, 0, Database.objects[object]["Atlas_Coords"].pick_random())
		return

# Океан за краем плиток воды — цвет фона (самый частый цвет плитки воды), по воде ходить нельзя
func _setup_water() -> void:
	var atlas: TileSetAtlasSource = water_layer.tile_set.get_source(MapGenerator.ENVIRONMENT_SOURCE)
	var region: Rect2i = atlas.get_tile_texture_region(MapGenerator.WATER_ORIGIN + MapGenerator.CORNER_TILES[15])
	var water: Image = atlas.texture.get_image().get_region(region)
	var counts: Dictionary[Color, int] = {}
	for y in water.get_height():
		for x in water.get_width():
			counts[water.get_pixel(x, y)] = counts.get(water.get_pixel(x, y), 0) + 1
	var sea_color: Color = counts.keys()[0]
	for color in counts:
		if counts[color] > counts[sea_color]:
			sea_color = color
	RenderingServer.set_default_clear_color(sea_color)

	if water_body:
		water_body.queue_free()
	water_body = StaticBody2D.new()
	add_child(water_body)
	# Прямоугольник на каждый отрезок воды в строке
	var tile_size: Vector2 = terrain.tile_set.tile_size
	var rect: Rect2i = terrain.get_used_rect().grow(4)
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
		Grass = grass_layer.tile_map_data,
		Decor = decor_layer.tile_map_data,
		Water = water_layer.tile_map_data,
		Objects = gather_layer.tile_map_data,
		Object_Limit = object_limit,
		Object_Health = object_health.duplicate(),
		Deposits = deposits.get_save_data(),
		Drops = drops.get_children().map(func(world_item: WorldItem) -> Dictionary: return world_item.get_save_data()),
	}

func load_save_data(data: Dictionary) -> void:
	map_seed = data["Seed"]
	terrain.tile_map_data = data["Terrain"]
	grass_layer.tile_map_data = data["Grass"]
	decor_layer.tile_map_data = data["Decor"]
	water_layer.tile_map_data = data["Water"]
	gather_layer.tile_map_data = data["Objects"]
	object_limit = data["Object_Limit"]
	object_health.clear()
	deposits.load_save_data(data.get("Deposits", {}))
	_convert_old_objects(not data.has("Deposits"))
	var saved_health: Dictionary = data.get("Object_Health", {})
	for cell: Vector2i in saved_health:
		var hp: float = float(saved_health[cell])
		if hp > 0.0 and hp < get_max_health(cell):
			object_health[cell] = hp
	for drop in data.get("Drops", []):
		if Database.items.has(drop["Item"]):
			spawn_world_item(drop["Item"], drop["Amount"], drop["Position"], 0.0).is_loot = drop.get("Loot", false)
