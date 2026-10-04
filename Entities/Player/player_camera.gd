extends Camera2D

@export var player: CharacterBody2D = GameManager.player
@export_range(1, 15) var camera_smoothness: float = 6.0
# Ступени зума колесом мыши: меньше — дальше
@export var zoom_levels: Array[float] = [1.5, 2.0, 2.5, 3.0, 4.0, 5.0]
@export var default_zoom_level: int = 0
@export var zoom_smoothness: float = 10.0

var zoom_level: int = 0
# M — камера отъезжает так, чтобы был виден весь остров
var is_map_view: bool = false

func _ready() -> void:
	GameManager.camera = self
	zoom_level = default_zoom_level
	zoom = Vector2.ONE * zoom_levels[zoom_level]

# Камера догоняет игрока на шагах физики, как и сам игрок: с интерполяцией физики Godot сглаживает
# обоих между шагами одинаково. Если двигать камеру в _process, мир на экране сдвигается рывком
# раз в шаг физики, а игрок плавно — на мониторе чаще 60 Гц это видно как дрожание
func _physics_process(delta: float) -> void:
	if not player:
		return
	var target_position: Vector2 = GameManager.world.map_rect.get_center() if is_map_view else player.global_position
	global_position = global_position.lerp(target_position, minf(camera_smoothness * delta, 1.0))

func _process(delta: float) -> void:
	if not player:
		return
	var target_zoom: float = _get_map_zoom(GameManager.world.map_rect) if is_map_view else zoom_levels[zoom_level]
	zoom = zoom.lerp(Vector2.ONE * target_zoom, minf(zoom_smoothness * delta, 1.0))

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
