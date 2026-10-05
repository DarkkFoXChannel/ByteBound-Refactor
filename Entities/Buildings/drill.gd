class_name Drill
extends Machine

@export var mine_time: float = 3.0
@export var output_limit: int = 50

# Объект под буром ("Copper Ore") и плитки руды из-под него: смещение от левой верхней клетки ->
# плитка атласа объектов. Вернутся на место при разборке
var deposit: String = ""
var deposit_tiles: Dictionary = {}

@onready var deposit_layer: Node2D = get_node("Deposit")

func _ready() -> void:
	super()
	deposit_layer.draw.connect(_draw_deposit)

# Руда под буром — плитки атласа объектов на своих клетках
func _draw_deposit() -> void:
	var atlas: TileSetAtlasSource = GameManager.world.gather_layer.tile_set.get_source(0)
	var tile_size: Vector2 = Vector2(atlas.texture_region_size)
	for offset in deposit_tiles:
		var corner: Vector2 = Vector2(offset) * tile_size - Vector2(size) * tile_size / 2.0
		deposit_layer.draw_texture_rect_region(atlas.texture, Rect2(corner, tile_size), atlas.get_tile_texture_region(deposit_tiles[offset]))

func _physics_process(delta: float) -> void:
	_exchange_with_network()
	_transfer_ports(delta)
	is_working = false
	if not has_job():
		return
	var rate: float = get_power_ratio() * get_speed()
	if rate <= 0.0:
		return
	is_working = true
	progress += delta * rate
	if progress >= mine_time:
		progress = 0.0
		var ore: String = get_ore()
		output[ore] = output.get(ore, 0) + 1
		GameManager.discover(ore)

# Руда выпадает только из жёлоба — снизу справа, у отражённого бура снизу слева — на ленту под ним,
# если она не смотрит в бур. С других сторон бур с лентами не связан
func get_chute_cell() -> Vector2i:
	return cell + Vector2i(0 if mirrored else size.x - 1, size.y)

func get_output_belt() -> Conveyor:
	var belt: Conveyor = GameManager.buildings.get_building(get_chute_cell()) as Conveyor
	return belt if belt and belt.direction != Vector2i.UP else null

func get_ore() -> String:
	return Database.objects[deposit]["Drop"]

func has_job() -> bool:
	return output.get(get_ore(), 0) < output_limit

func get_progress_ratio() -> float:
	return progress / mine_time

func get_status_text() -> String:
	var lines: PackedStringArray = []
	lines.append("Mining %s" % get_ore() if has_job() else "Storage full")
	lines.append(_get_power_text())
	lines.append("Ready: %d / %d" % [output.get(get_ore(), 0), output_limit])
	if get_speed() != speed:
		lines.append("Speed %d%%" % roundi(get_speed() / speed * 100.0))
	if get_output_belt() != null:
		lines.append("Drops ore onto the belt under its chute")
	elif is_data_online():
		lines.append("Sends ore to the network")
	return "\n".join(lines)

func get_save_data() -> Dictionary:
	var data: Dictionary = super()
	data["Deposit"] = deposit
	data["Deposit_Tiles"] = deposit_tiles
	return data

func load_save_data(data: Dictionary) -> void:
	super(data)
	deposit = data["Deposit"]
	deposit_tiles = data.get("Deposit_Tiles", {})
