extends MarginContainer

# Окно ядра сети: состояние сети — энергия ядра, склад, процессы

const REFRESH_TIME: float = 0.25

@onready var status_label: Label = get_node("%Status")

var core: NetworkCore = null
var refresh_timer: float = 0.0

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.network_panel = self
	EventBus.network_core_opened.connect(open)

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
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		_refresh_status()

func open(new_core: NetworkCore) -> void:
	core = new_core
	visible = true
	GameManager.crafting_menu.close()
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.list_panel.close()
	GameManager.disk_workbench_panel.close()
	GameManager.robot_arm_panel.close()
	_refresh_status()

func close() -> void:
	visible = false
	core = null

func _refresh_status() -> void:
	refresh_timer = 0.0
	var network_text: String = core.get_network_text()
	status_label.text = core.get_status_text() + ("\n" + network_text if network_text != "" else "")
