class_name Deposits
extends TileMapLayer

const ATLAS: String = "res://World/Deposits/Art/TF_Deposits.png"
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var cells: Dictionary[Vector2i, String] = {}
var reserves: Dictionary[Vector2i, int] = {}

func _init() -> void:
	name = "Deposits"
	use_parent_material = true
	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = load(ATLAS)
	source.texture_region_size = Vector2i(16, 16)
	for y in source.get_atlas_grid_size().y:
		for x in source.get_atlas_grid_size().x:
			source.create_tile(Vector2i(x, y))
	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(16, 16)
	tile_set.add_source(source, 0)

func get_deposit(cell: Vector2i) -> String:
	return cells.get(cell, "")

func get_drop(cell: Vector2i) -> String:
	var deposit: String = get_deposit(cell)
	return Database.deposits[deposit]["Drop"] if deposit != "" else ""

func get_reserve(cell: Vector2i) -> int:
	return reserves.get(cell, -1)

# Неизвестная залежь (убранный мод) тихо пропускается
func set_deposit(cell: Vector2i, deposit: String, reserve: int = -1) -> void:
	if not Database.deposits.has(deposit):
		clear_deposit(cell)
		return
	cells[cell] = deposit
	if reserve >= 0:
		reserves[cell] = reserve
	elif not reserves.has(cell):
		reserves[cell] = _get_default_reserve()
	_refresh_around(cell)

func clear_deposit(cell: Vector2i) -> void:
	if cells.has(cell):
		cells.erase(cell)
		reserves.erase(cell)
		_refresh_around(cell)

func mine_cell(cell: Vector2i, amount: int = 1) -> void:
	if not cells.has(cell):
		return
	var mode: String = GameManager.ore_reserve_mode if GameManager and "ore_reserve_mode" in GameManager else "normal"
	if mode == "infinite" or GameManager.infinite_resources:
		return
	if reserves.has(cell):
		reserves[cell] -= amount
		if reserves[cell] <= 0:
			clear_deposit(cell)

func _get_default_reserve() -> int:
	var mode: String = GameManager.ore_reserve_mode if GameManager and "ore_reserve_mode" in GameManager else "normal"
	match mode:
		"low":
			return WorldConfig.RESERVE_LOW
		"high":
			return WorldConfig.RESERVE_HIGH
		"infinite":
			return -1
		_:
			return roundi(WorldConfig.RESERVE_NORMAL * randf_range(0.75, 1.25))

func clear_deposits() -> void:
	cells.clear()
	reserves.clear()
	clear()

func _refresh_around(cell: Vector2i) -> void:
	_refresh(cell)
	for side in SIDES:
		_refresh(cell + side)

func _refresh(cell: Vector2i) -> void:
	var deposit: String = get_deposit(cell)
	if deposit == "":
		erase_cell(cell)
		return
	var data: Dictionary = Database.deposits[deposit]
	if data.has("SingleAtlas"):
		var variants: Array = data["SingleAtlas"]
		set_cell(cell, 0, variants[posmod(hash(cell), variants.size())])
		return
	set_cell(cell, 0, data["Atlas"])

func get_save_data() -> Dictionary:
	var data: Dictionary = {}
	for cell in cells:
		data[cell] = [cells[cell], reserves.get(cell, WorldConfig.RESERVE_NORMAL)]
	return data

func load_save_data(data: Dictionary) -> void:
	clear_deposits()
	for cell in data:
		# В старых сохранениях хранилась строка или пара [название, остаток].
		var entry: Variant = data[cell]
		var deposit: String = ""
		var reserve: int = -1
		if entry is Array and not entry.is_empty():
			deposit = entry[0]
			if entry.size() > 1:
				reserve = int(entry[1])
		elif entry is String:
			deposit = entry
		if deposit != "":
			set_deposit(cell, deposit, reserve)
