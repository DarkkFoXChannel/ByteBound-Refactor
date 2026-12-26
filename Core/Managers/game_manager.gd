extends Node

signal scene_change_failed

const TITLE_SCENE: String = "res://UI/MainMenu/TitleScreen/title_screen.tscn"
const WORLD_SCENE: String = "res://main.tscn"
var switching_scene: bool = false

const TEXT_GOOD: Color = Color("8cf08c")
const TEXT_BAD: Color = Color("ff6b6b")
# Дотягивание: квадрат 17x17 клеток вокруг игрока
const REACH: int = 8

var world: Node2D = null
var player: CharacterBody2D = null
var player_inventory_ui: Control = null
var storage_panel: Control = null
var buildings: Node2D = null
var camera: Camera2D = null
var beacon_panel: Control = null
var network_panel: Control = null
var disk_workbench_panel: Control = null
var robot_arm_panel: Control = null
# Панель принтера и сканера сети (UI/NetworkIO), может не быть
var network_io_panel: Control = null
# Окно станции (UI/StationWindow), может не быть
var station_window: Control = null
# Перенос стопок мышью (UI/Inventory/item_transfer.gd)
var item_transfer: Control = null
var save_manager: Node = null
# Необязательные цели обучения (Tutorial/tutorial.gd), может не быть
var tutorial: Node = null
var settings: Node = null
# Диски сети со своим содержимым (Core/Managers/disk_manager.gd)
var disks: Node = null
# Курсор ушёл за окно (например, на второй монитор) — его последняя позиция ничего не значит
var is_mouse_in_window: bool = true
var infinite_resources: bool = false
var ore_reserve_mode: String = "normal"

func _init() -> void:
	# Сохранения, настройки и диски живут дочерними узлами, отдельные автозагрузки не нужны
	save_manager = preload("res://Core/Managers/save_manager.gd").new()
	save_manager.name = "SaveManager"
	add_child(save_manager)
	settings = preload("res://Core/Managers/settings_manager.gd").new()
	settings.name = "Settings"
	add_child(settings)
	disks = preload("res://Core/Managers/disk_manager.gd").new()
	disks.name = "Disks"
	add_child(disks)

func _ready() -> void:
	get_window().mouse_entered.connect(func() -> void: is_mouse_in_window = true)
	get_window().mouse_exited.connect(func() -> void: is_mouse_in_window = false)

func is_mouse_over_ui() -> bool:
	var viewport := player.get_viewport() if is_instance_valid(player) else get_viewport()
	return viewport.gui_get_hovered_control() != null

# Затемнение переживает обе сцены, включая выход из приостановленного мира.
func switch_scene(path: String, loading: Control = null) -> void:
	if switching_scene:
		return
	switching_scene = true
	var tree: SceneTree = get_tree()
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var veil := ColorRect.new()
	veil.color = Color("090e22")
	veil.self_modulate.a = 0.0
	layer.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var duration: float = 0.16 if settings.menu_animation else 0.0
	if loading:
		# Окно с именем острова остаётся на экране при выгрузке меню и генерации мира.
		loading.reparent(veil, false)
	var fade_in: float = duration * (2.0 if loading else 1.0)
	await layer.create_tween().tween_property(veil, "self_modulate:a", 1.0, fade_in).finished
	var error: Error = tree.change_scene_to_file(path)
	if error == OK:
		tree.paused = false
		await tree.scene_changed
		await tree.process_frame
		if path == TITLE_SCENE:
			disks.clear()
	else:
		scene_change_failed.emit()
	await layer.create_tween().tween_property(veil, "modulate:a", 0.0, duration).finished
	layer.queue_free()
	switching_scene = false

func is_modal_ui_open() -> bool:
	for window in get_tree().get_nodes_in_group("modal_ui_windows"):
		if window is CanvasItem and not window.is_visible_in_tree():
			continue
		var flag: Variant = window.get("is_open")
		if flag is bool and flag:
			return true
	return false

# Курсор в окне и над миром, а не над интерфейсом
func is_mouse_over_world() -> bool:
	return is_mouse_in_window and not is_mouse_over_ui()

# Игрок печатает в поле ввода: клавиши не должны двигать его и открывать окна
func is_typing() -> bool:
	var viewport := player.get_viewport() if is_instance_valid(player) else get_viewport()
	return viewport.gui_get_focus_owner() is LineEdit

func is_in_reach(world_pos: Vector2) -> bool:
	var terrain: TileMapLayer = world.terrain
	var target: Vector2i = terrain.local_to_map(world_pos)
	var center: Vector2i = terrain.local_to_map(player.global_position)
	return absi(target.x - center.x) <= REACH and absi(target.y - center.y) <= REACH

# Предмет встретился игроку: попал в инвентарь, в хранилище или вышел из машины
func discover(item: String) -> void:
	if player:
		player.inventory.discovered_items[item] = true

func show_text(text: String, world_pos: Vector2, color: Color = Color.WHITE) -> void:
	EventBus.floating_text_requested.emit(text, world_pos, color)
