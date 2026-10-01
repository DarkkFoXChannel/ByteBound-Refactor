extends MarginContainer

# Улучшения машины рядом с её меню: установить (+) и снять (-) деталь,
# а с Servo — настроить стороны. Деталь берётся из инвентаря, потом из сети

const REFRESH_TIME: float = 0.25
const LABEL_SETTINGS: LabelSettings = preload("res://UI/Crafting/label_settings_White_24.tres")
const MINUS_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Decrease_Block.png")
const PLUS_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Increase_Block.png")
const SIDE_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_UI_Block.png")
const SIDE_TEXTS: Array[String] = ["-", "In", "Out"]
const SIDE_OFF_COLOR: Color = Color(0.55, 0.55, 0.6)
# Клетки креста 3x3: сторона или центр (иконка машины)
const GRID_CELLS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i.UP, Vector2i(1, -1),
	Vector2i.LEFT, Vector2i.ZERO, Vector2i.RIGHT,
	Vector2i(-1, 1), Vector2i.DOWN, Vector2i(1, 1),
]

@onready var rows_list: VBoxContainer = get_node("%Rows")
@onready var sides_box: VBoxContainer = get_node("%SidesBox")
@onready var sides_grid: GridContainer = get_node("%SidesGrid")
@onready var input_mode_label: Label = get_node("%InputModeLabel")
@onready var input_mode_button: Button = get_node("%InputModeButton")
@onready var sides_hint: Label = get_node("%SidesHint")

var machine: Machine = null
var refresh_timer: float = 0.0
# Что сейчас нарисовано: перестраиваем строки, только когда что-то поменялось
var shown_state: Array = []
var side_labels: Dictionary[Vector2i, Label] = {}
var side_backgrounds: Dictionary[Vector2i, NinePatchRect] = {}

func _ready() -> void:
	visible = false
	input_mode_button.pressed.connect(_on_input_mode_pressed)
	_connect_hover(input_mode_button)
	_build_sides_grid()

func open(new_machine: Machine) -> void:
	machine = new_machine
	visible = machine != null and not Database.get_upgrades_for(machine.item_name).is_empty()
	shown_state = []
	_refresh()

func close() -> void:
	machine = null
	visible = false

func _process(delta: float) -> void:
	if not visible or not is_instance_valid(machine):
		return
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		_refresh()

func _get_network() -> DataNetwork:
	return GameManager.crafting_menu.network

func _get_available(upgrade: String) -> int:
	var amount: int = GameManager.player.inventory.get_amount(upgrade)
	if _get_network():
		amount += _get_network().get_amount(upgrade)
	return amount

func _refresh() -> void:
	if machine == null:
		return
	var upgrades: Array[String] = Database.get_upgrades_for(machine.item_name)
	var state: Array = [machine.upgrades.duplicate()]
	for upgrade in upgrades:
		state.append(_get_available(upgrade) > 0)
	if state != shown_state:
		shown_state = state
		for child in rows_list.get_children():
			rows_list.remove_child(child)
			child.queue_free()
		for upgrade in upgrades:
			rows_list.add_child(_make_row(upgrade))
	sides_box.visible = machine.has_sides()
	if machine.has_sides():
		_refresh_sides()

func _make_row(upgrade: String) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	var icon: TextureRect = TextureRect.new()
	icon.texture = Database.get_item_icon(upgrade)
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	line.add_child(icon)
	var label: Label = Label.new()
	label.text = "%s  %d/%d" % [upgrade, machine.get_upgrade_level(upgrade), Database.upgrades[upgrade]["Max"]]
	label.label_settings = LABEL_SETTINGS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(label)
	var can_remove: bool = machine.get_upgrade_level(upgrade) > 0
	var can_add: bool = machine.can_install(upgrade) and _get_available(upgrade) > 0
	line.add_child(_make_button(MINUS_TEXTURE, can_remove, _remove.bind(upgrade)))
	line.add_child(_make_button(PLUS_TEXTURE, can_add, _install.bind(upgrade)))
	return line

func _make_button(texture: Texture2D, is_enabled: bool, action: Callable) -> NinePatchRect:
	var background: NinePatchRect = NinePatchRect.new()
	background.texture = texture
	background.patch_margin_left = 4
	background.patch_margin_top = 4
	background.patch_margin_right = 4
	background.patch_margin_bottom = 4
	background.custom_minimum_size = Vector2(28, 28)
	background.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	background.modulate.a = 1.0 if is_enabled else 0.35
	var button: Button = Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not is_enabled
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(action)
	_connect_hover(button)
	background.add_child(button)
	return background

func _connect_hover(button: Button) -> void:
	button.mouse_entered.connect(func() -> void: button.get_parent().self_modulate = Color(1.25, 1.25, 1.25))
	button.mouse_exited.connect(func() -> void: button.get_parent().self_modulate = Color.WHITE)

func _install(upgrade: String) -> void:
	if not machine.can_install(upgrade):
		return
	if GameManager.player.inventory.get_amount(upgrade) > 0:
		EventBus.remove_item_from_inventory.emit(upgrade, 1)
	elif _get_network() == null or _get_network().take(upgrade, 1) < 1:
		return
	machine.install_upgrade(upgrade)
	GameManager.show_text("%s installed" % upgrade, machine.global_position, GameManager.TEXT_GOOD)
	_refresh()

func _remove(upgrade: String) -> void:
	if machine.get_upgrade_level(upgrade) <= 0:
		return
	if GameManager.player.inventory.get_free_space(upgrade) < 1:
		GameManager.show_text("Inventory full", machine.global_position, GameManager.TEXT_BAD)
		return
	machine.remove_upgrade(upgrade)
	EventBus.add_item_to_inventory.emit(upgrade, 1)
	GameManager.show_text("+1 %s" % upgrade, machine.global_position)
	_refresh()

# ---------- стороны ----------

func _build_sides_grid() -> void:
	for grid_cell in GRID_CELLS:
		if grid_cell == Vector2i.ZERO:
			var machine_icon: TextureRect = TextureRect.new()
			machine_icon.name = "MachineIcon"
			machine_icon.custom_minimum_size = Vector2(56, 32)
			machine_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			machine_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sides_grid.add_child(machine_icon)
		elif grid_cell in Machine.SIDE_DIRECTIONS:
			var background: NinePatchRect = _make_button(SIDE_TEXTURE, true, _on_side_pressed.bind(grid_cell))
			background.custom_minimum_size = Vector2(56, 28)
			var label: Label = Label.new()
			label.label_settings = LABEL_SETTINGS
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			label.offset_top = -3
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			background.add_child(label)
			background.move_child(label, 0)
			side_labels[grid_cell] = label
			side_backgrounds[grid_cell] = background
			sides_grid.add_child(background)
		else:
			var spacer: Control = Control.new()
			spacer.custom_minimum_size = Vector2(56, 28)
			sides_grid.add_child(spacer)

func _refresh_sides() -> void:
	(sides_grid.get_node("MachineIcon") as TextureRect).texture = Database.get_item_icon(machine.item_name)
	for direction in side_labels:
		var mode: int = machine.sides.get(direction, Machine.SIDE_OFF)
		side_labels[direction].text = SIDE_TEXTS[mode]
		var colors: Array[Color] = [SIDE_OFF_COLOR, Machine.SIDE_INPUT_COLOR, Machine.SIDE_OUTPUT_COLOR]
		side_labels[direction].modulate = colors[mode]
	input_mode_label.text = "Input: smallest first" if machine.input_mode == Machine.INPUT_SMALLEST_FIRST else "Input: one by one"
	# Без авторецепта машина не знает, какое сырьё брать со сторон
	if machine.has_side(Machine.SIDE_INPUT) and machine.auto_recipe == "" and machine.station != "":
		sides_hint.text = "Pick an Auto recipe: it tells what to take from the input sides"
	else:
		sides_hint.text = "Click a side: in, out, off"

func _on_side_pressed(direction: Vector2i) -> void:
	machine.cycle_side(direction)
	_refresh_sides()

func _on_input_mode_pressed() -> void:
	machine.input_mode = Machine.INPUT_ROUND_ROBIN if machine.input_mode == Machine.INPUT_SMALLEST_FIRST else Machine.INPUT_SMALLEST_FIRST
	_refresh_sides()
