extends MarginContainer

# Подсказка у курсора: предмет в инвентаре, постройка или объект в мире.
# Части: картинка и название (у машин на картинке огонёк состояния, как на спрайте), состояние,
# блок сетей (имя сети — на разделительной черте) и клавиши значками.
# Часть слов в тексте заменяется иконками: энергия, склад, сеть, вода, пар, батареи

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
const TRANSFER_KEYS: Array = [["LMB", "all"], ["RMB", "half"], ["Ctrl", "one"], ["Wheel", "one"]]
# Иконки 7x7 вдвое крупнее: пиксель иконки — как пиксель буквы заголовка (18 / 9 пикселей в em)
const ICON_TAG: String = "[img=14x14]res://UI/Tooltip/Icons/%s.png[/img]"
# Подпись «Energy:» целиком становится иконкой, а слово «Water» и т.п. — только перед числом
const LABEL_ICONS: Dictionary = {"Energy:": "energy", "Storage:": "storage", "Network:": "network"}
const WORD_ICONS: Dictionary = {"Water": "water", "Steam": "steam", "Batteries": "battery"}

@onready var icon_rect: TextureRect = get_node("%Icon")
@onready var led_badge: ColorRect = get_node("%LedOutline")
@onready var led: ColorRect = get_node("%Led")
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
var world_hover_key: String = ""
var world_hover_time: float = 0.0

func _ready() -> void:
	visible = false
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
		if world_hover_time < 2.0:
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
	# Огонёк мигает вместе с машиной, поэтому его цвет обновляется каждый кадр
	led_badge.visible = content.has("Led")
	if led_badge.visible:
		led.color = content["Led"]
	var new_text: String = _get_plain_text(content)
	if new_text != text:
		text = new_text
		_show(content)
	reset_size()
	var screen_size: Vector2 = get_viewport_rect().size
	var tooltip_pos: Vector2 = get_viewport().get_mouse_position() + Vector2(18.0, 18.0)
	if world_hover_key != "":
		tooltip_pos = world_anchor - Vector2(size.x / 2.0, size.y + 8.0)
	tooltip_pos.x = minf(tooltip_pos.x, screen_size.x - size.x - 4.0)
	tooltip_pos.y = minf(tooltip_pos.y, screen_size.y - size.y - 4.0)
	position = tooltip_pos.round()

# Содержимое: Title, Icon, Body (строки состояния), Network, Keys (ряды пар [клавиша, действие]), Led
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
		var item: String = slot.get_item_name()
		var drop_key: String = _key("drop_item")
		if GameManager.storage_panel.is_open() or GameManager.disk_workbench_panel.has_disk():
			return _get_item_content(item, [TRANSFER_KEYS, [["Drag", "move / throw"], [drop_key, "drop"], ["Ctrl+" + drop_key, "stack"]]])
		var keys: Array = [[["Drag", "throw"], [drop_key, "drop"], ["Ctrl+" + drop_key, "drop stack"]]]
		if Database.items[item]["Type"] == "Building":
			keys.push_front([["LMB", "build"]])
		return _get_item_content(item, keys)
	var stored_item: String = GameManager.storage_panel.get_hovered_item()
	if stored_item == "":
		stored_item = GameManager.disk_workbench_panel.get_hovered_item()
	if stored_item != "":
		return _get_item_content(stored_item, [TRANSFER_KEYS, [["Drag", "move / throw"], [_key("drop_item"), "drop"]]])
	var bench: Dictionary = GameManager.disk_workbench_panel.get_hovered()
	if bench.has("Hint"):
		return {Title = bench["Title"], Body = bench["Hint"]}
	if not bench.is_empty():
		return _get_item_content(bench["Item"], [[["LMB", bench["Action"]]]])

	var buildings: Node2D = GameManager.buildings
	if GameManager.is_mouse_over_ui() or buildings.build_item != "":
		return {}
	var cell: Vector2i = buildings.get_mouse_cell()
	# Свои постройки видно издалека, а ресурсы — только в пределах дотягивания,
	# чтобы подсказка не работала как радар
	var is_near: bool = GameManager.is_in_reach(buildings.terrain.map_to_local(cell))
	var building: Building = buildings.get_building(cell)
	if building and is_near:
		var status: String = (building as Machine).get_status_text().get_slice("\n", 0) if building is Machine else ""
		var content: Dictionary = {Title = building.item_name, Icon = Database.get_item_icon(building.item_name), Body = status}
		if building is Machine:
			content["Led"] = (building as Machine).get_led_color()
		content["Keys"] = [[[_key("interact"), "use"], [_key("dismantle"), "dismantle"]]] if building.can_interact() else [[[_key("dismantle"), "dismantle"]]]
		var anchor: Vector2 = building.global_position - Vector2(0, building.size.y * 8.0 + 18.0)
		return _with_world_anchor(content, "building:%s:%s" % [building.cell, building.item_name], anchor)
	var world: Node2D = buildings.get_parent()
	var object_cell: Vector2i = world.get_object_cell_at_mouse(world.get_global_mouse_position())
	var object: String = world.get_object_at(object_cell)
	var can_hit: bool = object_cell != Vector2i(-1, -1) and world.is_in_hit_reach(object_cell)
	if object != "" and can_hit:
		var content: Dictionary = {Title = object, Keys = [[["LMB", "break"]]]}
		var max_health: float = Database.objects[object].get("Health", 1)
		var health: float = world.get_object_health(object_cell)
		if health < max_health:
			content["Body"] = "Health: %d / %d" % [ceili(health), roundi(max_health)]
		var world_pos: Vector2 = world.gather_layer.to_global(world.gather_layer.map_to_local(object_cell)) - Vector2(world.gather_layer.get_cell_tile_data(object_cell).texture_origin)
		return _with_world_anchor(content, "object:%s:%s" % [object_cell, object], world_pos + Vector2(0, -24))
	var deposits: Deposits = world.deposits
	if is_near and object == "" and object_cell == cell and deposits and deposits.get_deposit(cell) != "":
		var drop: String = deposits.get_drop(cell)
		var world_pos: Vector2 = deposits.to_global(deposits.map_to_local(cell))
		var content: Dictionary = {Title = deposits.get_deposit(cell), Icon = Database.get_item_icon(drop), Body = "Unlimited"}
		if can_hit and GameManager.player.inventory.get_free_space(drop) <= 0:
			content["Body"] = "Inventory full"
		elif can_hit:
			content["Keys"] = [[["LMB", "mine"]]]
		return _with_world_anchor(content, "deposit:%s" % cell, world_pos + Vector2(0, -18))
	return {}

func _with_world_anchor(content: Dictionary, key: String, world_pos: Vector2) -> Dictionary:
	content["WorldKey"] = key
	content["WorldAnchor"] = Vector2(get_viewport().get_canvas_transform() * world_pos)
	return content

# Клавиша действия из раскладки игрока — подсказка не врёт после переназначения
func _key(action: String) -> String:
	return GameManager.settings.get_binding_text(action)

# Предмет в инвентаре или окне. У дисков ниже названия — заполнение, фильтр и содержимое
func _get_item_content(item: String, keys: Array) -> Dictionary:
	var content: Dictionary = {Title = item, Icon = Database.get_item_icon(item), Keys = keys}
	if GameManager.disks.is_disk(item):
		content["Body"] = GameManager.disks.get_info(item)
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
