extends Control

# Esc, когда не открыто других окон: пауза, сохранение, настройки, новый мир, выход

@onready var seed_label: Label = get_node("%SeedLabel")
@onready var continue_button: Button = get_node("%ContinueButton")
@onready var save_button: Button = get_node("%SaveButton")
@onready var options_button: Button = get_node("%OptionsButton")
@onready var controls_button: Button = get_node("%ControlsButton")
@onready var new_world_button: Button = get_node("%NewWorldButton")
@onready var new_world_label: Label = get_node("%NewWorldLabel")
@onready var quit_button: Button = get_node("%QuitButton")
@onready var panel: Control = get_node("CenterContainer/Panel")
@onready var options_menu: Control = get_node("%OptionsMenu")
@onready var controls_menu: Control = get_node("%ControlsMenu")

# Новый мир стирает сохранение, поэтому просим нажать дважды
var is_new_world_armed: bool = false

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	continue_button.pressed.connect(close)
	save_button.pressed.connect(_on_save_pressed)
	options_button.pressed.connect(open_options)
	controls_button.pressed.connect(open_controls)
	options_menu.closed.connect(func() -> void: panel.visible = true)
	controls_menu.closed.connect(func() -> void: panel.visible = true)
	new_world_button.pressed.connect(_on_new_world_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	for button in [continue_button, save_button, options_button, controls_button, new_world_button, quit_button]:
		button.mouse_entered.connect(func() -> void: button.get_parent().self_modulate = Color(1.25, 1.25, 1.25))
		button.mouse_exited.connect(func() -> void: button.get_parent().self_modulate = Color.WHITE)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	# Esc в режиме строительства отменяет стройку, а не открывает меню
	if not visible and GameManager.buildings.build_item != "":
		return
	if controls_menu.visible:
		controls_menu.close()
	elif options_menu.visible:
		options_menu.close()
	elif visible:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()

func open() -> void:
	visible = true
	get_tree().paused = true
	is_new_world_armed = false
	new_world_label.text = "New World"
	seed_label.text = "World seed: %d" % GameManager.world.map_seed

func close() -> void:
	visible = false
	panel.visible = true
	options_menu.visible = false
	controls_menu.close()
	get_tree().paused = false

func open_options() -> void:
	panel.visible = false
	options_menu.open()

func open_controls() -> void:
	panel.visible = false
	controls_menu.open()

func _on_save_pressed() -> void:
	GameManager.save_manager.save_game()
	close()

func _on_new_world_pressed() -> void:
	if not is_new_world_armed:
		is_new_world_armed = true
		new_world_label.text = "Sure? Click again"
		return
	GameManager.save_manager.new_world()

func _on_quit_pressed() -> void:
	if GameManager.save_manager.is_autosave_enabled:
		GameManager.save_manager.save_game()
	get_tree().quit()
