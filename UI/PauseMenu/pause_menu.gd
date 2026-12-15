extends Control

const UI = preload("res://UI/MainMenu/menu_ui.gd")

# Из открытого мира в меню возвращаемся только после успешного сохранения.

@onready var seed_label: Label = get_node("%SeedLabel")
@onready var continue_button: Button = get_node("%ContinueButton")
@onready var save_button: Button = get_node("%SaveButton")
@onready var options_button: Button = get_node("%OptionsBackground")
@onready var controls_button: Button = get_node("%ControlsButton")
@onready var main_menu_button: Button = get_node("%MainMenuButton")
@onready var quit_button: Button = get_node("%QuitButton")
@onready var panel: Control = get_node("CenterContainer/Panel")
@onready var options_menu: Control = get_node("%OptionsMenu")
@onready var controls_menu: Control = get_node("%ControlsMenu")

var _confirmation: Control

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	continue_button.pressed.connect(close)
	save_button.pressed.connect(_on_save_pressed)
	options_button.pressed.connect(open_options)
	controls_button.pressed.connect(open_controls)
	options_menu.closed.connect(_show_panel.bind(options_button))
	controls_menu.closed.connect(_show_panel.bind(controls_button))
	main_menu_button.pressed.connect(_return_to_title)
	GameManager.scene_change_failed.connect(_return_failed)
	quit_button.pressed.connect(_on_quit_pressed)
	panel.add_theme_stylebox_override("panel", UI.box(Color("19243d"), UI.EDGE, 5))
	var title: Label = panel.get_node("Margin/VBox/Title")
	title.add_theme_font_override("font", UI.FONT)
	title.add_theme_font_size_override("font_size", 24)
	seed_label.add_theme_font_override("font", UI.FONT)
	seed_label.add_theme_font_size_override("font_size", 16)
	seed_label.modulate = UI.MUTED
	UI.style_button(continue_button, UI.ACTIVE, UI.MINT)
	for button: Button in [save_button, options_button, controls_button, main_menu_button, quit_button]:
		UI.style_button(button)

func _unhandled_input(event: InputEvent) -> void:
	if GameManager.switching_scene or not event.is_action_pressed("ui_cancel"):
		return
	# Esc в режиме строительства отменяет стройку, а не открывает меню
	if not visible and GameManager.buildings.build_item != "":
		return
	if _confirmation:
		_cancel_quit()
	elif controls_menu.visible:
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
	_show_panel(continue_button)
	quit_button.text = _t("Выход из игры", "Quit")
	panel.get_node("Margin/VBox/Title").text = _t("Пауза", "Paused")
	seed_label.text = _t("Сид мира  ", "World seed  ") + str(GameManager.world.map_seed)
	continue_button.text = _t("Продолжить", "Continue")
	save_button.text = _t("Сохранить", "Save Game")
	options_button.text = _t("Настройки", "Options")
	controls_button.text = _t("Управление", "Controls")
	main_menu_button.text = _t("Сохранить и в меню", "Save and return")

func close() -> void:
	if _confirmation:
		_cancel_quit()
	visible = false
	panel.visible = true
	options_menu.visible = false
	if controls_menu.visible:
		controls_menu.close()
	get_tree().paused = false

func open_options() -> void:
	panel.visible = false
	options_menu.open()

func open_controls() -> void:
	panel.visible = false
	controls_menu.open()

func _on_save_pressed() -> void:
	if _try_save(true):
		close()

func _try_save(notify: bool = false) -> bool:
	if GameManager.save_manager.save_game(notify):
		return true
	seed_label.text = _t("Не удалось сохранить мир", "Failed to save world")
	return false

func _return_to_title() -> void:
	if not GameManager.switching_scene and _try_save():
		GameManager.switch_scene(GameManager.TITLE_SCENE)

func _return_failed() -> void:
	seed_label.text = _t("Не удалось открыть меню", "Could not open menu")

func _show_panel(focus: Button) -> void:
	panel.visible = true
	focus.grab_focus()

func _on_quit_pressed() -> void:
	if not GameManager.settings.confirm_exit:
		_save_and_quit()
		return
	panel.hide()
	var content: VBoxContainer = UI.panel($CenterContainer, _t("Сохранить и выйти?", "Save and quit?"), 486)
	_confirmation = content.get_parent()
	UI.confirm_actions(content, _cancel_quit, _save_and_quit, _t("Выйти", "Quit"), "log-out")

func _cancel_quit() -> void:
	_confirmation.hide()
	_confirmation.queue_free()
	_confirmation = null
	_show_panel(quit_button)

func _save_and_quit() -> void:
	if _try_save():
		get_tree().quit()
	elif _confirmation:
		_cancel_quit()
