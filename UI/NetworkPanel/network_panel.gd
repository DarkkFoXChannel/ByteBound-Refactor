extends MarginContainer

# Окно ядра сети: состояние сети — энергия ядра, склад, процессы

const REFRESH_TIME: float = 0.25

const Frame = preload("res://UI/Theme/building_window.gd")
const PowerMeter = preload("res://UI/StationWindow/power_meter.gd")
var header: HBoxContainer
var meter := PowerMeter.new()
var status_label: Label

var core: NetworkCore = null
var refresh_timer: float = 0.0

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.network_panel = self
	EventBus.network_core_opened.connect(open)
	var body := Frame.column(self, 348)
	header = Frame.header(body, "", close)
	var panel := PanelContainer.new()
	var style := UiStyle.soft_style(Frame.SECTION, 2)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	body.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	row.add_child(meter)
	status_label = UiStyle.make_label(row, "", Vector2.ZERO)
	status_label.add_theme_constant_override("line_spacing", 5)

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(core) or core.is_queued_for_deletion() or not GameManager.is_in_reach(core.global_position):
		close()
		return
	meter.update_tip()
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		_refresh_status()

func open(new_core: NetworkCore) -> void:
	core = new_core
	Frame.set_title(header, core.item_name)
	visible = true
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.disk_workbench_panel.close()
	GameManager.robot_arm_panel.close()
	_refresh_status()

func close() -> void:
	visible = false
	core = null

func _refresh_status() -> void:
	refresh_timer = 0.0
	meter.refresh(core)
	var settings := GameManager.settings
	var lines := PackedStringArray()
	if core.network:
		var energy := core.network.get_summary()
		lines.append(settings.menu_text(energy.replace("Energy", "Энергия").replace("Batteries", "Заряд").replace(" W", " Вт"), energy))
	var data := core.data_network
	lines.append(settings.menu_text("Склад: ", "Storage: ") + Frame.network_storage(data))
	if data:
		lines.append(settings.menu_text("Процессы: ", "Processes: ") + "%d / %d" % [data.processes_used, data.processes_total])
	status_label.text = "\n".join(lines)
