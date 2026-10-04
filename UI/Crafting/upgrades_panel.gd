extends MarginContainer

# Улучшения машины рядом с её меню: установить (+) и снять (-) деталь.
# Деталь берётся из инвентаря, потом из сети

const REFRESH_TIME: float = 0.25
const LABEL_SETTINGS: LabelSettings = preload("res://UI/Theme/text.tres")
const MINUS_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Decrease_Block.png")
const PLUS_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Increase_Block.png")

@onready var rows_list: VBoxContainer = get_node("%Rows")

var machine: Machine = null
var refresh_timer: float = 0.0
# Что сейчас нарисовано: перестраиваем строки, только когда что-то поменялось
var shown_state: Array = []

func _ready() -> void:
	visible = false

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
