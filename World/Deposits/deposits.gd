class_name Deposits
extends TileMapLayer

# Залежи руды на земле, как в Factorio: слой под постройками, у клетки — залежь из Database.deposits
# и сколько в ней осталось. Добывает только бур (take), руками нельзя; кончилась — клетка пустеет.
# Плитка — из набора 3x3 залежи (углы, края, середина) по соседям с той же залежью

const ATLAS: String = "res://World/Deposits/Art/TF_Deposits.png"
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var cells: Dictionary[Vector2i, String] = {}
var amounts: Dictionary[Vector2i, int] = {}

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

func get_amount(cell: Vector2i) -> int:
	return amounts.get(cell, 0)

# Неизвестная залежь (убранный мод) тихо пропускается
func set_deposit(cell: Vector2i, deposit: String, amount: int) -> void:
	if not Database.deposits.has(deposit) or amount <= 0:
		return
	cells[cell] = deposit
	amounts[cell] = amount
	_refresh_around(cell)

# Забирает с клетки до amount штук, возвращает сколько взято
func take(cell: Vector2i, amount: int = 1) -> int:
	var taken: int = mini(amount, get_amount(cell))
	if taken <= 0:
		return 0
	amounts[cell] -= taken
	if amounts[cell] <= 0:
		cells.erase(cell)
		amounts.erase(cell)
		_refresh_around(cell)
	return taken

func clear_deposits() -> void:
	cells.clear()
	amounts.clear()
	clear()

func _refresh_around(cell: Vector2i) -> void:
	_refresh(cell)
	for side in SIDES:
		_refresh(cell + side)

# Край набора там, где соседа с той же залежью нет; нет с обеих сторон — середина
func _refresh(cell: Vector2i) -> void:
	var deposit: String = get_deposit(cell)
	if deposit == "":
		erase_cell(cell)
		return
	var column: int = _pick_side(get_deposit(cell + Vector2i.LEFT) == deposit, get_deposit(cell + Vector2i.RIGHT) == deposit)
	var row: int = _pick_side(get_deposit(cell + Vector2i.UP) == deposit, get_deposit(cell + Vector2i.DOWN) == deposit)
	set_cell(cell, 0, Database.deposits[deposit]["Atlas"] + Vector2i(column, row))

func _pick_side(has_before: bool, has_after: bool) -> int:
	if has_before == has_after:
		return 1
	return 2 if has_before else 0

func get_save_data() -> Dictionary:
	var data: Dictionary = {}
	for cell in cells:
		data[cell] = [cells[cell], amounts[cell]]
	return data

func load_save_data(data: Dictionary) -> void:
	clear_deposits()
	for cell in data:
		set_deposit(cell, data[cell][0], data[cell][1])
