extends MarginContainer

# Настройки из меню паузы. Пока только графика: режим окна и разрешение.
# Применяются сразу и сохраняются в user://settings.cfg

signal closed

@onready var display_value: Label = get_node("%DisplayValue")
@onready var resolution_row: HBoxContainer = get_node("%ResolutionRow")
@onready var resolution_value: Label = get_node("%ResolutionValue")
@onready var resolution_prev: Button = get_node("%ResolutionPrev")
@onready var resolution_next: Button = get_node("%ResolutionNext")
@onready var hint_label: Label = get_node("%Hint")

func _ready() -> void:
	visible = false
	var display_prev: Button = get_node("%DisplayPrev")
	var display_next: Button = get_node("%DisplayNext")
	var back_button: Button = get_node("%BackButton")
	display_prev.pressed.connect(_toggle_fullscreen)
	display_next.pressed.connect(_toggle_fullscreen)
	resolution_prev.pressed.connect(_change_resolution.bind(-1))
	resolution_next.pressed.connect(_change_resolution.bind(1))
	back_button.pressed.connect(close)
	for button: Button in [display_prev, display_next, resolution_prev, resolution_next, back_button]:
		button.mouse_entered.connect(func() -> void: button.get_parent().self_modulate = Color(1.25, 1.25, 1.25))
		button.mouse_exited.connect(func() -> void: button.get_parent().self_modulate = Color.WHITE)

func open() -> void:
	visible = true
	_refresh()

func close() -> void:
	visible = false
	closed.emit()

func _toggle_fullscreen() -> void:
	GameManager.settings.set_fullscreen(not GameManager.settings.is_fullscreen)
	_refresh()

func _change_resolution(step: int) -> void:
	var resolutions: Array[Vector2i] = GameManager.settings.get_resolutions()
	var index: int = resolutions.find(GameManager.settings.resolution)
	GameManager.settings.set_resolution(resolutions[wrapi(index + step, 0, resolutions.size())])
	_refresh()

func _refresh() -> void:
	var settings: Node = GameManager.settings
	display_value.text = "Fullscreen" if settings.is_fullscreen else "Windowed"
	# В полноэкранном режиме разрешение равно монитору, выбирать нечего
	var shown: Vector2i = settings.get_screen_size() if settings.is_fullscreen else settings.resolution
	resolution_value.text = "%d x %d" % [shown.x, shown.y]
	resolution_row.modulate.a = 0.45 if settings.is_fullscreen else 1.0
	resolution_prev.disabled = settings.is_fullscreen
	resolution_next.disabled = settings.is_fullscreen
	hint_label.text = "Fullscreen uses the monitor resolution" if settings.is_fullscreen else "Interface scale is the same at any size"
