extends MarginContainer

# Окно руки: Keep amount — сколько штук предмета рука держит в цели (0 — без ограничения),
# и откуда куда она переносит

const REFRESH_TIME: float = 0.25
const STEP_BUTTON_SIZE: Vector2 = Vector2(44, 28)

@onready var amount_row: HBoxContainer = get_node("%AmountRow")
@onready var amount_edit: LineEdit = get_node("%AmountEdit")
@onready var status_label: Label = get_node("%Status")

var arm: RobotArm = null
var refresh_timer: float = 0.0

func _ready() -> void:
	# Окно: пока оно открыто, мир позади приглушается (UI/WindowDim)
	add_to_group("ui_windows")
	visible = false
	GameManager.robot_arm_panel = self
	EventBus.robot_arm_opened.connect(open)
	amount_row.add_child(PixelButton.make("-10", _change.bind(-10), STEP_BUTTON_SIZE))
	amount_row.move_child(amount_row.get_child(-1), 0)
	amount_row.add_child(PixelButton.make("-1", _change.bind(-1), STEP_BUTTON_SIZE))
	amount_row.move_child(amount_row.get_child(-1), 1)
	amount_row.add_child(PixelButton.make("+1", _change.bind(1), STEP_BUTTON_SIZE))
	amount_row.add_child(PixelButton.make("+10", _change.bind(10), STEP_BUTTON_SIZE))
	amount_edit.text_submitted.connect(func(_text: String) -> void: amount_edit.release_focus())
	amount_edit.focus_exited.connect(_apply_text)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	# Клик мимо поля заканчивает ввод числа
	elif event is InputEventMouseButton and event.pressed and amount_edit.has_focus() and not amount_edit.get_global_rect().has_point(get_global_mouse_position()):
		amount_edit.release_focus()

func _process(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(arm) or arm.is_queued_for_deletion() or not GameManager.is_in_reach(arm.global_position):
		close()
		return
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		_refresh()

func open(new_arm: RobotArm) -> void:
	arm = new_arm
	visible = true
	GameManager.crafting_menu.close()
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.list_panel.close()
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
		arm.set_keep_amount(text.to_int())
	_refresh()

func _refresh() -> void:
	refresh_timer = 0.0
	if not amount_edit.has_focus():
		amount_edit.text = str(arm.keep_amount)
	var lines: PackedStringArray = []
	for line in arm.get_status_text().split("\n"):
		if not line.begins_with("Keep amount"):
			lines.append(line)
	status_label.text = "\n".join(lines)
