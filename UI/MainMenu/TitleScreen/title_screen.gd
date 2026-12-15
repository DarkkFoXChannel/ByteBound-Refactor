extends Control

signal play_requested
signal settings_requested
signal quit_requested

@onready var actions: VBoxContainer = $Actions

func _ready() -> void:
	$Actions/Play.pressed.connect(play_requested.emit)
	$Actions/Settings.pressed.connect(settings_requested.emit)
	$Actions/Quit.pressed.connect(quit_requested.emit)
	play_requested.connect($Screens.open_play)
	settings_requested.connect($Screens.open_settings)
	quit_requested.connect($Screens.confirm_quit)
	$Actions/Play.grab_focus()

# Enter, пробел и Tab обрабатывает BaseButton. Стрелки и W/S ходят по кругу.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed:
		return
	var current: Control = get_viewport().gui_get_focus_owner()
	if GameManager.switching_scene:
		get_viewport().set_input_as_handled()
		return
	if current == null or current.get_parent() not in [actions, $Screens.play_actions]:
		return
	var step: int
	if event.keycode in [KEY_UP, KEY_LEFT, KEY_W] or event.physical_keycode == KEY_W:
		step = -1
	elif event.keycode in [KEY_DOWN, KEY_RIGHT, KEY_S] or event.physical_keycode == KEY_S:
		step = 1
	else:
		return
	var stack: Node = current.get_parent()
	var index: int = posmod(current.get_index() + step, stack.get_child_count())
	var next: Control = stack.get_child(index) as Control
	next.grab_focus()
	get_viewport().set_input_as_handled()
