extends Node

signal bindings_changed

# Настройки игры: графика и раскладка клавиш. Хранятся отдельно от сохранения мира
# Интерфейс и мир всегда в масштабе 1280x720: на большом экране всё крупнее, а не мельче.
# То же стоит в project.godot, здесь — на случай, если редактор перезапишет настройки
const BASE_SIZE: Vector2i = Vector2i(1280, 720)
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]
# Действия и их клавиши по умолчанию: Id — действие InputMap, Label — строка в меню управления,
# Section — раздел, Key — физическая клавиша. Меню управления строит список из этого массива
const BINDINGS: Array = [
	{Id = "move_up", Label = "Move Up", Section = "Movement", Key = KEY_W},
	{Id = "move_down", Label = "Move Down", Section = "Movement", Key = KEY_S},
	{Id = "move_left", Label = "Move Left", Section = "Movement", Key = KEY_A},
	{Id = "move_right", Label = "Move Right", Section = "Movement", Key = KEY_D},
	{Id = "interact", Label = "Use", Section = "Actions", Key = KEY_F},
	{Id = "dismantle", Label = "Dismantle", Section = "Actions", Key = KEY_X},
	{Id = "drop_item", Label = "Drop Item", Section = "Actions", Key = KEY_Q},
	{Id = "rotate", Label = "Rotate / Mirror", Section = "Actions", Key = KEY_R},
	{Id = "crafting_menu", Label = "Engineer's Book", Section = "Interface", Key = KEY_C},
	{Id = "open_network", Label = "Network Storage", Section = "Interface", Key = KEY_T},
	{Id = "map_view", Label = "Map", Section = "Interface", Key = KEY_M},
	{Id = "inventory", Label = "Inventory", Section = "Interface", Key = KEY_TAB},
	{Id = "factory_stats", Label = "Engineer's Book (statistics)", Section = "Interface", Key = KEY_P},
	{Id = "machine_overlay", Label = "Machine indicators", Section = "Interface", Key = KEY_ALT},
	{Id = "build_catalog", Label = "Building catalog", Section = "Hotbar", Key = KEY_B},
	# Идентификаторы прежних вкладок сохраняют пользовательские назначения.
	{Id = "build_tab_1", Label = "Slot 1", Section = "Hotbar", Key = KEY_1},
	{Id = "build_tab_2", Label = "Slot 2", Section = "Hotbar", Key = KEY_2},
	{Id = "build_tab_3", Label = "Slot 3", Section = "Hotbar", Key = KEY_3},
	{Id = "build_tab_4", Label = "Slot 4", Section = "Hotbar", Key = KEY_4},
	{Id = "build_tab_5", Label = "Slot 5", Section = "Hotbar", Key = KEY_5},
	{Id = "build_tab_6", Label = "Slot 6", Section = "Hotbar", Key = KEY_6},
	{Id = "build_tab_7", Label = "Slot 7", Section = "Hotbar", Key = KEY_7},
	{Id = "build_tab_8", Label = "Slot 8", Section = "Hotbar", Key = KEY_8},
	{Id = "build_tab_9", Label = "Slot 9", Section = "Hotbar", Key = KEY_9},
]

var settings_path: String = "user://settings.cfg"
# Тесты выключают, чтобы не трогать окно
var apply_on_start: bool = true
var is_fullscreen: bool = true
# Размер окна в оконном режиме; в полноэкранном берётся разрешение монитора
var resolution: Vector2i = Vector2i(1920, 1080)
var menu_language: String = "ru"
var confirm_exit: bool = true
var menu_animation: bool = true
var menu_brightness: int = 100
var menu_scale: int = 100

func menu_text(ru: String, en: String) -> String:
	return en if menu_language == "en" else ru

func _ready() -> void:
	get_window().content_scale_size = BASE_SIZE
	_setup_bindings()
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
	menu_language = config.get_value("menu", "language", menu_language)
	confirm_exit = config.get_value("menu", "confirm_exit", confirm_exit)
	menu_animation = config.get_value("menu", "animation", menu_animation)
	menu_brightness = clampi(config.get_value("menu", "brightness", menu_brightness), 50, 120)
	menu_scale = clampi(config.get_value("menu", "scale", menu_scale), 90, 110)
	for binding in BINDINGS:
		_apply_key(binding.Id, int(config.get_value("controls", binding.Id, binding.Key)))
	# Новые действия не перехватывают клавиши из старого файла настроек.
	if not config.has_section_key("controls", "build_catalog"):
		for binding in BINDINGS:
			if binding.Id != "build_catalog" and get_binding_key(binding.Id) == get_default_key("build_catalog"):
				_apply_key("build_catalog", 0)
	bindings_changed.emit()

func is_inventory_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("inventory")

func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("graphics", "fullscreen", is_fullscreen)
	config.set_value("graphics", "resolution", resolution)
	config.set_value("menu", "language", menu_language)
	config.set_value("menu", "confirm_exit", confirm_exit)
	config.set_value("menu", "animation", menu_animation)
	config.set_value("menu", "brightness", menu_brightness)
	config.set_value("menu", "scale", menu_scale)
	for binding in BINDINGS:
		config.set_value("controls", binding.Id, get_binding_key(binding.Id))
	config.save(settings_path)

# ---------- клавиши ----------

# Действия из BINDINGS должны существовать до первого нажатия: в project.godot их девять,
# остальные (поворот, цели, вкладки построек) заводятся здесь с клавишей по умолчанию
func _setup_bindings() -> void:
	for binding in BINDINGS:
		if not InputMap.has_action(binding.Id):
			InputMap.add_action(binding.Id)
		if InputMap.action_get_events(binding.Id).is_empty():
			_apply_key(binding.Id, binding.Key)

func _apply_key(action: String, keycode: int) -> void:
	InputMap.action_erase_events(action)
	if keycode == 0:
		return
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)

# Физическая клавиша действия; 0 — клавиша снята
func get_binding_key(action: String) -> int:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return event.physical_keycode
	return 0

func get_binding_text(action: String) -> String:
	var key: int = get_binding_key(action)
	return "-" if key == 0 else OS.get_keycode_string(key)

# Клавиша не может быть занята двумя действиями: у другого действия она снимается
func set_binding(action: String, keycode: int) -> void:
	for binding in BINDINGS:
		if binding.Id != action and get_binding_key(binding.Id) == keycode:
			_apply_key(binding.Id, 0)
	_apply_key(action, keycode)
	bindings_changed.emit()
	save_settings()

func get_default_key(action: String) -> int:
	for binding in BINDINGS:
		if binding.Id == action:
			return binding.Key
	return 0

func reset_binding(action: String) -> void:
	set_binding(action, get_default_key(action))

func reset_all_bindings() -> void:
	for binding in BINDINGS:
		_apply_key(binding.Id, binding.Key)
	bindings_changed.emit()
	save_settings()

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
