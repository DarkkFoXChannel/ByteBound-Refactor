extends MarginContainer

# Окно-список постройки. Постройка отдаёт содержимое сама:
# get_panel_title, get_panel_subtitle, get_panel_rows ([{Icon, Text, Action}]),
# on_panel_row_action(index), get_panel_footer ("" — без кнопки), on_panel_footer

const REFRESH_TIME: float = 0.25
const LABEL_SETTINGS: LabelSettings = preload("res://UI/Crafting/label_settings_White_24.tres")
const BUTTON_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Increase&Decrease_Block.png")

@onready var title_label: Label = get_node("%Title")
@onready var subtitle_label: Label = get_node("%Subtitle")
@onready var rows_list: VBoxContainer = get_node("%Rows")
@onready var empty_label: Label = get_node("%EmptyLabel")
@onready var footer_background: NinePatchRect = get_node("%FooterBackground")
@onready var footer_label: Label = get_node("%FooterLabel")
@onready var footer_button: Button = get_node("%FooterButton")

var building: Building = null
var shown_rows: Array[Dictionary] = []
var refresh_timer: float = 0.0

func _ready() -> void:
	visible = false
	GameManager.list_panel = self
	EventBus.list_panel_opened.connect(open)
	footer_button.pressed.connect(func() -> void: building.on_panel_footer())

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(building) or building.is_queued_for_deletion() or not GameManager.is_in_reach(building.global_position):
		close()
		return
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		_refresh()

func open(new_building: Building) -> void:
	building = new_building
	visible = true
	GameManager.crafting_menu.close()
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.network_panel.close()
	shown_rows.clear()
	_refresh()

func close() -> void:
	visible = false
	building = null

func _refresh() -> void:
	title_label.text = building.get_panel_title()
	subtitle_label.text = building.get_panel_subtitle()
	var footer: String = building.get_panel_footer()
	footer_background.visible = footer != ""
	footer_label.text = footer

	var rows: Array[Dictionary] = building.get_panel_rows()
	empty_label.visible = rows.is_empty()
	if _rows_text(rows) == _rows_text(shown_rows):
		return
	shown_rows = rows
	for child in rows_list.get_children():
		rows_list.remove_child(child)
		child.queue_free()
	for index in rows.size():
		rows_list.add_child(_make_row(rows[index], index))

func _rows_text(rows: Array[Dictionary]) -> String:
	var text: String = ""
	for row in rows:
		text += row["Text"] + "|"
	return text

func _make_row(row: Dictionary, index: int) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var icon: TextureRect = TextureRect.new()
	icon.texture = row["Icon"]
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	line.add_child(icon)
	var label: Label = Label.new()
	label.text = row["Text"]
	label.label_settings = LABEL_SETTINGS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(label)
	if row["Action"] != "":
		line.add_child(_make_button(row["Action"], func() -> void: building.on_panel_row_action(index)))
	return line

# Кнопка в стиле проекта: пиксельная подложка, надпись и прозрачная кнопка поверх
func _make_button(text: String, action: Callable) -> NinePatchRect:
	var background: NinePatchRect = NinePatchRect.new()
	background.texture = BUTTON_TEXTURE
	background.patch_margin_left = 4
	background.patch_margin_top = 4
	background.patch_margin_right = 4
	background.patch_margin_bottom = 4
	background.custom_minimum_size = Vector2(84, 28)
	background.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label: Label = Label.new()
	label.text = text
	label.label_settings = LABEL_SETTINGS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_top = -3
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(label)
	var button: Button = Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(action)
	button.mouse_entered.connect(func() -> void: background.self_modulate = Color(1.25, 1.25, 1.25))
	button.mouse_exited.connect(func() -> void: background.self_modulate = Color.WHITE)
	background.add_child(button)
	return background
