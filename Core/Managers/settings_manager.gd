extends Node

# Настройки игры (пока только графика). Хранятся отдельно от сохранения мира
# Интерфейс и мир всегда в масштабе 1280x720: на большом экране всё крупнее, а не мельче.
# То же стоит в project.godot, здесь — на случай, если редактор перезапишет настройки
const BASE_SIZE: Vector2i = Vector2i(1280, 720)
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]

var settings_path: String = "user://settings.cfg"
# Тесты выключают, чтобы не трогать окно
var apply_on_start: bool = true
var is_fullscreen: bool = true
# Размер окна в оконном режиме; в полноэкранном берётся разрешение монитора
var resolution: Vector2i = Vector2i(1920, 1080)

func _ready() -> void:
	get_window().content_scale_size = BASE_SIZE
	_start.call_deferred()

func _start() -> void:
	if not apply_on_start:
		return
	load_settings()
	apply()

func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(settings_path) != OK:
		return
	is_fullscreen = config.get_value("graphics", "fullscreen", is_fullscreen)
	resolution = config.get_value("graphics", "resolution", resolution)

func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("graphics", "fullscreen", is_fullscreen)
	config.set_value("graphics", "resolution", resolution)
	config.save(settings_path)

func apply() -> void:
	var window: Window = get_window()
	if is_fullscreen:
		window.mode = Window.MODE_FULLSCREEN
		return
	window.mode = Window.MODE_WINDOWED
	# Окно больше экрана не влезет — берём самое большое из подходящих
	var available: Array[Vector2i] = get_resolutions()
	if not resolution in available:
		resolution = available.back()
	window.size = resolution
	window.move_to_center()

func set_fullscreen(value: bool) -> void:
	is_fullscreen = value
	apply()
	save_settings()

func set_resolution(value: Vector2i) -> void:
	resolution = value
	apply()
	save_settings()

# Оконные разрешения, которые помещаются на экран с окном
func get_resolutions() -> Array[Vector2i]:
	var screen_size: Vector2i = DisplayServer.screen_get_usable_rect(get_window().current_screen).size
	var result: Array[Vector2i] = []
	for option in RESOLUTIONS:
		if option.x <= screen_size.x and option.y <= screen_size.y:
			result.append(option)
	if result.is_empty():
		result.append(RESOLUTIONS[0])
	return result

func get_screen_size() -> Vector2i:
	return DisplayServer.screen_get_size(get_window().current_screen)
