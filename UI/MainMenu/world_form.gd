extends VBoxContainer

signal create_world(title: String, map_seed: int, settings: Dictionary)

const UI = preload("res://UI/MainMenu/menu_ui.gd")
const Preview = preload("res://UI/MainMenu/island_preview.gd")

var _title: LineEdit
var _seed: LineEdit
var _island: TextureRect
var _submit: Button
var _error: Label
var _refresh := Timer.new()
var _previews := Preview.new()

var _size_opt: OptionButton
var _density_opt: OptionButton
var _deposit_size_opt: OptionButton
var _reserve_opt: OptionButton
var _forest_opt: OptionButton
var _stats_container: VBoxContainer

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func build(previews: Preview, back: Callable) -> void:
	_previews = previews
	add_theme_constant_override("separation", 14)
	var line: HBoxContainer = UI.row(self, 24)
	
	var left_col: VBoxContainer = UI.column(line, 12)
	left_col.size_flags_horizontal = SIZE_EXPAND_FILL
	
	UI.label(left_col, _t("Название мира", "World name"), &"Label", UI.MUTED)
	_title = UI.field(left_col, "WorldName", _t("Новый остров", "New island"), 24)
	
	UI.label(left_col, _t("Сид мира", "World seed"), &"Label", UI.MUTED)
	var seeds: HBoxContainer = UI.row(left_col, 8)
	_seed = UI.field(seeds, "Seed", str(randi()), 24)
	var dice: Button = UI.button(seeds, "Roll", "", _roll, "dice")
	dice.tooltip_text = _t("Случайный сид", "Random seed")
	
	var set_row1: HBoxContainer = UI.row(left_col, 8)
	_size_opt = _add_dropdown(set_row1, _t("Размер", "Size"), ["small", "medium", "large"], ["Маленький", "Средний", "Большой"], 1)
	_density_opt = _add_dropdown(set_row1, _t("Плотность", "Density"), ["low", "normal", "high"], ["Низкая", "Обычная", "Высокая"], 1)

	var set_row2: HBoxContainer = UI.row(left_col, 8)
	_deposit_size_opt = _add_dropdown(set_row2, _t("Жилы", "Patches"), ["small", "normal", "high"], ["Маленькие", "Обычные", "Большие"], 1)
	_reserve_opt = _add_dropdown(set_row2, _t("Запас", "Reserve"), ["low", "normal", "high", "infinite"], ["Низкий", "Обычный", "Высокий", "Бесконечный"], 1)
	_forest_opt = _add_dropdown(set_row2, _t("Леса", "Forests"), ["low", "normal", "high"], ["Низкая", "Обычная", "Высокая"], 1)

	var right_col: VBoxContainer = UI.column(line, 8)
	_island = UI.preview(right_col, _generate_preview_texture(), 254)
	
	_stats_container = UI.column(right_col, 4)
	_stats_container.custom_minimum_size = Vector2(254, 120)
	_update_stats(_previews.generate(_parse_seed(_seed.text), _get_current_settings(), "").stats)

	_error = UI.label(self, "", &"Label", UI.WARNING)
	_error.hide()
	
	var footer: HBoxContainer = UI.row(self)
	UI.button(footer, "Back", _t("Назад", "Back"), back, "arrow-left")
	_submit = UI.primary(footer, "Create", _t("Создать мир", "Create world"), _create, "check")
	
	_refresh.one_shot = true
	_refresh.wait_time = 0.25
	add_child(_refresh)
	_refresh.timeout.connect(_refresh_preview)
	
	_title.text_changed.connect(_validate.unbind(1))
	_seed.text_changed.connect(_seed_changed.unbind(1))
	_seed.text_submitted.connect(_create.unbind(1))
	_title.text_submitted.connect(_create.unbind(1))
	
	for opt in [_size_opt, _density_opt, _deposit_size_opt, _reserve_opt, _forest_opt]:
		opt.item_selected.connect(func(idx: int) -> void: _seed_changed())

	_title.grab_focus()
	_title.select_all()

func _add_dropdown(parent: Node, label_text: String, keys: Array, names: Array, default_idx: int) -> OptionButton:
	var vbox := UI.column(parent, 2)
	vbox.size_flags_horizontal = SIZE_EXPAND_FILL
	UI.label(vbox, label_text, &"Label", UI.MUTED)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = SIZE_EXPAND_FILL
	for i in keys.size():
		opt.add_item(names[i])
		opt.set_item_metadata(i, keys[i])
	opt.select(default_idx)
	vbox.add_child(opt)
	return opt

func _get_current_settings() -> Dictionary:
	return {
		size = _size_opt.get_item_metadata(_size_opt.selected) if _size_opt else "medium",
		density = _density_opt.get_item_metadata(_density_opt.selected) if _density_opt else "normal",
		deposit_size = _deposit_size_opt.get_item_metadata(_deposit_size_opt.selected) if _deposit_size_opt else "normal",
		reserve = _reserve_opt.get_item_metadata(_reserve_opt.selected) if _reserve_opt else "normal",
		forest = _forest_opt.get_item_metadata(_forest_opt.selected) if _forest_opt else "normal",
	}

func _generate_preview_texture() -> Texture2D:
	var seed_val: int = _parse_seed(_seed.text)
	var res = _previews.generate(seed_val, _get_current_settings(), "")
	_update_stats(res.stats)
	return res.texture

func _update_stats(stats: Dictionary) -> void:
	if not _stats_container:
		return
	for child in _stats_container.get_children():
		child.queue_free()
		
	for dep_name in WorldConfig.DEPOSITS:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var cfg = WorldConfig.DEPOSITS[dep_name]
		var stat = stats.get(dep_name, {count = 0, reserve = 0})
		
		var title_lbl := Label.new()
		title_lbl.text = _t(dep_name, dep_name)
		title_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
		title_lbl.add_theme_color_override("font_color", cfg.color)
		row.add_child(title_lbl)
		
		var count_lbl := Label.new()
		count_lbl.text = "%d" % stat.count
		count_lbl.custom_minimum_size.x = 40
		row.add_child(count_lbl)
		
		var res_lbl := Label.new()
		res_lbl.text = Preview.format_reserve(stat.reserve)
		res_lbl.custom_minimum_size.x = 60
		row.add_child(res_lbl)
		
		_stats_container.add_child(row)

func _parse_seed(text: String) -> int:
	text = text.strip_edges()
	if text.is_valid_int():
		return text.to_int()
	return absi(text.hash())

func _roll() -> void:
	_seed.text = str(randi())
	_seed_changed()

func _seed_changed() -> void:
	_refresh.stop()
	_validate()
	if _valid_seed():
		_refresh.start()

func _refresh_preview() -> void:
	if _valid_seed():
		_island.texture = _generate_preview_texture()

func _valid_seed() -> bool:
	var text: String = _seed.text.strip_edges()
	if text.is_empty():
		return false
	var regex := RegEx.new()
	regex.compile("^[0-9a-zA-Zа-яА-ЯёЁ]+$")
	return regex.search(text) != null

func _validate() -> void:
	_error.text = ""
	if _title.text.strip_edges().is_empty():
		_error.text = _t("Введите название мира", "Enter a world name")
	elif not _valid_seed():
		_error.text = _t("Сид может содержать только цифры, английские и русские буквы (включая Ё)", "Seed can only contain digits, English and Russian letters")
	_error.visible = not _error.text.is_empty()
	_submit.disabled = _error.visible

func _create() -> void:
	_validate()
	if not _submit.disabled:
		create_world.emit(_title.text.strip_edges(), _parse_seed(_seed.text), _get_current_settings())
