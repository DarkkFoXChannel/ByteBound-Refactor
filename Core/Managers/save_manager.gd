extends Node

# Одно сохранение: мир, игрок и постройки. Формат — текстовый Variant Godot (var_to_str)
# 2 — провода под машинами (в версии 1 постройки подключались соседством)
# 3 — диски сети: накопитель хранит диски, а не предметы (старые накопители получают диски сами)
# 4 — клетка 16 пикселей и мир из пака Tiny Factory: старые миры не переносятся
const SAVE_VERSION: int = 4
const AUTOSAVE_INTERVAL: float = 60.0

var save_path: String = "user://savegame.sav"
var is_autosave_enabled: bool = true
var autosave_timer: float = 0.0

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
	return FileAccess.file_exists(save_path)

func save_game() -> void:
	autosave_timer = 0.0
	var player: CharacterBody2D = GameManager.player
	var data: Dictionary = {
		Version = SAVE_VERSION,
		World = GameManager.world.get_save_data(),
		Buildings = GameManager.buildings.get_save_data(),
		Disks = GameManager.disks.get_save_data(),
		Player = {
			Position = player.global_position,
			Inventory = player.inventory.inventory_list,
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

	# Диски первыми: предметы на земле, в постройках и в инвентаре ищутся по имени в Database
	GameManager.disks.load_save_data(data.get("Disks", {}))
	GameManager.world.load_save_data(data["World"])
	GameManager.buildings.load_save_data(data["Buildings"])

	var player: CharacterBody2D = GameManager.player
	var player_data: Dictionary = data["Player"]
	player.global_position = player_data["Position"]
	GameManager.camera.zoom_level = player_data.get("Zoom", GameManager.camera.default_zoom_level)
	for slot in player_data["Equipment"]:
		if player_data["Equipment"][slot] != "":
			player.equipment.equip(player_data["Equipment"][slot])
	player.inventory.discovered_items.assign(Database.known_items(player_data["Discovered"]))
	for item in player_data["Inventory"]:
		if Database.items.has(item):
			EventBus.add_item_to_inventory.emit(item, player_data["Inventory"][item])
	return true

# Стереть сохранение и начать на новом острове
func new_world() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	autosave_timer = 0.0
	get_tree().paused = false
	get_tree().reload_current_scene()
