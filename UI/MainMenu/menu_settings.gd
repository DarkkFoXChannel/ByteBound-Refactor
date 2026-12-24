extends VBoxContainer

signal rebuild(tab: int, focus: String)
signal appearance_changed

const UI = preload("res://UI/MainMenu/menu_ui.gd")

@onready var prefs: Node = GameManager.settings

func _t(ru: String, en: String) -> String:
	return prefs.menu_text(ru, en)

func build(tab: int, focus: String, done: Callable) -> void:
	add_theme_constant_override("separation", 13)
	var tabs: HBoxContainer = UI.row(self, 8)
	var headings: Array[String] = [_t("Игра", "Game"), _t("Графика", "Graphics"), _t("Управление", "Controls")]
	for i in headings.size():
		var id: String = "Tab%d" % i
		var button: Button = UI.button(tabs, id, headings[i], rebuild.emit.bind(i, id), "",
				UI.ACTIVE if tab == i else UI.FACE, UI.MINT if tab == i else UI.EDGE)
		button.custom_minimum_size.y = 46
	var footer: Control = self
	match tab:
		0: _game()
		1: _graphics()
		2:
			var bindings := preload("res://UI/Controls/binding_list.gd").new()
			bindings.custom_minimum_size.y = 360
			add_child(bindings)
			footer = UI.row(self)
			UI.button(footer, "ResetAll", _t("Сбросить всё", "Reset All"), bindings.reset_all)
	UI.primary(footer, "Done", _t("Готово", "Done"), done, "check")
	var selected: Control = find_child(focus, true, false) if focus else null
	if not selected:
		selected = tabs.get_child(tab)
	selected.grab_focus()

func _setting(text: String) -> HBoxContainer:
	var line: HBoxContainer = UI.row(self)
	var label: Label = UI.label(line, text, &"Label")
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.custom_minimum_size.y = 42
	return line

func _choice(title: String, id: String, value: String, callback: Callable, active: bool = false) -> Button:
	var line: HBoxContainer = _setting(title)
	var button: Button = UI.button(line, id, value, callback, "", UI.ACTIVE if active else UI.FACE, UI.MINT if active else UI.EDGE)
	button.size_flags_horizontal = SIZE_SHRINK_END
	button.custom_minimum_size = Vector2(198, 44)
	return button

func _toggle(title: String, id: String, tab: int) -> void:
	var enabled: bool = prefs.get(id)
	_choice(title, id, _t("Вкл.", "On") if enabled else _t("Выкл.", "Off"), func() -> void:
		if id == "is_fullscreen":
			prefs.set_fullscreen(not enabled)
		else:
			prefs.set(id, not enabled)
			prefs.save_settings()
		rebuild.emit(tab, id)
	, enabled)

func _game() -> void:
	_choice(_t("Язык меню", "Menu language"), "Language", _t("Русский", "English"), func() -> void:
		prefs.menu_language = _t("en", "ru")
		prefs.save_settings()
		rebuild.emit(0, "Language")
	)
	_toggle(_t("Подтверждать выход", "Confirm exit"), "confirm_exit", 0)

func _graphics() -> void:
	_toggle(_t("Полный экран", "Fullscreen"), "is_fullscreen", 1)
	var resolution: Vector2i = prefs.get_screen_size() if prefs.is_fullscreen else prefs.resolution
	var size_button: Button = _choice(_t("Разрешение", "Resolution"), "Resolution", "%d × %d" % [resolution.x, resolution.y], _next_resolution)
	size_button.disabled = prefs.is_fullscreen
	_toggle(_t("Анимации меню", "Menu animations"), "menu_animation", 1)
	_choice(_t("Масштаб меню", "Menu scale"), "Scale", "%d%%" % prefs.menu_scale, func() -> void:
		prefs.menu_scale = 90 if prefs.menu_scale >= 110 else prefs.menu_scale + 10
		prefs.save_settings()
		rebuild.emit(1, "Scale")
	)
	var line: HBoxContainer = _setting(_t("Яркость фона", "Background brightness"))
	var slider := HSlider.new()
	slider.name = "Brightness"
	slider.custom_minimum_size.x = 174
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.min_value = 50
	slider.max_value = 120
	slider.step = 1
	slider.value = prefs.menu_brightness
	slider.modulate = UI.MINT
	line.add_child(slider)
	var value: Label = UI.label(line, "%d%%" % prefs.menu_brightness, &"Label")
	value.custom_minimum_size.x = 48
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(amount: float) -> void:
		prefs.menu_brightness = roundi(amount)
		value.text = "%d%%" % prefs.menu_brightness
		appearance_changed.emit()
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			prefs.save_settings()
	)
	slider.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			prefs.save_settings()
	)

func _next_resolution() -> void:
	var choices: Array[Vector2i] = prefs.get_resolutions()
	prefs.set_resolution(choices[(choices.find(prefs.resolution) + 1) % choices.size()])
	rebuild.emit(1, "Resolution")

