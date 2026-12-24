extends VBoxContainer

signal create_world(title: String, map_seed: int)

const UI = preload("res://UI/MainMenu/menu_ui.gd")
const Preview = preload("res://UI/MainMenu/island_preview.gd")
const MAX_SEED: int = 4294967295

var _title: LineEdit
var _seed: LineEdit
var _island: TextureRect
var _submit: Button
var _error: Label
var _refresh := Timer.new()

func _t(ru: String, en: String) -> String:
	return GameManager.settings.menu_text(ru, en)

func build(previews: Preview, back: Callable) -> void:
	add_theme_constant_override("separation", 14)
	var line: HBoxContainer = UI.row(self, 24)
	var fields: VBoxContainer = UI.column(line, 9)
	fields.size_flags_horizontal = SIZE_EXPAND_FILL
	UI.label(fields, _t("Название мира", "World name"), &"Label", UI.MUTED)
	_title = UI.field(fields, "WorldName", _t("Новый остров", "New island"), 24)
	UI.label(fields, _t("Сид мира", "World seed"), &"Label", UI.MUTED)
	var seeds: HBoxContainer = UI.row(fields, 8)
	_seed = UI.field(seeds, "Seed", str(randi()), 10)
	var dice: Button = UI.button(seeds, "Roll", "", _roll, "dice")
	dice.tooltip_text = _t("Случайный сид", "Random seed")
	_island = UI.preview(line, previews.for_seed(_seed.text.to_int()), 254)
	_error = UI.label(self, "", &"Label", UI.WARNING)
	_error.hide()
	var footer: HBoxContainer = UI.row(self)
	UI.button(footer, "Back", _t("Назад", "Back"), back, "arrow-left")
	_submit = UI.primary(footer, "Create", _t("Создать мир", "Create world"), _create, "check")
	_refresh.one_shot = true
	_refresh.wait_time = 0.18
	add_child(_refresh)
	_refresh.timeout.connect(func() -> void: _island.texture = previews.for_seed(_seed.text.to_int()))
	_title.text_changed.connect(_validate.unbind(1))
	_seed.text_changed.connect(_seed_changed.unbind(1))
	_seed.text_submitted.connect(_create.unbind(1))
	_title.text_submitted.connect(_create.unbind(1))
	_title.grab_focus()
	_title.select_all()

func _roll() -> void:
	_seed.text = str(randi())
	_seed_changed()

func _seed_changed() -> void:
	_refresh.stop()
	_validate()
	if _valid_seed():
		_refresh.start()
	else:
		_island.texture = null

func _valid_seed() -> bool:
	return _seed.text.is_valid_int() and _seed.text.left(1) not in ["-", "+"] and _seed.text.to_int() <= MAX_SEED

func _validate() -> void:
	_error.text = ""
	if _title.text.strip_edges().is_empty():
		_error.text = _t("Введите название мира", "Enter a world name")
	elif not _valid_seed():
		_error.text = _t("Введите сид от 0 до 4294967295", "Enter a seed from 0 to 4294967295")
	_error.visible = not _error.text.is_empty()
	_submit.disabled = _error.visible

func _create() -> void:
	_validate()
	if not _submit.disabled:
		create_world.emit(_title.text.strip_edges(), _seed.text.to_int())
