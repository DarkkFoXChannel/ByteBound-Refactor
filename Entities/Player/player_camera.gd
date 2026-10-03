extends Camera2D

@export var player: CharacterBody2D = GameManager.player
@export_range(1, 15) var camera_smoothness: float = 6.0
# Ступени зума колесом мыши: меньше — дальше
@export var zoom_levels: Array[float] = [1.5, 2.0, 2.5, 3.0, 4.0, 5.0]
@export var default_zoom_level: int = 3
@export var zoom_smoothness: float = 10.0

var zoom_level: int = 0
# M — камера отъезжает так, чтобы был виден весь остров
var is_map_view: bool = false

func _ready() -> void:
	GameManager.camera = self
	zoom_level = default_zoom_level
	zoom = Vector2.ONE * zoom_levels[zoom_level]

func _process(_delta: float) -> void:
	if not player:
		return

	var target_position: Vector2 = player.global_position
	var target_zoom: float = zoom_levels[zoom_level]
	if is_map_view:
		var map_rect: Rect2 = GameManager.world.map_rect
		target_position = map_rect.get_center()
		target_zoom = _get_map_zoom(map_rect)
	global_position = global_position.lerp(target_position, camera_smoothness * _delta)
	zoom = zoom.lerp(Vector2.ONE * target_zoom, minf(zoom_smoothness * _delta, 1.0))

func _input(event: InputEvent) -> void:
	# Esc на карте закрывает карту, а не открывает меню паузы
	if GameManager.is_typing():
		return
	if event.is_action_pressed("map_view"):
		set_map_view(not is_map_view)
		get_viewport().set_input_as_handled()
	elif is_map_view and event.is_action_pressed("ui_cancel"):
		set_map_view(false)
		get_viewport().set_input_as_handled()

# Колесо над окнами Godot пропускает дальше, поэтому над интерфейсом зум не трогаем
func _unhandled_input(event: InputEvent) -> void:
	if is_map_view or not event is InputEventMouseButton or not event.pressed or GameManager.is_mouse_over_ui():
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		zoom_level = mini(zoom_level + 1, zoom_levels.size() - 1)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		zoom_level = maxi(zoom_level - 1, 0)
	else:
		return
	get_viewport().set_input_as_handled()

func set_map_view(value: bool) -> void:
	is_map_view = value
	EventBus.map_view_changed.emit(is_map_view)

# Сразу к игроку, без плавного подлёта (после загрузки)
func snap_to_player() -> void:
	is_map_view = false
	global_position = player.global_position
	zoom = Vector2.ONE * zoom_levels[zoom_level]
	reset_physics_interpolation()
	player.reset_physics_interpolation()

func _get_map_zoom(map_rect: Rect2) -> float:
	var screen_size: Vector2 = get_viewport_rect().size
	return minf(screen_size.x / map_rect.size.x, screen_size.y / map_rect.size.y) * 0.95
