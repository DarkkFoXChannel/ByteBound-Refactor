extends Node

# Каждый мир хранится в отдельном файле в формате Variant Godot (var_to_str).
# 2 — провода под машинами (в версии 1 постройки подключались соседством)
# 3 — диски сети: накопитель хранит диски, а не предметы (старые накопители получают диски сами)
# 4 — клетка 16 пикселей и мир из пака Tiny Factory: старые миры не переносятся
const SAVE_VERSION: int = 4
const AUTOSAVE_INTERVAL: float = 60.0

const LEGACY_NAME: String = "savegame.sav"
var save_directory: String = "user://"
var save_path: String = "user://savegame.sav"
var world_name: String = ""
var play_seconds: float = 0.0
var is_autosave_enabled: bool = true
var autosave_timer: float = 0.0
var pending_seed: int = -1
var pending_settings: Dictionary = {}
var _pending_load: Dictionary = {}
var _summaries: Dictionary[String, Dictionary] = {}

func get_slot_path(slot: int) -> String:
	return save_directory.path_join("save_slot_%d.sav" % slot)

func _is_world_file(filename: String) -> bool:
	if filename == LEGACY_NAME:
		return true
	var slot: int = filename.trim_prefix("save_slot_").trim_suffix(".sav").to_int()
	return slot > 0 and filename == get_slot_path(slot).get_file()

# Сначала проверяем файл. Ошибка чтения не должна превратить загрузку в новую игру.
func _read_world(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw: String = FileAccess.get_file_as_string(path)
	if not raw.begins_with("{") or not raw.rstrip(" \r\n\t").ends_with("}"):
		return {}
	var data: Variant = str_to_var(raw)
	if not data is Dictionary or data.get("Version") != SAVE_VERSION:
		return {}
	if not data.get("World") is Dictionary or not data.get("Buildings") is Array or not data.get("Player") is Dictionary:
		return {}
	var world: Dictionary = data.World
	var player: Dictionary = data.Player
	for layer: String in ["Terrain", "Grass", "Decor", "Water", "Objects"]:
		if not world.get(layer) is PackedByteArray:
			return {}
	if not world.get("Seed") is int or not world.get("Object_Limit") is int:
		return {}
	if not world.get("Deposits", {}) is Dictionary or not world.get("Drops", []) is Array:
		return {}
	for field: String in ["SavedAt", "PlaySeconds"]:
		if data.has(field) and (typeof(data[field]) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(data[field])):
			return {}
	if not player.get("Position") is Vector2 or not player.get("Equipment") is Dictionary or not player.get("Discovered") is Dictionary:
		return {}
	if not player.get("InventorySlots") is Array and not player.get("Inventory") is Dictionary:
		return {}
	for entry: Variant in data.Buildings:
		if not entry is Dictionary or not entry.get("Cell") is Vector2i or not entry.get("Item") is String or not entry.get("Data") is Dictionary:
			return {}
	return data

func _display_name(data: Dictionary, path: String) -> String:
	var title: String = str(data.get("Name", "")).strip_edges()
	if not title.is_empty():
		return title
	if path.get_file() == LEGACY_NAME:
		return GameManager.settings.menu_text("Первый мир", "First world")
	var number: String = path.get_file().get_basename().trim_prefix("save_slot_")
	return GameManager.settings.menu_text("Мир ", "World ") + number

# Не разбираем многомегабайтные карты заново при каждом возврате в «Играть».
# Перед самой загрузкой prepare_load всё равно читает и проверяет файл с диска.
func _remember(path: String, data: Dictionary) -> void:
	var modified: int = FileAccess.get_modified_time(path)
	_summaries[path] = {
		modified = modified, Name = str(data.get("Name", "")).left(24),
		valid = not data.is_empty(), seed_value = data.get("World", {}).get("Seed", 0),
		seconds = data.get("PlaySeconds", -1.0), saved_at = data.get("SavedAt", modified),
	}

func list_worlds() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for filename: String in DirAccess.get_files_at(save_directory):
		if not _is_world_file(filename):
			continue
		var path: String = save_directory.path_join(filename)
		if not _summaries.has(path) or _summaries[path].modified != FileAccess.get_modified_time(path):
			_remember(path, _read_world(path))
		var info: Dictionary = _summaries[path]
		result.append({
			path = path, title = _display_name(info, path), valid = info.valid,
			seed_value = info.seed_value, seconds = info.seconds, saved_at = info.saved_at,
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.saved_at > b.saved_at)
	return result

func remove_world(path: String) -> Error:
	if not _is_world_file(path.get_file()) or path != save_directory.path_join(path.get_file()) or _is_game_running():
		return ERR_INVALID_PARAMETER
	_summaries.erase(path)
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _free_path() -> String:
	var slot: int = 1
	while FileAccess.file_exists(get_slot_path(slot)):
		slot += 1
	return get_slot_path(slot)

func prepare_new(title: String, map_seed: int, settings: Dictionary = {}) -> void:
	save_path = _free_path()
	world_name = title.strip_edges()
	pending_seed = map_seed
	pending_settings = settings
	_pending_load = {}
	autosave_timer = 0.0
	play_seconds = 0.0

func prepare_load(path: String) -> bool:
	if not _is_world_file(path.get_file()) or path != save_directory.path_join(path.get_file()):
		return false
	_pending_load = _read_world(path)
	if _pending_load.is_empty():
		_summaries.erase(path)
		return false
	pending_seed = -1
	save_path = path
	autosave_timer = 0.0
	return true

func _process(delta: float) -> void:
	if not _is_game_running() or get_tree().paused:
		return
	play_seconds += delta
	if is_autosave_enabled:
		autosave_timer += delta
		if autosave_timer >= AUTOSAVE_INTERVAL:
			save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_autosave_enabled and _is_game_running():
		save_game()

func _is_game_running() -> bool:
	return is_instance_valid(GameManager.world) and GameManager.world.is_started

func has_save() -> bool:
	return FileAccess.file_exists(save_path)

func save_game(notify_player: bool = true) -> bool:
	if not _is_game_running():
		return false
	autosave_timer = 0.0
	var player: CharacterBody2D = GameManager.player
	var tutorial_data: Dictionary = GameManager.tutorial.get_save_data() if is_instance_valid(GameManager.tutorial) else {}
	var data: Dictionary = {
		Version = SAVE_VERSION,
		Name = world_name,
		PlaySeconds = play_seconds,
		SavedAt = Time.get_unix_time_from_system(),
		World = GameManager.world.get_save_data(),
		Buildings = GameManager.buildings.get_save_data(),
		Disks = GameManager.disks.get_save_data(),
		Tutorial = tutorial_data,
		Player = {
			Position = player.global_position,
			Inventory = player.inventory.inventory_list,
			InventorySlots = player.inventory.get_slot_save_data(),
			BuildHotbar = player.hotbar.get_save_data(),
			Discovered = player.inventory.discovered_items,
			Equipment = player.equipment.equipped_items,
			Zoom = GameManager.camera.zoom_level,
		},
	}
	# До успешной записи и закрытия временного файла исходный мир остаётся на месте.
	var temp: String = save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var written: bool = file.store_string(var_to_str(data))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if not written or error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(save_path)) != OK:
		return false
	_remember(save_path, data)
	if notify_player:
		GameManager.show_text(GameManager.settings.menu_text("Мир сохранён", "Game saved"), player.global_position, GameManager.TEXT_GOOD)
	return true

func load_game() -> bool:
	GameManager.disks.clear()
	var data: Dictionary = _pending_load if not _pending_load.is_empty() else _read_world(save_path)
	_pending_load = {}
	if data.is_empty():
		# При прямом F6 в main.tscn тоже не перезаписываем нечитаемый файл.
		if has_save():
			save_path = _free_path()
		world_name = ""
		play_seconds = 0.0
		return false
	world_name = _display_name(data, save_path)
	play_seconds = float(data.get("PlaySeconds", 0.0))
	if is_instance_valid(GameManager.tutorial):
		GameManager.tutorial.begin_save_load(data.get("Tutorial", {}))

	# Диски первыми: предметы на земле, в постройках и в инвентаре ищутся по имени в Database
	GameManager.disks.load_save_data(data.get("Disks", {}))
	GameManager.world.load_save_data(data["World"])
	GameManager.buildings.load_save_data(data["Buildings"])

	var player: CharacterBody2D = GameManager.player
	var player_data: Dictionary = data["Player"]
	player.hotbar.load_save_data(player_data.get("BuildHotbar"))
	player.global_position = player_data["Position"]
	GameManager.camera.zoom_level = player_data.get("Zoom", GameManager.camera.default_zoom_level)
	var legacy_equipment: Array[String] = []
	for slot in player_data["Equipment"]:
		if player_data["Equipment"][slot] != "":
			var equipped: String = player_data["Equipment"][slot]
			if Database.items.get(equipped, {}).get("Legacy", false):
				legacy_equipment.append(equipped)
			else:
				player.equipment.equip(equipped)
	player.inventory.discovered_items.assign(Database.known_items(player_data["Discovered"]))
	if player_data.has("InventorySlots"):
		var overflow: Dictionary = player.inventory.load_slot_save_data(player_data["InventorySlots"])
		for item in overflow:
			GameManager.world.drop_near_player(item, overflow[item])
	else:
		var inventory: Dictionary = Database.known_items(player_data["Inventory"])
		for item in inventory:
			var amount: int = int(inventory[item])
			var accepted: int = mini(amount, player.inventory.get_free_space(item))
			if accepted > 0:
				EventBus.add_item_to_inventory.emit(item, accepted)
			if amount > accepted:
				GameManager.world.drop_near_player(item, amount - accepted)
	for item in legacy_equipment:
		if player.inventory.get_free_space(item) > 0:
			EventBus.add_item_to_inventory.emit(item, 1)
		else:
			GameManager.world.drop_near_player(item, 1)
	if is_instance_valid(GameManager.tutorial):
		GameManager.tutorial.finish_save_load()
	return true
