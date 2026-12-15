extends PanelContainer

const UI = preload("res://UI/MainMenu/menu_ui.gd")

# Настройки из меню паузы. Пока только графика: режим окна и разрешение.
# Применяются сразу и сохраняются в user://settings.cfg

signal closed

@onready var display_value: Label = get_node("%DisplayValue")
@onready var resolution_row: HBoxContainer = get_node("%ResolutionRow")
@onready var resolution_value: Label = get_node("%ResolutionValue")
@onready var resolution_prev: Button = get_node("%ResolutionPrev")
@onready var resolution_next: Button = get_node("%ResolutionNext")
@onready var hint_label: Label = get_node("%Hint")

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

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
	var frame: StyleBoxFlat = UI.box(Color("19243d"), UI.EDGE, 5)
	frame.set_content_margin_all(24)
	add_theme_stylebox_override("panel", frame)
	for label: Label in [$Rows/Title, $Rows/DisplayRow/Name, $Rows/ResolutionRow/Name, display_value, resolution_value, hint_label]:
		label.add_theme_font_override("font", UI.FONT)
		label.add_theme_font_size_override("font_size", 16)
	$Rows/Title.add_theme_font_size_override("font_size", 24)
	$Rows/Title.text = _t("Графика", "Graphics")
	$Rows/DisplayRow/Name.text = _t("Режим экрана", "Display")
	$Rows/ResolutionRow/Name.text = _t("Разрешение", "Resolution")
	hint_label.modulate = UI.MUTED
	hint_label.add_theme_font_size_override("font_size", 14)
	back_button.text = _t("Назад", "Back")
	UI.style_button(back_button)
	for button: Button in [display_prev, display_next, resolution_prev, resolution_next]:
		UI.style_button(button)
		button.size_flags_horizontal = SIZE_SHRINK_CENTER
		button.custom_minimum_size = Vector2(46, 44)

func open() -> void:
	visible = true
	_refresh()
	get_node("%DisplayPrev").grab_focus()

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
	display_value.text = _t("Полный экран", "Fullscreen") if settings.is_fullscreen else _t("Оконный", "Windowed")
	# В полноэкранном режиме разрешение равно монитору, выбирать нечего
	var shown: Vector2i = settings.get_screen_size() if settings.is_fullscreen else settings.resolution
	resolution_value.text = "%d x %d" % [shown.x, shown.y]
	resolution_row.modulate.a = 0.45 if settings.is_fullscreen else 1.0
	resolution_prev.disabled = settings.is_fullscreen
	resolution_next.disabled = settings.is_fullscreen
	hint_label.text = _t("Используется разрешение монитора", "Fullscreen uses the monitor resolution") if settings.is_fullscreen else _t("Размер интерфейса сохраняется", "Interface scale is the same at any size")
