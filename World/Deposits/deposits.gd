class_name Deposits
extends TileMapLayer

# Ручная добыча и бур читают один и тот же источник. Запаса у него нет.
# Соседние плитки старых карт по-прежнему образуют сплошное пятно.

const ATLAS: String = "res://World/Deposits/Art/TF_Deposits.png"
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var cells: Dictionary[Vector2i, String] = {}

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

# Неизвестная залежь (убранный мод) тихо пропускается
func set_deposit(cell: Vector2i, deposit: String) -> void:
	if not Database.deposits.has(deposit):
		return
	cells[cell] = deposit
	_refresh_around(cell)

func clear_deposits() -> void:
	cells.clear()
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
	var data: Dictionary = Database.deposits[deposit]
	var left: bool = get_deposit(cell + Vector2i.LEFT) == deposit
	var right: bool = get_deposit(cell + Vector2i.RIGHT) == deposit
	var up: bool = get_deposit(cell + Vector2i.UP) == deposit
	var down: bool = get_deposit(cell + Vector2i.DOWN) == deposit
	if data.has("SingleAtlas") and not (left or right or up or down):
		# Вариант не меняется при обновлении соседей или загрузке карты.
		var variants: Array = data["SingleAtlas"]
		set_cell(cell, 0, variants[posmod(hash(cell), variants.size())])
		return
	set_cell(cell, 0, data["Atlas"] + Vector2i(_pick_side(left, right), _pick_side(up, down)))

func _pick_side(has_before: bool, has_after: bool) -> int:
	if has_before == has_after:
		return 1
	return 2 if has_before else 0

func get_save_data() -> Dictionary:
	return cells.duplicate()

func load_save_data(data: Dictionary) -> void:
	clear_deposits()
	for cell in data:
		# В старых сохранениях хранилась пара [название, остаток].
		var entry: Variant = data[cell]
		if entry is Array and not entry.is_empty():
			entry = entry[0]
		if entry is String:
			set_deposit(cell, entry)
