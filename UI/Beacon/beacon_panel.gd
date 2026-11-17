extends MarginContainer

# Настройка маяка: иконка, цвет и стрелка у края экрана. Меняется сразу

const NORMAL_COLOR: Color = Color(0.19, 0.19, 0.2, 0.6)
const HOVER_COLOR: Color = Color(0.32, 0.32, 0.34, 0.7)
const SELECTED_BORDER: Color = Color(0.95, 0.95, 0.95, 1)

@onready var icons_grid: GridContainer = get_node("%Icons")
@onready var colors_grid: GridContainer = get_node("%Colors")
@onready var arrow_button: Button = get_node("%ArrowButton")
@onready var arrow_label: Label = get_node("%ArrowLabel")

var beacon: Beacon = null
var icon_buttons: Array[Button] = []
var color_buttons: Array[Button] = []

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.beacon_panel = self
	EventBus.beacon_opened.connect(open)
	arrow_button.pressed.connect(_on_arrow_pressed)
	arrow_button.mouse_entered.connect(func() -> void: arrow_button.get_parent().self_modulate = Color(1.25, 1.25, 1.25))
	arrow_button.mouse_exited.connect(func() -> void: arrow_button.get_parent().self_modulate = Color.WHITE)

	var icon_group: ButtonGroup = ButtonGroup.new()
	for n in Beacon.ICON_COUNT:
		var icon: TextureRect = TextureRect.new()
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = Beacon.ICONS
		atlas.region = Beacon.get_icon_region(n)
		icon.texture = atlas
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var button: Button = _make_choice_button(icon_group, icon)
		button.pressed.connect(_on_icon_pressed.bind(n))
		icons_grid.add_child(button)
		icon_buttons.append(button)

	var color_group: ButtonGroup = ButtonGroup.new()
	for n in Beacon.COLORS.size():
		var swatch: ColorRect = ColorRect.new()
		swatch.color = Beacon.COLORS[n]
		var button: Button = _make_choice_button(color_group, swatch)
		button.pressed.connect(_on_color_pressed.bind(n))
		colors_grid.add_child(button)
		color_buttons.append(button)

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if visible and (not is_instance_valid(beacon) or beacon.is_queued_for_deletion() or not GameManager.is_in_reach(beacon.global_position)):
		close()

func open(new_beacon: Beacon) -> void:
	beacon = new_beacon
	visible = true
	GameManager.crafting_menu.close()
	GameManager.storage_panel.close()
	GameManager.list_panel.close()
	GameManager.network_panel.close()
	GameManager.robot_arm_panel.close()
	GameManager.disk_workbench_panel.close()
	_refresh()

func close() -> void:
	visible = false
	beacon = null

func _refresh() -> void:
	for n in icon_buttons.size():
		icon_buttons[n].set_pressed_no_signal(n == beacon.icon_index)
		icon_buttons[n].get_child(0).modulate = beacon.get_color()
	for n in color_buttons.size():
		color_buttons[n].set_pressed_no_signal(n == beacon.color_index)
	arrow_label.text = "Edge arrow: ON" if beacon.show_arrow else "Edge arrow: OFF"

func _on_icon_pressed(index: int) -> void:
	beacon.set_marker(index, beacon.color_index, beacon.show_arrow)
	_refresh()

func _on_color_pressed(index: int) -> void:
	beacon.set_marker(beacon.icon_index, index, beacon.show_arrow)
	_refresh()

func _on_arrow_pressed() -> void:
	beacon.set_marker(beacon.icon_index, beacon.color_index, not beacon.show_arrow)
	_refresh()

# Квадратная кнопка выбора, внутри — иконка или образец цвета
func _make_choice_button(group: ButtonGroup, content: Control) -> Button:
	var button: Button = Button.new()
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(36, 36)
	button.add_theme_stylebox_override("normal", _make_style(NORMAL_COLOR, false))
	button.add_theme_stylebox_override("hover", _make_style(HOVER_COLOR, false))
	button.add_theme_stylebox_override("pressed", _make_style(NORMAL_COLOR, true))
	button.add_theme_stylebox_override("hover_pressed", _make_style(HOVER_COLOR, true))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	button.add_child(content)
	UiJuice.attach(button)
	return button

func _make_style(color: Color, is_selected: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	if is_selected:
		style.set_border_width_all(2)
		style.border_color = SELECTED_BORDER
	return style
