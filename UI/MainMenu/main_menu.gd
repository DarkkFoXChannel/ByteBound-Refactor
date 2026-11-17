extends Control

const SLOT_COUNT: int = 3
const PANEL_COLOR: Color = Color("17232b")
const TEXT_COLOR: Color = Color("e6e6e6")

var selected_slot: int = 1
var slots_box: VBoxContainer
var continue_button: Button
var start_button: Button
var load_button: Button
# Номер слота, для которого уже нажали «Новая игра»/«Удалить»: второй клик подтверждает
var armed_new_slot: int = -1
var armed_delete_slot: int = -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Ждём кадр: к этому моменту current_scene уже назначена
	_initialize.call_deferred()

func _initialize() -> void:
	# Тесты и инструменты запускаются своим скриптом (-s ...): меню им не нужно и мешало бы паузой
	var args: PackedStringArray = OS.get_cmdline_args()
	if args.has("-s") or args.has("--script"):
		queue_free()
		return
	# Меню нужно только когда main.tscn — главная сцена, а не добавлена тестом
	var scene: Node = get_tree().current_scene
	if scene == null or scene != owner:
		queue_free()
		return
	# Слот уже выбран: сцена перезапущена, меню больше не нужно — отдаём управление игре
	if GameManager.save_manager.start_from_menu:
		GameManager.save_manager.start_from_menu = false
		visible = false
		get_tree().paused = false
		queue_free()
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	_refresh_slots()
	get_tree().paused = true

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.04, 0.055, 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = Color("728c7d")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title := Label.new()
	title.text = "BYTEBOUND"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color("efb45d"))
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Собери ресурсы. Создай мастерскую. Построй автоматизацию."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color", Color("b5c3b1"))
	column.add_child(subtitle)

	var slots_title := Label.new()
	slots_title.text = "СОХРАНЕНИЯ"
	slots_title.add_theme_color_override("font_color", Color("b8df78"))
	column.add_child(slots_title)
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 5)
	column.add_child(slots_box)

	start_button = _button("Начать новую игру")
	start_button.pressed.connect(_start_new)
	column.add_child(start_button)
	continue_button = _button("Продолжить")
	continue_button.pressed.connect(_continue_latest)
	column.add_child(continue_button)
	load_button = _button("Загрузить выбранный слот")
	load_button.pressed.connect(_load_selected)
	column.add_child(load_button)
	var quit_button := _button("Выход")
	quit_button.pressed.connect(_quit)
	column.add_child(quit_button)

func _quit() -> void:
	get_tree().quit()

# Esc на главном меню не должен открывать меню паузы поверх него
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", Color("b8df78"))
	return button

func _refresh_slots() -> void:
	for child in slots_box.get_children():
		child.queue_free()
	for slot in SLOT_COUNT:
		var index: int = slot + 1
		var row := HBoxContainer.new()
		var select := Button.new()
		select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		select.custom_minimum_size.y = 34
		select.focus_mode = Control.FOCUS_NONE
		var has_save: bool = GameManager.save_manager.slot_has_save(index)
		var world_seed: int = GameManager.save_manager.get_slot_seed(index)
		var saved_at: String = _format_time(GameManager.save_manager.get_slot_saved_at(index))
		var info: String = "слот %d · мир %d · %s" % [index, world_seed, saved_at] if has_save else "слот %d · пусто" % index
		select.text = "%s %s" % ["▶" if selected_slot == index else " ", info]
		select.pressed.connect(_select_slot.bind(index))
		row.add_child(select)
		var clear := Button.new()
		clear.text = "Точно?" if armed_delete_slot == index else "Удалить"
		clear.disabled = not has_save
		clear.focus_mode = Control.FOCUS_NONE
		clear.pressed.connect(_delete_slot.bind(index))
		row.add_child(clear)
		slots_box.add_child(row)
	var armed: bool = armed_new_slot == selected_slot and GameManager.save_manager.slot_has_save(selected_slot)
	start_button.text = "Стереть и начать?" if armed else "Новая игра · слот %d" % selected_slot
	load_button.disabled = not GameManager.save_manager.slot_has_save(selected_slot)
	var latest: int = GameManager.save_manager.get_latest_slot()
	continue_button.visible = latest > 0
	continue_button.text = "Продолжить · слот %d" % latest

# get_modified_time отдаёт UTC; bias — смещение местного времени (в минутах) от UTC
func _format_time(unix_time: int) -> String:
	if unix_time <= 0:
		return ""
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0))
	var date: Dictionary = Time.get_datetime_dict_from_unix_time(unix_time + bias * 60)
	return "%02d.%02d.%04d %02d:%02d" % [date.day, date.month, date.year, date.hour, date.minute]

func _select_slot(slot: int) -> void:
	selected_slot = slot
	armed_new_slot = -1
	armed_delete_slot = -1
	_refresh_slots()

func _start_new() -> void:
	# Занятый слот не стираем с первого клика: сначала просим подтверждение
	if GameManager.save_manager.slot_has_save(selected_slot) and armed_new_slot != selected_slot:
		armed_new_slot = selected_slot
		armed_delete_slot = -1
		_refresh_slots()
		return
	GameManager.save_manager.start_slot(selected_slot, true)

func _delete_slot(slot: int) -> void:
	if armed_delete_slot != slot:
		armed_delete_slot = slot
		armed_new_slot = -1
		_refresh_slots()
		return
	GameManager.save_manager._remove_slot_save(slot)
	armed_delete_slot = -1
	_refresh_slots()

func _continue_latest() -> void:
	var latest: int = GameManager.save_manager.get_latest_slot()
	if latest > 0:
		GameManager.save_manager.start_slot(latest, false)

func _load_selected() -> void:
	if GameManager.save_manager.slot_has_save(selected_slot):
		GameManager.save_manager.start_slot(selected_slot, false)
