extends MarginContainer

const Frame = preload("res://UI/Theme/building_window.gd")
const PowerMeter = preload("res://UI/StationWindow/power_meter.gd")
const REFRESH_TIME := 0.25

var header: HBoxContainer
var meter := PowerMeter.new()
var amount_edit: LineEdit
var limit_label: Label
var source_label: Label
var target_label: Label
var held: TextureRect
var arm: RobotArm = null
var refresh_timer: float = 0.0

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.robot_arm_panel = self
	EventBus.robot_arm_opened.connect(open)
	var body := Frame.column(self, 358)
	header = Frame.header(body, "", close)
	var route := HBoxContainer.new()
	route.add_theme_constant_override("separation", 6)
	body.add_child(route)
	source_label = _endpoint(route)
	source_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	held = TextureRect.new()
	held.custom_minimum_size = Vector2(18, 18)
	held.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	route.add_child(held)
	var arrow := UiStyle.make_pixel_icon(route, [".....X..", "......X.", "XXXXXXXX", "......X.", ".....X.."], Vector2.ZERO, UiStyle.ORANGE, 2)
	arrow.custom_minimum_size = arrow.size
	arrow.size_flags_vertical = SIZE_SHRINK_CENTER
	target_label = _endpoint(route)
	var panel := PanelContainer.new()
	var style := UiStyle.soft_style(Frame.SECTION, 2)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	body.add_child(panel)
	var settings := HBoxContainer.new()
	settings.add_theme_constant_override("separation", 14)
	panel.add_child(settings)
	settings.add_child(meter)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = SIZE_EXPAND_FILL
	settings.add_child(controls)
	limit_label = UiStyle.make_label(controls, "", Vector2.ZERO, UiStyle.LIGHT)
	limit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	controls.add_child(row)
	for step: int in [-10, -1, 1, 10]:
		if step == 1:
			amount_edit = UiStyle.make_search_field(row, Rect2(), "")
			amount_edit.name = "AmountEdit"
			amount_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
			amount_edit.select_all_on_focus = true
			amount_edit.size_flags_horizontal = SIZE_EXPAND_FILL
			amount_edit.add_theme_font_size_override("font_size", 14)
		var btn := Frame.button(row, Vector2(44, 30), _change.bind(step))
		Frame.caption(btn, "%+d" % step)
	amount_edit.text_submitted.connect(func(_text: String) -> void: amount_edit.release_focus())
	amount_edit.focus_exited.connect(_apply_text)

func _endpoint(row: Control) -> Label:
	var label := UiStyle.make_label(row, "", Vector2.ZERO)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	# Клик мимо поля заканчивает ввод числа
	elif event is InputEventMouseButton and event.pressed and amount_edit.has_focus() and not amount_edit.get_global_rect().has_point(event.position):
		amount_edit.release_focus()

func _process(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(arm) or arm.is_queued_for_deletion() or not GameManager.is_in_reach(arm.global_position):
		close()
		return
	meter.update_tip()
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		_refresh()

func open(new_arm: RobotArm) -> void:
	amount_edit.release_focus()
	arm = new_arm
	Frame.set_title(header, arm.item_name)
	limit_label.text = GameManager.settings.menu_text("Лимит в цели", "Target limit")
	visible = true
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.network_panel.close()
	GameManager.disk_workbench_panel.close()
	_refresh()

func close() -> void:
	amount_edit.release_focus()
	visible = false
	arm = null

func _change(amount: int) -> void:
	arm.set_keep_amount(arm.keep_amount + amount)
	_refresh()

func _apply_text() -> void:
	if not is_instance_valid(arm):
		return
	var text: String = amount_edit.text.strip_edges()
	if text.is_valid_int():
		var digits := text.trim_prefix("+").lstrip("0")
		arm.set_keep_amount(0 if text.begins_with("-") else RobotArm.MAX_KEEP if digits.length() > str(RobotArm.MAX_KEEP).length() else text.to_int())
	_refresh()

func _refresh() -> void:
	refresh_timer = 0.0
	if not amount_edit.has_focus():
		amount_edit.text = str(arm.keep_amount)
	amount_edit.tooltip_text = GameManager.settings.menu_text("Без ограничения", "Unlimited") if arm.keep_amount == 0 else ""
	var source := arm._get_source()
	var front := arm._get_front()
	var empty: String = GameManager.settings.menu_text("Пусто", "Empty")
	source_label.text = UiStyle.item_title(source.item_name) if source else empty
	target_label.text = UiStyle.item_title(front.item_name) if front else empty
	var blocked := front != null and arm._get_target() == null
	target_label.label_settings.font_color = UiStyle.ORANGE if blocked else UiStyle.WHITE
	target_label.mouse_filter = MOUSE_FILTER_STOP
	target_label.tooltip_text = GameManager.settings.menu_text("Не принимает предметы", "Cannot receive items") if blocked else ""
	held.visible = arm.held != ""
	held.texture = Database.get_item_icon(arm.held) if held.visible else null
	held.tooltip_text = UiStyle.item_title(arm.held)
	meter.refresh(arm)
