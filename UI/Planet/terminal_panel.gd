extends Control

const Frame = preload("res://UI/Theme/building_window.gd")
var terminal
var is_open := false
var window: Panel
var signature := ""

func _ready() -> void:
	add_to_group("planet_panel")
	add_to_group("ui_windows")
	add_to_group("modal_ui_windows")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close()

func open(source: Building) -> void:
	for key in ["storage_panel", "station_window", "beacon_panel", "robot_arm_panel", "network_panel", "disk_workbench_panel", "network_io_panel"]:
		GameManager.get(key).close()
	terminal = source
	visible = true
	is_open = true
	signature = ""
	_process(0.0)

func close() -> void:
	visible = false
	is_open = false
	terminal = null

func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(terminal) or not GameManager.is_in_reach(terminal.global_position):
		close()
		return
	var state := str(terminal.paid, terminal.selected, terminal.output, ceili(terminal.remaining), terminal.flights, terminal.automatic_streak, terminal.automatic_trip, GameManager.player.inventory.inventory_list, GameManager.settings.menu_language)
	if signature != state:
		signature = state
		_render()
	window.position = ((size - window.size) / 2).floor()

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func _button(rect: Rect2, caption: String, action: Callable, color := UiStyle.WHITE, disabled := false) -> void:
	var button := Button.new()
	button.position = rect.position
	button.size = rect.size
	button.disabled = disabled
	button.focus_mode = FOCUS_NONE
	button.add_theme_stylebox_override("normal", UiStyle.soft_style(UiStyle.NAVY_3, 3, color, 1 if color == UiStyle.ORANGE else 0))
	button.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.SOFT_SLOT, 2, UiStyle.ORANGE, 1))
	button.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.DIVIDER, 3, UiStyle.WHITE, 1))
	button.add_theme_stylebox_override("disabled", UiStyle.soft_style(Frame.SECTION, 3))
	window.add_child(button)
	var label := UiStyle.make_label(button, caption, Vector2.ZERO, UiStyle.STEEL if disabled else color, &"Action")
	label.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	button.pressed.connect(action)

func _render() -> void:
	if window:
		window.hide()
		window.queue_free()
	window = UiStyle.make_window(self, Rect2(0, 0, 504, 288))
	window.add_theme_stylebox_override("panel", UiStyle.window_style(Frame.FACE))
	var header := Frame.header(window, terminal.item_name, close)
	header.position = Vector2(18, 12)
	header.size = Vector2(468, 24)
	var index: int = terminal.selected
	for i in 3:
		var caption: String = terminal.title(i)
		if i < 2:
			caption += " %d%%" % terminal.progress(i)
		else:
			caption += " ×%d" % terminal.YIELD_COUNT
		var tint := UiStyle.ORANGE if i == index else UiStyle.GREEN if terminal.complete(i) else UiStyle.WHITE
		_button(Rect2(18+i*157,46,152,36), caption, terminal.choose.bind(i), tint, i == 2 and not terminal.online())
	var info := _t("Для запуска нужны оба отсека", "Both bays required for launch")
	if terminal.online():
		info = _t("%d с  /  Рейсов %d  /  Авто подряд %d", "%d s  /  Trips %d  /  Auto streak %d") % [terminal.DURATION, terminal.flights, terminal.automatic_streak]
		if index == 2 and not terminal.automatic_trip:
			info += _t("  /  Ручной рейс", "  /  Manual trip")
	UiStyle.make_label(window, info, Vector2(20,94), UiStyle.LIGHT)
	var row := 0
	for part: String in terminal.COSTS[index]:
		var y := 122 + row * 39
		var goal: int = terminal.COSTS[index][part]
		var current: int = terminal.get_stock(part)
		var count := mini(terminal.get_insert_space(part), GameManager.player.inventory.get_amount(part))
		UiStyle.make_slot(window, Rect2(18,y,31,31))
		UiStyle.make_icon(window, part, Rect2(22,y+4,23,23))
		UiStyle.make_label(window, UiStyle.item_title(part), Vector2(60,y+7))
		UiStyle.make_label(window, "%d / %d" % [current, goal], Vector2(232,y+7), UiStyle.GREEN if current == goal else UiStyle.WHITE)
		UiStyle.make_divider(window, Rect2(59,y+28,241,2))
		UiStyle.make_divider(window, Rect2(59,y+28,floori(241.0*current/goal),2)).color = UiStyle.GREEN
		_button(Rect2(325,y,160,32), _t("Внести ", "Deliver ") + str(count) if current < goal else _t("Сдано", "Delivered"), terminal.deposit.bind(part), UiStyle.ORANGE, count == 0)
		row += 1
	if index == 2:
		UiStyle.make_icon(window, "Processor", Rect2(20,242,26,26))
		var state: String = terminal.get_info()
		if terminal.output:
			state = UiStyle.item_title("Processor") + " × %d" % terminal.output
		elif terminal.remaining > 0:
			state = terminal.title(index) + "  %d" % ceili(terminal.remaining) + _t(" с", " s")
		UiStyle.make_label(window, state, Vector2(60,247), UiStyle.GREEN)
		_button(Rect2(325,239,160,32), _t("Забрать", "Collect"), terminal.collect, UiStyle.GREEN, terminal.output == 0)
