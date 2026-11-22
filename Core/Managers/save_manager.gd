extends Node

# Одно сохранение: мир, игрок и постройки. Формат — текстовый Variant Godot (var_to_str)
# 2 — провода под машинами (в версии 1 постройки подключались соседством)
# 3 — диски сети: накопитель хранит диски, а не предметы (старые накопители получают диски сами)
# 4 — клетка 16 пикселей и мир из пака Tiny Factory: старые миры не переносятся
const SAVE_VERSION: int = 4
const AUTOSAVE_INTERVAL: float = 60.0

const SAVE_SLOTS: int = 3
const LEGACY_SAVE_PATH: String = "user://savegame.sav"

var save_path: String = LEGACY_SAVE_PATH
var active_slot: int = 1
var pending_start: String = ""
# Сцена перезапущена из главного меню: меню не показывать снова
var start_from_menu: bool = false
var is_autosave_enabled: bool = true
var autosave_timer: float = 0.0

func get_slot_path(slot: int) -> String:
	return "user://save_slot_%d.sav" % slot

# Файл слота: у первого слота старое одиночное сохранение считается его же
func _slot_file(slot: int) -> String:
	var path: String = get_slot_path(slot)
	if slot == 1 and not FileAccess.file_exists(path) and FileAccess.file_exists(LEGACY_SAVE_PATH):
		return LEGACY_SAVE_PATH
	return path

func slot_has_save(slot: int) -> bool:
	return FileAccess.file_exists(_slot_file(slot))

func select_slot(slot: int) -> void:
	active_slot = clampi(slot, 1, SAVE_SLOTS)
	save_path = _slot_file(active_slot)

func get_slot_seed(slot: int) -> int:
	var path: String = _slot_file(slot)
	if not FileAccess.file_exists(path):
		return 0
	var data = str_to_var(FileAccess.get_file_as_string(path))
	return int(data.get("World", {}).get("Seed", 0)) if data is Dictionary else 0

# Время последней записи слота (unix), 0 — слота нет
func get_slot_saved_at(slot: int) -> int:
	var path: String = _slot_file(slot)
	return FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0

# Слот, сохранённый последним, или 0, если сохранений нет
func get_latest_slot() -> int:
	var latest: int = 0
	var latest_time: int = -1
	for slot in range(1, SAVE_SLOTS + 1):
		var saved_at: int = get_slot_saved_at(slot)
		if saved_at > 0 and saved_at > latest_time:
			latest_time = saved_at
			latest = slot
	return latest

func start_slot(slot: int, start_new: bool) -> void:
	select_slot(slot)
	pending_start = "new" if start_new else "load"
	start_from_menu = true
	if start_new:
		_remove_slot_save(slot)
		# После удаления путь снова указывает на файл слота, а не на старое сохранение
		select_slot(slot)
	get_tree().paused = false
	get_tree().reload_current_scene()

func consume_pending_start() -> String:
	var result: String = pending_start
	pending_start = ""
	return result

func _remove_slot_save(slot: int) -> void:
	for path in [get_slot_path(slot), LEGACY_SAVE_PATH if slot == 1 else ""]:
		if path != "" and FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _process(delta: float) -> void:
	if not is_autosave_enabled or not _is_game_running() or get_tree().paused:
		return
	autosave_timer += delta
	if autosave_timer >= AUTOSAVE_INTERVAL:
		save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_autosave_enabled and _is_game_running():
		save_game()

func _is_game_running() -> bool:
	return is_instance_valid(GameManager.world) and GameManager.world.is_started

func has_save() -> bool:
	return FileAccess.file_exists(save_path) or (active_slot == 1 and FileAccess.file_exists(LEGACY_SAVE_PATH))

func save_game() -> void:
	autosave_timer = 0.0
	var player: CharacterBody2D = GameManager.player
	var tutorial_data: Dictionary = GameManager.tutorial.get_save_data() if is_instance_valid(GameManager.tutorial) else {}
	var data: Dictionary = {
		Version = SAVE_VERSION,
		World = GameManager.world.get_save_data(),
		Buildings = GameManager.buildings.get_save_data(),
		Disks = GameManager.disks.get_save_data(),
		Tutorial = tutorial_data,
		Player = {
			Position = player.global_position,
			Inventory = player.inventory.inventory_list,
			InventorySlots = player.inventory.get_slot_save_data(),
			Discovered = player.inventory.discovered_items,
			Equipment = player.equipment.equipped_items,
			Zoom = GameManager.camera.zoom_level,
		},
	}
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("Не удалось сохранить игру: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(var_to_str(data))
	GameManager.show_text("Game saved", player.global_position, GameManager.TEXT_GOOD)

# false — сохранения нет или оно не читается, тогда мир создаётся заново
func load_game() -> bool:
	# Диски прошлого мира (New World перезапускает сцену, а менеджеры живут дальше)
	GameManager.disks.clear()
	if not has_save():
		return false
	var data = str_to_var(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary or data.get("Version") != SAVE_VERSION:
		push_warning("Сохранение не подходит к этой версии игры, создаётся новый мир")
		return false
	if is_instance_valid(GameManager.tutorial):
		GameManager.tutorial.begin_save_load(data.get("Tutorial", {}))

	# Диски первыми: предметы на земле, в постройках и в инвентаре ищутся по имени в Database
	GameManager.disks.load_save_data(data.get("Disks", {}))
	GameManager.world.load_save_data(data["World"])
	GameManager.buildings.load_save_data(data["Buildings"])

	var player: CharacterBody2D = GameManager.player
	var player_data: Dictionary = data["Player"]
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

# Стереть сохранение и начать на новом острове
func new_world() -> void:
	# Удаляем именно текущий файл: тесты подменяют save_path своим путём и не должны
	# трогать настоящие слоты игрока
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if active_slot == 1 and save_path == get_slot_path(1) and FileAccess.file_exists(LEGACY_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY_SAVE_PATH))
	autosave_timer = 0.0
	pending_start = "new"
	start_from_menu = true
	get_tree().paused = false
	get_tree().reload_current_scene()
