extends Control

const UI = preload("res://UI/MainMenu/menu_ui.gd")
const TitleButton = preload("res://UI/MainMenu/TitleScreen/title_button.gd")
const Preferences = preload("res://UI/MainMenu/menu_settings.gd")
const WorldForm = preload("res://UI/MainMenu/world_form.gd")
const PER_PAGE: int = 3

@onready var actions: VBoxContainer = $"../Actions"
@onready var saves: Node = GameManager.save_manager
@onready var prefs: Node = GameManager.settings

var previews := preload("res://UI/MainMenu/island_preview.gd").new()
var play_actions: VBoxContainer
var _back: Callable
var _worlds: Array[Dictionary] = []
var _page: int = 0
var _swap: Tween
var _center: CenterContainer

func _ready() -> void:
	_home.call_deferred()
	GameManager.scene_change_failed.connect(_load_error)

func _t(ru: String, en: String) -> String:
	return prefs.menu_text(ru, en)

func _input(event: InputEvent) -> void:
	if GameManager.switching_scene or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _back.is_valid():
		_back.call()

func _clear(back: Callable) -> void:
	_back = back
	play_actions = null
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	actions.hide()
	$"../Logo".hide()

func _appearance() -> void:
	var brightness: float = prefs.menu_brightness / 100.0
	$"../Island".modulate = Color(brightness, brightness, brightness)
	$"../Island/Effects".visible = prefs.menu_animation

func _enter(content: Control) -> void:
	if not prefs.menu_animation:
		return
	if _swap:
		_swap.kill()
	content.modulate.a = 0.25
	_swap = content.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_swap.tween_property(content, "modulate:a", 1.0, 0.17)
	if content != actions:
		_swap.tween_property(content, "position:y", content.position.y, 0.17).from(content.position.y + 6.0)

func _home(focus: String = "Play") -> void:
	var returning: bool = _back.is_valid()
	_clear(Callable())
	_appearance()
	$"../Logo".show()
	actions.show()
	actions.pivot_offset = Vector2(actions.size.x / 2, 0)
	actions.scale = Vector2.ONE * (prefs.menu_scale / 100.0)
	actions.get_node("Play").text = _t("Играть", "Play")
	actions.get_node("Settings").text = _t("Настройки", "Settings")
	actions.get_node("Quit").text = _t("Выход", "Quit")
	for button: BaseButton in actions.get_children():
		button.set("animated", prefs.menu_animation)
	actions.get_node(focus).grab_focus()
	if returning:
		_enter(actions)

func _dim() -> void:
	var veil := ColorRect.new()
	veil.color = Color("07102bb8")
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _panel(heading: String, back: Callable, width: int = 628) -> VBoxContainer:
	_clear(back)
	_dim()
	var center := CenterContainer.new()
	_center = center
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.resized.connect(func() -> void: center.pivot_offset = center.size / 2)
	center.pivot_offset = center.size / 2
	center.scale = Vector2.ONE * (prefs.menu_scale / 100.0)
	_enter(center)
	return UI.panel(center, heading, width)

func _play_button(id: String, title: String, symbol: String, callback: Callable, subtitle: String = "") -> void:
	var button := TitleButton.new()
	button.name = id
	button.text = title
	button.icon = load(UI.ART + symbol + ".svg")
	button.subtitle = subtitle
	button.animated = prefs.menu_animation
	button.custom_minimum_size = Vector2(258, 56) if id == "Back" else Vector2(390, 69)
	button.size_flags_horizontal = SIZE_SHRINK_CENTER
	button.focus_mode = FOCUS_ALL
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	play_actions.add_child(button)

func open_play(focus: String = "") -> void:
	_clear(_home)
	$"../Logo".show()
	play_actions = UI.column(self, 10)
	play_actions.name = "PlayActions"
	play_actions.anchor_left = 0.5
	play_actions.anchor_right = 0.5
	play_actions.anchor_top = 0.415
	play_actions.anchor_bottom = 0.415
	play_actions.offset_left = -195
	play_actions.offset_right = 195
	play_actions.pivot_offset = Vector2(195, 0)
	play_actions.scale = Vector2.ONE * (prefs.menu_scale / 100.0)
	_load_play_menu.call_deferred(focus)

func _load_play_menu(focus: String) -> void:
	_worlds = saves.list_worlds()
	if not is_instance_valid(play_actions):
		return
	for world: Dictionary in _worlds:
		if world.valid:
			_play_button("Continue", _t("Продолжить", "Continue"), "play", _load_world.bind(world), world.title)
			break
	if not _worlds.is_empty():
		_play_button("Load", _t("Загрузить игру", "Load game"), "folder-open", _load_list)
	_play_button("New", _t("Новая игра", "New game"), "circle-plus", _new_world)
	_play_button("Back", _t("Назад", "Back"), "arrow-left", _home)
	var selected: Control = play_actions.get_node_or_null(focus) if focus else null
	if not selected and play_actions.get_child_count() > 0:
		selected = play_actions.get_child(0)
	if selected:
		selected.grab_focus()
	_enter(play_actions)

func _new_world() -> void:
	var content: VBoxContainer = _panel(_t("Новая игра", "New game"), open_play.bind("New"), 704)
	var loading_lbl := UI.label(content, _t("Загрузка…", "Loading…"), &"Label", UI.MUTED)
	loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	await get_tree().process_frame
	if not is_instance_valid(content):
		return
	loading_lbl.queue_free()
	var form := WorldForm.new()
	content.add_child(form)
	form.build(previews, _back)
	form.create_world.connect(_create)

func _time_text(world: Dictionary) -> String:
	if not world.valid:
		return _t("Сохранение недоступно", "Unreadable save")
	var stamp: int = int(world.saved_at) + int(Time.get_time_zone_from_system().bias) * 60
	var date: Dictionary = Time.get_datetime_dict_from_unix_time(stamp)
	var text: String = "%02d.%02d.%04d  %02d:%02d" % [date.day, date.month, date.year, date.hour, date.minute]
	if world.seconds >= 0:
		var minutes: int = floori(world.seconds / 60.0)
		text += _t("   ·   %d ч %02d мин", "   ·   %d h %02d min") % [floori(minutes / 60.0), minutes % 60]
	return text

func _load_list(page: int = 0) -> void:
	var content: VBoxContainer = _panel(_t("Загрузить игру", "Load game"), open_play.bind("Load"))
	var loading_lbl := UI.label(content, _t("Загрузка сохранений…", "Loading saves…"), &"Label", UI.MUTED)
	loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	await get_tree().process_frame
	if not is_instance_valid(content):
		return
	
	_worlds = saves.list_worlds()
	loading_lbl.queue_free()
	
	var count: int = ceili(float(_worlds.size()) / PER_PAGE)
	_page = clampi(page, 0, count - 1)
	var cards: VBoxContainer = UI.column(content)
	for i in range(_page * PER_PAGE, mini((_page + 1) * PER_PAGE, _worlds.size())):
		_world_card(cards, _worlds[i], i)
		await get_tree().process_frame
		if not is_instance_valid(content):
			return
	var footer: HBoxContainer = UI.row(content)
	var back: Button = UI.button(footer, "Back", _t("Назад", "Back"), _back, "arrow-left")
	if count > 1:
		footer.add_spacer(false)
		UI.button(footer, "Prev", "", _load_list.bind(_page - 1), "chevron-left").disabled = _page == 0
		UI.label(footer, "%d / %d" % [_page + 1, count], &"Label")
		UI.button(footer, "Next", "", _load_list.bind(_page + 1), "chevron-right").disabled = _page + 1 >= count
	if not cards.get_child_count():
		back.grab_focus()

func _world_card(parent: Control, world: Dictionary, index: int) -> void:
	var line: HBoxContainer = UI.row(parent)
	var card: Button = UI.button(line, "World%d" % index, "", _load_world.bind(world))
	card.custom_minimum_size.y = 90
	card.disabled = not world.valid
	card.accessibility_name = world.title
	var row: HBoxContainer = UI.row(card, 16)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	row.mouse_filter = MOUSE_FILTER_IGNORE
	if world.valid:
		UI.preview(row, previews.for_seed(world.seed_value), 96)
	var info: VBoxContainer = UI.column(row, 6)
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.size_flags_vertical = SIZE_SHRINK_CENTER
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	UI.label(info, world.title, &"WorldName").text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.label(info, _time_text(world), &"Caption", UI.MUTED if world.valid else UI.WARNING)
	if world.valid:
		var arrow := TextureRect.new()
		arrow.texture = preload("res://UI/MainMenu/TitleScreen/Art/chevron-right.svg")
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arrow.custom_minimum_size.x = 24
		arrow.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(arrow)
	var more: Button = UI.button(line, "More%d" % index, "", _details.bind(world), "more")
	more.tooltip_text = _t("Сведения о мире", "World details")
	if index == _page * PER_PAGE:
		(more if card.disabled else card).grab_focus()

func _details(world: Dictionary) -> void:
	var content: VBoxContainer = _panel(_t("Мой мир", "My world"), _load_list.bind(_page), 540)
	UI.label(content, world.title, &"WindowTitle").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if world.valid:
		UI.preview(content, previews.for_seed(world.seed_value), 320)
		UI.label(content, _t("Сид мира  ", "World seed  ") + str(world.seed_value), &"MenuText", UI.MINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(content, _time_text(world), &"Label", UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var footer: HBoxContainer = UI.row(content)
	UI.button(footer, "Back", _t("Назад", "Back"), _back, "arrow-left").grab_focus()
	UI.button(footer, "Delete", _t("Удалить", "Delete"), _confirm_delete.bind(world), "trash", Color("492a3d"), UI.WARNING)

func _confirm_delete(world: Dictionary) -> void:
	var content: VBoxContainer = _panel(_t("Удалить мир?", "Delete world?"), _details.bind(world), 528)
	UI.label(content, world.title, &"WorldName").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(content, _t("Восстановить мир не получится.", "This cannot be undone."), &"Label", UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.confirm_actions(content, _back, _delete.bind(world), _t("Удалить", "Delete"), "trash")

func _delete(world: Dictionary) -> void:
	if saves.remove_world(world.path) != OK:
		_message(_t("Не удалось удалить мир", "Could not delete world"))
		return
	_worlds = saves.list_worlds()
	if _worlds.is_empty():
		open_play()
	else:
		_load_list(_page)

func _load_world(world: Dictionary) -> void:
	if not saves.prepare_load(world.path):
		_load_error()
		return
	_start(world.title, _t("Загрузка мира…", "Loading world…"))

func _create(title: String, map_seed: int, settings: Dictionary = {}) -> void:
	saves.prepare_new(title, map_seed, settings)
	_start(title, _t("Создание мира…", "Creating world…"))

func _start(title: String, status: String) -> void:
	var content: VBoxContainer = _panel(status, Callable(), 492)
	UI.label(content, title).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bar: HBoxContainer = UI.row(content, 4)
	for i in 20:
		var segment := ColorRect.new()
		segment.custom_minimum_size.y = 12
		segment.size_flags_horizontal = SIZE_EXPAND_FILL
		segment.color = UI.ACTIVE if prefs.menu_animation else UI.MINT
		bar.add_child(segment)
		if prefs.menu_animation:
			segment.create_tween().tween_property(segment, "color", UI.MINT, 0.07).set_delay(i * 0.012)
	await get_tree().process_frame
	GameManager.switch_scene(GameManager.WORLD_SCENE, _center)

func _load_error() -> void:
	_message(_t("Не удалось открыть мир", "Could not open world"))

func _message(text: String) -> void:
	var content: VBoxContainer = _panel(text, open_play, 502)
	UI.button(content, "Back", _t("Назад", "Back"), _back).grab_focus()

func open_settings(tab: int = 0, focus: String = "") -> void:
	_appearance()
	var content: VBoxContainer = _panel(_t("Настройки", "Settings"), _home.bind("Settings"), 664)
	var options := Preferences.new()
	content.add_child(options)
	options.rebuild.connect(open_settings)
	options.appearance_changed.connect(_appearance)
	options.build(tab, focus, _back)

func confirm_quit() -> void:
	if not prefs.confirm_exit:
		get_tree().quit()
		return
	var content: VBoxContainer = _panel(_t("Выйти из игры?", "Quit game?"), _home.bind("Quit"), 470)
	UI.confirm_actions(content, _back, get_tree().quit, _t("Выйти", "Quit"), "log-out")
