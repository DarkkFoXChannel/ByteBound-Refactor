extends MarginContainer

# Предметы используют окно у курсора, объекты мира — общую пиксельную табличку.
const RESOURCE_NAMES := {
	"Tree": "Дерево", "Rock": "Камень", "Coal Ore": "Уголь",
	"Iron Ore": "Железная руда", "Copper Ore": "Медная руда",
	"Tin Ore": "Оловянная руда", "Gold Ore": "Золотая руда",
	"Stone Deposit": "Залежь камня", "Coal Deposit": "Залежь угля",
	"Iron Deposit": "Железная жила", "Copper Deposit": "Медная жила",
	"Tin Deposit": "Оловянная жила", "Gold Deposit": "Золотая жила",
}

# Шрифт и размеры — общие стили UI/Theme
const TEXT_SETTINGS: LabelSettings = preload("res://UI/Theme/text.tres")
const TEXT_COLOR: Color = Color("b4b4ca")
const VALUE_COLOR: Color = Color("ffffff")
const LABEL_COLOR: Color = Color("8c8ca8")
const BAD_COLOR: Color = Color("ff6b6b")
const WARN_COLOR: Color = Color("f2c224")
# Цвета текста, чисел и подписей. Первая строка состояния — главное, она яркая целиком.
# Блок сетей справочный — тише основного
const STATUS_COLORS: Array[Color] = [TEXT_COLOR, VALUE_COLOR, LABEL_COLOR]
const MAIN_LINE_COLORS: Array[Color] = [VALUE_COLOR, VALUE_COLOR, LABEL_COLOR]
const NETWORK_COLORS: Array[Color] = [Color("9a9ab4"), Color("d0d0e0"), Color("7c7c98")]
# Проблемы: строка с «No » / «Not » в начале — красная, со словами отсюда — жёлтая
const WARN_WORDS: Array[String] = ["offline", "nowhere", "(no network", "Storage full", "full of water", "Waiting"]
# Иконки 7x7 вдвое крупнее: пиксель иконки — как пиксель буквы заголовка (18 / 9 пикселей в em)
const ICON_TAG: String = "[img=14x14]res://UI/Tooltip/Icons/%s.png[/img]"
# Подпись «Energy:» целиком становится иконкой, а слово «Water» и т.п. — только перед числом
const LABEL_ICONS: Dictionary = {"Energy:": "energy", "Storage:": "storage", "Network:": "network"}
const WORD_ICONS: Dictionary = {"Water": "water", "Steam": "steam", "Batteries": "battery"}

@onready var icon_rect: TextureRect = get_node("%Icon")
@onready var led_badge: ColorRect = get_node("%LedOutline")
@onready var title_label: Label = get_node("%Title")
@onready var body_label: RichTextLabel = get_node("%Body")
@onready var network_header: HBoxContainer = get_node("%NetworkHeader")
@onready var network_name_label: RichTextLabel = get_node("%NetworkName")
@onready var network_label: RichTextLabel = get_node("%Network")
@onready var keys_line: ColorRect = get_node("%KeysLine")
@onready var keys_box: VBoxContainer = get_node("%Keys")

# Подсказка обычным текстом: по нему видно, что содержимое поменялось (и его читают тесты)
var text: String = ""
var number_regex: RegEx = RegEx.create_from_string("[-+]?\\d+(\\.\\d+)?(/\\d+)?%?")
var word_icon_regex: RegEx = RegEx.create_from_string("\\b(Water|Steam|Batteries) (?=[-+]?\\d)")
var key_style: StyleBoxFlat = StyleBoxFlat.new()
var resource_tag := preload("res://UI/Tooltip/resource_tag.gd").new()
var world_hover_key: String = ""
var world_hover_time: float = 0.0

func _ready() -> void:
	visible = false
	resource_tag.hide()
	add_child(resource_tag)
	led_badge.hide()
	resized.connect(_fit_screen)
	key_style.bg_color = Color("2a2a3c")
	key_style.set_border_width_all(2)
	key_style.border_color = LABEL_COLOR
	key_style.content_margin_left = 6.0
	key_style.content_margin_right = 6.0
	key_style.content_margin_bottom = 2.0

# На паузе _process не идёт — не оставляем подсказку висеть под меню
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		visible = false

func _process(delta: float) -> void:
	var content: Dictionary = _get_hover_content()
	var world_anchor: Vector2 = Vector2.ZERO
	if content.has("WorldAnchor"):
		var target_key: String = str(content["WorldKey"])
		if target_key != world_hover_key:
			world_hover_key = target_key
			world_hover_time = 0.0
		world_hover_time += delta
		var delay: float = 0.12 if content.has("Health") else 2.0
		if world_hover_time < delay:
			visible = false
			text = ""
			return
		world_anchor = content["WorldAnchor"]
		content.erase("WorldAnchor")
		content.erase("WorldKey")
	else:
		world_hover_key = ""
		world_hover_time = 0.0
	visible = not content.is_empty()
	if not visible:
		text = ""
		return
	var in_world := world_hover_key != ""
	if resource_tag.visible != in_world:
		resource_tag.visible = in_world
		$Background.visible = not in_world
		$MarginContainer.visible = not in_world
		text = ""
	if in_world:
		resource_tag.update_tag(world_hover_key, content)
		text = _get_plain_text(content)
	else:
		var new_text: String = _get_plain_text(content)
		if new_text != text or icon_rect.visible != content.has("Icon"):
			text = new_text
			_show(content)
	reset_size()
	var screen_size: Vector2 = get_viewport_rect().size
	var tooltip_pos: Vector2 = get_viewport().get_mouse_position() + Vector2(18.0, 18.0)
	if content.has("SlotCenter"):
		# Не перекрываем ни верхнее окно, ни возможную цель переноса.
		var pocket: Rect2 = GameManager.player_inventory_ui.get_drop_rect()
		if GameManager.station_window and GameManager.station_window.is_open():
			pocket = GameManager.player_inventory_ui.panel.get_global_rect()
		var left := pocket.position.x - size.x - 8
		var right := pocket.end.x + 8
		var prefer_right: bool = content.SlotCenter >= pocket.get_center().x
		tooltip_pos.x = right if left < 4 or (prefer_right and right + size.x <= screen_size.x - 4) else left
		tooltip_pos.y -= size.y * 0.5 + 18
	elif world_hover_key != "":
		tooltip_pos = world_anchor - Vector2(size.x / 2.0, size.y + 8.0)
	position = tooltip_pos.round()
	_fit_screen()

# Контейнер может уточнить размер после раскладки дочерних подписей.
func _fit_screen() -> void:
	var edge := Vector2(4, 4)
	position = position.clamp(edge, (get_viewport_rect().size - size - edge).max(edge))

# Содержимое: Title, Icon, Body (строки состояния), Keys (ряды пар [клавиша, действие])
func _get_hover_content() -> Dictionary:
	# Курсор за окном: его последняя позиция ничего не значит
	if not GameManager.is_mouse_in_window:
		return {}
	# Полноэкранная модальная книга перекрывает карман, даже если его строки геометрически под курсором
	if GameManager.is_modal_ui_open():
		return {}
	# Стопка на курсоре: подсказка только мешает
	if GameManager.item_transfer and GameManager.item_transfer.is_busy():
		return {}
	var slot: InventorySlot = GameManager.player_inventory_ui.get_hovered_inv_slot()
	if slot and slot.get_item_name() != "":
		var center := slot.get_global_rect().get_center().x
		var station: Control = GameManager.station_window
		if station and station.is_open():
			return {Title = UiStyle.item_title(slot.item_name), SlotCenter = center}
		var pocket_item := _get_item_content(slot.get_item_name(), _slot_keys(slot))
		if not GameManager.player_inventory_ui.exchange:
			var total: int = GameManager.player.inventory.get_amount(slot.item_name)
			if total > slot.amount:
				pocket_item.Body = GameManager.settings.menu_text("Всего при себе ", "Carrying ") + str(total)
		pocket_item.SlotCenter = center
		return pocket_item
	var stored_item: String = GameManager.storage_panel.get_hovered_item()
	if stored_item == "":
		stored_item = GameManager.disk_workbench_panel.get_hovered_item()
	if stored_item != "":
		return _get_item_content(stored_item, [_transfer_keys()])
	var bench: Dictionary = GameManager.disk_workbench_panel.get_hovered()
	if bench.has("Hint"):
		return {Title = bench["Title"], Body = bench["Hint"]}
	if not bench.is_empty():
		return _get_item_content(bench["Item"], [[[GameManager.settings.menu_text("ЛКМ", "LMB"), bench["Action"]]]])

	var buildings: Node2D = GameManager.buildings
	if get_viewport().gui_get_hovered_control() != null or buildings.build_item != "" or GameManager.camera.is_map_view:
		return {}
	var cell: Vector2i = buildings.get_mouse_cell()
	# Сохраняем ограничение дальности для объектов мира.
	var is_near: bool = GameManager.is_in_reach(buildings.terrain.map_to_local(cell))
	var building: Building = buildings.get_building(cell)
	if building and is_near:
		var content := _building_content(building)
		var anchor: Vector2 = building.global_position - Vector2(0, building.size.y * 8.0 + 18.0)
		return _with_world_anchor(content, "building:%s:%s" % [building.cell, building.item_name], anchor)
	var world: Node2D = buildings.get_parent()
	var object_cell: Vector2i = world.get_object_cell_at_mouse(world.get_global_mouse_position())
	if object_cell == Vector2i(-1, -1) or not GameManager.is_in_reach(buildings.terrain.map_to_local(object_cell)):
		return {}
	var object: String = world.get_object_at(object_cell)
	var deposit: bool = object == ""
	var name_tag: String = world.deposits.get_deposit(object_cell) if deposit else object
	var drop: String = world.deposits.get_drop(object_cell) if deposit else Database.objects[object].Drop
	var reserve: int = world.deposits.get_reserve(object_cell) if deposit else -1
	var resource_data: Dictionary = {
		Title = GameManager.settings.menu_text(RESOURCE_NAMES.get(name_tag, name_tag), name_tag),
		Icon = Database.get_item_icon(drop),
		Health = ceili(world.get_object_health(object_cell)), MaxHealth = ceili(world.get_max_health(object_cell)),
		Body = "%d" % reserve if reserve >= 0 else "",
		Full = GameManager.player.inventory.get_free_space(drop) <= 0,
	}
	return _with_world_anchor(resource_data, "resource:%s:%s" % [object_cell, name_tag], world.get_resource_anchor(object_cell))

func _building_content(building: Building) -> Dictionary:
	var item := building.item_name
	var data := {Title = UiStyle.item_title(item), Icon = Database.get_item_icon(item)}
	if building is Storage:
		data.Body = "%d/%d" % [building.get_total_amount(), building.capacity]
	elif building is Machine:
		data.Body = _machine_status(building)
	elif item == "Forestry":
		data.Body = GameManager.settings.menu_text("Буфер полон", "Buffer full") if building.wood >= building.CAPACITY else GameManager.settings.menu_text("Работает", "Working")
	elif item == "Planetary Terminal":
		var stage: int = building.selected
		var percent: int = building.progress(stage)
		if building.remaining > 0.0 or building.output > 0:
			stage = building.TRIP
			percent = floori(100.0 * (1.0 - building.remaining / building.DURATION))
		data.Progress = percent
		data.Body = "%s: %d%%" % [building.title(stage), percent]
	return data

func _machine_status(machine: Machine) -> String:
	var s := GameManager.settings
	if machine.paused:
		return s.menu_text("Пауза", "Paused")
	var problem := machine.get_alert()
	if machine.is_output_full() or problem in ["Output full", "Network storage full"]:
		return s.menu_text("Буфер полон", "Buffer full")
	match problem:
		"No deposit": return s.menu_text("Нет залежи", "No deposit")
		"No fuel": return s.menu_text("Нет топлива", "No fuel")
		"No power": return s.menu_text("Нет энергии", "No power")
		"Network offline": return s.menu_text("Сеть отключена", "Network offline")
		"No free process": return s.menu_text("Нет свободных процессов", "No free process")
	if machine.is_working:
		return s.menu_text("Работает", "Working")
	if machine is WaterPump:
		return s.menu_text("Нет трубы", "No pipe") if machine.fluid_network == null else s.menu_text("Трубы полны", "Pipes full")
	if machine is SteamTurbine and not machine.has_job():
		return s.menu_text("Нет пара", "No steam")
	if machine is Generator or machine is Boiler:
		if not machine.has_job():
			return s.menu_text("Нет топлива", "No fuel")
		if machine is Boiler:
			return s.menu_text("Нет воды", "No water") if machine.water <= 0.0 else s.menu_text("Бак пара полон", "Steam tank full")
	if machine.has_job() or machine.is_manual():
		return s.menu_text("Ожидание", "Standby")
	if machine is Printer and machine.print_item == "":
		return s.menu_text("Предмет не выбран", "No item selected")
	if machine.station != "" and not machine.auto_pick and machine.get_current_recipe() == "":
		return s.menu_text("Нет рецепта", "No recipe")
	return s.menu_text("Нет сырья", "No input")

func _with_world_anchor(content: Dictionary, key: String, world_pos: Vector2) -> Dictionary:
	content["WorldKey"] = key
	content["WorldAnchor"] = Vector2(get_viewport().get_canvas_transform() * world_pos)
	return content

func _transfer_keys() -> Array:
	return [
		[GameManager.settings.menu_text("Shift+ЛКМ", "Shift+LMB"), "→"],
		[GameManager.settings.menu_text("ПКМ", "RMB"), "1/2"],
		[GameManager.settings.menu_text("Ctrl+ЛКМ", "Ctrl+LMB"), "1"],
	]

func _slot_keys(slot: InventorySlot) -> Array:
	if GameManager.storage_panel.is_open() or GameManager.disk_workbench_panel.has_disk():
		return [_transfer_keys()]
	var actions := []
	var settings: Node = GameManager.settings
	if Database.items[slot.get_item_name()].Type == "Building":
		actions.append([settings.menu_text("ЛКМ", "LMB"), settings.menu_text("строить", "build")])
	if slot.amount > 1 and not GameManager.player_inventory_ui.is_full():
		actions.append([settings.menu_text("ПКМ", "RMB"), settings.menu_text("разделить", "split")])
	if settings.get_binding_key("drop_item") != 0:
		actions.append([_key("drop_item"), settings.menu_text("бросить", "drop")])
	return [actions] if not actions.is_empty() else []

# Клавиша действия из раскладки игрока — подсказка не врёт после переназначения
func _key(action: String) -> String:
	return GameManager.settings.get_binding_text(action)

# Предмет в инвентаре или окне. У дисков ниже названия — заполнение, фильтр и содержимое
func _get_item_content(item: String, keys: Array) -> Dictionary:
	const Frame = preload("res://UI/Theme/building_window.gd")
	var exchange: bool = GameManager.storage_panel.is_open() or GameManager.disk_workbench_panel.is_open()
	var title := Frame.item_title(item) if exchange else UiStyle.item_title(item)
	var content: Dictionary = {Title = title, Icon = Database.get_item_icon(item), Keys = keys}
	if title != item and not exchange:
		content.Body = item
	if GameManager.disks.is_disk(item):
		content["Body"] = Frame.disk_info(item) if exchange else GameManager.disks.get_info(item)
	return content

func _get_plain_text(content: Dictionary) -> String:
	var parts: PackedStringArray = [content["Title"]]
	for part in [content.get("Body", ""), content.get("Network", "")]:
		if part != "":
			parts.append(part)
	for row in content.get("Keys", []):
		var pairs: PackedStringArray = []
		for pair in row:
			pairs.append("%s  %s" % pair)
		parts.append("   ".join(pairs))
	return "\n".join(parts)

func _show(content: Dictionary) -> void:
	title_label.text = content["Title"]
	icon_rect.texture = content.get("Icon")
	icon_rect.visible = content.has("Icon")
	body_label.text = _format(content.get("Body", ""), STATUS_COLORS, true)
	body_label.visible = body_label.text != ""
	# Строка «Network: …» встаёт на разделительную черту, под ней энергия и склад
	var network_lines: PackedStringArray = content.get("Network", "").split("\n", false)
	var header: String = ""
	if not network_lines.is_empty() and network_lines[0].begins_with("Network:"):
		header = network_lines[0]
		network_lines.remove_at(0)
	network_name_label.text = _format(header, NETWORK_COLORS)
	network_name_label.visible = header != ""
	network_header.get_node("LineLeft").visible = network_name_label.visible
	network_label.text = _format("\n".join(network_lines), NETWORK_COLORS)
	network_label.visible = network_label.text != ""
	network_header.visible = network_name_label.visible or network_label.visible
	for row in keys_box.get_children():
		row.free()
	var rows: Array = content.get("Keys", [])
	for row in rows:
		keys_box.add_child(_make_key_row(row))
	keys_box.visible = not rows.is_empty()
	# Черта с именем сети сама отделяет клавиши, если под ней ничего нет
	keys_line.visible = keys_box.visible and (network_label.visible or body_label.visible and not network_header.visible)

# Строки в BBCode: проблемы красным или жёлтым, подпись до «: » бледнее, числа ярче
func _format(source: String, colors: Array[Color], is_first_main: bool = false) -> String:
	if source == "":
		return ""
	var lines: PackedStringArray = []
	for line in source.split("\n"):
		lines.append(_format_line(line, MAIN_LINE_COLORS if is_first_main and lines.is_empty() else colors))
	return "\n".join(lines)

func _format_line(line: String, colors: Array[Color]) -> String:
	var escaped: String = line.replace("[", "[lb]")
	var problem_color: Color = _get_problem_color(line)
	if problem_color != Color.TRANSPARENT:
		return _colored(escaped, problem_color)
	if line == "Idle":
		return _colored(escaped, colors[2])
	var label_part: String = ""
	var colon: int = escaped.find(": ")
	if colon != -1:
		var label_text: String = escaped.substr(0, colon + 1)
		label_part = _icon_tag(LABEL_ICONS[label_text]) if LABEL_ICONS.has(label_text) else _colored(label_text, colors[2])
		escaped = escaped.substr(colon + 1)
	# Слова-иконки сначала становятся метками без цифр, иначе раскраска чисел задела бы размер картинки
	escaped = word_icon_regex.sub(escaped, "{$1} ", true)
	escaped = number_regex.sub(escaped, "[color=#%s]$0[/color]" % colors[1].to_html(false), true)
	for word in WORD_ICONS:
		escaped = escaped.replace("{%s}" % word, _icon_tag(WORD_ICONS[word]))
	return label_part + _colored(escaped, colors[0])

func _icon_tag(icon: String) -> String:
	return ICON_TAG % icon

func _get_problem_color(line: String) -> Color:
	if line.begins_with("No ") or line.begins_with("Not "):
		return BAD_COLOR
	for word in WARN_WORDS:
		if line.contains(word):
			return WARN_COLOR
	# Машине не хватает энергии
	if line.begins_with("Power ") and not line.begins_with("Power 100%"):
		return WARN_COLOR
	return Color.TRANSPARENT

func _colored(source: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), source]

# Ряд клавиш: значок клавиши, рядом действие
func _make_key_row(row: Array) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	for n in row.size():
		if n > 0:
			var gap: Control = Control.new()
			gap.custom_minimum_size.x = 8.0
			box.add_child(gap)
		var key: PanelContainer = PanelContainer.new()
		key.mouse_filter = MOUSE_FILTER_IGNORE
		key.add_theme_stylebox_override("panel", key_style)
		# Буква на клавише без обводки: шрифт и размер — из темы
		var key_label: Label = Label.new()
		key_label.text = row[n][0]
		key.add_child(key_label)
		box.add_child(key)
		var action: Label = Label.new()
		action.text = row[n][1]
		action.label_settings = TEXT_SETTINGS
		action.modulate = TEXT_COLOR
		box.add_child(action)
	return box
