extends MarginContainer

# Окно ядра сети: имя сети и её состояние. Имя видно в подсказках подключённых построек

const REFRESH_TIME: float = 0.25

@onready var name_edit: LineEdit = get_node("%NameEdit")
@onready var status_label: Label = get_node("%Status")

var core: NetworkCore = null
var refresh_timer: float = 0.0

func _ready() -> void:
	visible = false
	GameManager.network_panel = self
	EventBus.network_core_opened.connect(open)
	name_edit.text_submitted.connect(func(_text: String) -> void: name_edit.release_focus())
	name_edit.focus_exited.connect(_apply_name)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	# Клик мимо поля заканчивает ввод имени
	elif event is InputEventMouseButton and event.pressed and name_edit.has_focus() and not name_edit.get_global_rect().has_point(get_global_mouse_position()):
		name_edit.release_focus()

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
	name_edit.text = core.network_name
	_refresh_status()

func close() -> void:
	name_edit.release_focus()
	visible = false
	core = null

func _apply_name() -> void:
	if not is_instance_valid(core):
		return
	var new_name: String = name_edit.text.strip_edges()
	if new_name == "":
		name_edit.text = core.network_name
		return
	core.network_name = new_name
	if core.data_network:
		core.data_network.set_network_name(new_name)
	name_edit.text = new_name

func _refresh_status() -> void:
	refresh_timer = 0.0
	var network_text: String = core.get_network_text(false)
	status_label.text = core.get_status_text() + ("\n" + network_text if network_text != "" else "")
