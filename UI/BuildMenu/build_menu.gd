extends Control

# Меню построек внизу экрана, как в Captain of Industry. Вкладки — Database.build_categories, у каждой
# в углу её цифра: 1–9 открывают вкладку, та же цифра закрывает, другая — переключает. Над открытой
# вкладкой вырастает трей — одна строка иконок построек (Category) без подписей: название, размер и цена
# «есть / нужно» — в подсказке, на что не хватает материалов — иконка бледнее. Щелчок по иконке включает
# стройку (цена списывается при установке: buildings.gd can_pay / _pay), трей остаётся открытым, выбранная
# постройка обведена уголками. Esc сначала отменяет стройку, потом закрывает трей. Связь с остальным —
# EventBus и Database. Вкладки и постройки закрытых эр не видны (Database.is_item_open), цифры идут
# по видимым вкладкам; открылась эра — меню перестраивается

const TAB_SIZE: Vector2 = Vector2(110, 30)
const TAB_PADDING: float = 10.0
const TAB_ICON: float = 24.0
const TAB_ICON_GAP: float = 6.0
const TAB_ALPHA: float = 0.85
# За сколько секунд вкладка светлеет под курсором
const TAB_FADE: float = 0.1
const GAP: float = 8.0
const TILE: float = 40.0
const TILE_GAP: float = 4.0
const TRAY_PAD: float = 6.0
const TIP_WIDTH: float = 280.0
const OPEN_TIME: float = 0.1
const TILE_DELAY: float = 0.02
const REFRESH_TIME: float = 0.5
const FADED: Color = Color(0.5, 0.5, 0.56, 0.75)

# Открытая вкладка, -1 — видны только вкладки
var active: int = -1
var tabs_layer: Control = null
var tray: Control = null
var tip: Control = null
var hovered: String = ""
# Иконки открытой вкладки: постройка -> {Tile, Icon, Corners}
var cards: Dictionary = {}
# Вид кнопок вкладок для наведения и нажатия: панель, стиль, цвет, слой содержимого, грани
var tab_looks: Dictionary[int, Dictionary] = {}
var refresh_timer: float = 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_rebuild)
	EventBus.map_view_changed.connect(func(is_map: bool) -> void: visible = not is_map)
	EventBus.build_mode_changed.connect(func(_item: String) -> void: _update_selection())
	EventBus.stage_opened.connect(func(_stage: String) -> void: _rebuild())
	_rebuild()

func _process(delta: float) -> void:
	if active == -1:
		return
	refresh_timer += delta
	if refresh_timer >= REFRESH_TIME:
		refresh_timer = 0.0
		_update_costs()
		_show_tip()

# Esc при открытом трее: сначала отменяет стройку, потом закрывает трей — раньше, чем откроется меню паузы
func _input(event: InputEvent) -> void:
	if active == -1 or not event.is_action_pressed("ui_cancel"):
		return
	if GameManager.buildings and GameManager.buildings.build_item != "":
		GameManager.buildings.set_build_item("")
	else:
		toggle(active)
	get_viewport().set_input_as_handled()

# 1–9 (или назначенные клавиши): открыть вкладку с этим номером (та же — закрыть)
func _unhandled_input(event: InputEvent) -> void:
	if GameManager.is_typing():
		return
	var shown: Array[int] = get_visible_categories()
	for place in mini(shown.size(), 9):
		if not event.is_action_pressed("build_tab_%d" % (place + 1)):
			continue
		var index: int = shown[place]
		toggle(index)
		if tab_looks.has(index):
			UiJuice.press(tab_looks[index]["Tab"])
		get_viewport().set_input_as_handled()
		return

func is_open() -> bool:
	return active != -1

# Открыть вкладку или закрыть её, если она уже открыта
func toggle(index: int) -> void:
	active = -1 if active == index else index
	hovered = ""
	_rebuild()
	if tray:
		_animate_tray()

# Выбрать постройку для стройки — как щелчок по иконке. Трей остаётся открытым
func select(item: String) -> void:
	EventBus.build_mode_requested.emit(item)

func get_category_items(index: int) -> Array[String]:
	var result: Array[String] = []
	var category: String = Database.build_categories[index][0]
	for item in Database.items:
		if Database.items[item].get("Category", "") == category and Database.is_item_open(item):
			result.append(item)
	return result

# Вкладки, в которых есть хоть одна открытая постройка: индексы Database.build_categories по порядку
func get_visible_categories() -> Array[int]:
	var result: Array[int] = []
	for index in Database.build_categories.size():
		if not get_category_items(index).is_empty():
			result.append(index)
	return result

func can_afford(item: String) -> bool:
	return GameManager.buildings != null and GameManager.buildings.can_pay(item)

func _get_amount(item: String) -> int:
	if GameManager.player == null or GameManager.player.inventory == null:
		return 0
	return GameManager.player.inventory.get_amount(item)

func _get_build_item() -> String:
	return GameManager.buildings.build_item if GameManager.buildings else ""

# ---------- вид ----------

func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	cards.clear()
	tray = null
	tip = null
	tab_looks.clear()
	tabs_layer = Control.new()
	tabs_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tabs_layer)
	var shown: Array[int] = get_visible_categories()
	if active != -1 and not shown.has(active):
		active = -1
	var count: int = shown.size()
	# Ширина вкладки — по самому длинному названию, с отступами по краям
	var text_width: float = 0.0
	for index in shown:
		text_width = maxf(text_width, _text_width(Database.build_categories[index][0]))
	var tab_width: float = maxf(TAB_SIZE.x, TAB_PADDING * 2.0 + TAB_ICON + TAB_ICON_GAP + text_width)
	var bar_width: float = count * (tab_width + GAP) - GAP
	var left: float = roundf((size.x - bar_width) / 2.0)
	var top: float = size.y - TAB_SIZE.y - 10.0
	for place in count:
		_make_tab(Rect2(left + place * (tab_width + GAP), top, tab_width, TAB_SIZE.y), shown[place], place)
	if active != -1:
		var at: int = shown.find(active)
		_build_tray(Rect2(left + at * (tab_width + GAP), top, tab_width, TAB_SIZE.y), at == 0, at == count - 1)

func _text_width(text: String) -> float:
	var settings: LabelSettings = load("res://UI/Theme/text.tres")
	return settings.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, settings.font_size).x

# Кнопка вкладки — отдельная парящая плашка: полупрозрачная, со скруглением и тонкой рамкой, иконка
# с названием по центру, цифра — на верхней кромке слева. Под курсором плавно светлеет; при нажатии
# содержимое опускается на пиксель, вкладка переключается при отпускании. Открытая — с оранжевой рамкой
# index — вкладка в Database.build_categories, place — её место среди видимых (цифра на вкладке)
func _make_tab(rect: Rect2, index: int, place: int) -> void:
	var is_active: bool = index == active
	var bg: Color = UiStyle.NAVY_2 if is_active else UiStyle.NAVY_1
	var tab: Panel = Panel.new()
	tab.position = rect.position
	tab.size = rect.size
	tab.pivot_offset = rect.size / 2.0
	var style: StyleBoxFlat = UiStyle.floating_style(bg, TAB_ALPHA, UiStyle.ORANGE if is_active else UiStyle.DIVIDER)
	tab.add_theme_stylebox_override("panel", style)
	tabs_layer.add_child(tab)
	# Содержимое — на отдельном слое, его и опускаем при нажатии
	var face: Control = Control.new()
	face.size = rect.size
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab.add_child(face)
	var category: Array = Database.build_categories[index]
	var text: String = category[0]
	# Белый значок темы; нет его (вкладка из мода) — иконка постройки
	var theme_icon: String = category[2] if category.size() > 2 and UiIcons.has_icon(category[2]) else ""
	var icon_size: float = UiIcons.SIZE if theme_icon != "" else TAB_ICON
	var group_left: float = roundf((rect.size.x - icon_size - TAB_ICON_GAP - _text_width(text)) / 2.0)
	var middle: float = rect.size.y / 2.0
	var color: Color = UiStyle.WHITE if is_active else UiStyle.LIGHT
	if theme_icon != "":
		UiIcons.make_icon(face, theme_icon, Vector2(group_left, roundf(middle - icon_size / 2.0)), color)
	else:
		UiStyle.make_icon(face, category[1], Rect2(group_left, roundf(middle - TAB_ICON / 2.0), TAB_ICON, TAB_ICON))
	var label: Label = UiStyle.make_label(face, text, Vector2(group_left + icon_size + TAB_ICON_GAP, roundf(middle - TAB_ICON / 2.0)), color)
	label.size = Vector2(_text_width(text), TAB_ICON)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if place < 9:
		var key: Panel = Panel.new()
		key.position = Vector2(6, -8)
		key.size = Vector2(14, 12)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key.add_theme_stylebox_override("panel", UiStyle.floating_style(UiStyle.ORANGE.darkened(0.4) if is_active else UiStyle.NAVY_2, 1.0))
		tab.add_child(key)
		var key_label: Label = UiStyle.make_label(key, str(place + 1), Vector2(0, -3), UiStyle.WHITE if is_active else UiStyle.LIGHT)
		key_label.size = Vector2(14, 16)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tab_looks[index] = {Tab = tab, Style = style, Bg = Color(bg, TAB_ALPHA), Face = face, Pressed = false, Hovered = false}
	tab.gui_input.connect(_on_tab_input.bind(index))
	tab.mouse_entered.connect(_update_tab_look.bind(index))
	tab.mouse_exited.connect(_update_tab_look.bind(index))
	_update_tab_look(index)

func _update_tab_look(index: int) -> void:
	var look: Dictionary = tab_looks[index]
	var tab: Panel = look["Tab"]
	var is_hovered: bool = tab.get_global_rect().has_point(tab.get_global_mouse_position())
	look["Face"].position.y = 1.0 if look["Pressed"] and is_hovered else 0.0
	if is_hovered == look["Hovered"]:
		return
	look["Hovered"] = is_hovered
	var bg: Color = look["Bg"]
	var target: Color = Color(bg.lightened(0.2), 0.95) if is_hovered else bg
	tab.create_tween().tween_property(look["Style"], "bg_color", target, TAB_FADE)

# Трей над своей вкладкой, иконки построек в одну строку. У первой вкладки прижат к её левому краю,
# у последней — к правому, у остальных — по центру; за экран не вылезает
func _build_tray(tab_rect: Rect2, is_first: bool, is_last: bool) -> void:
	var items: Array[String] = get_category_items(active)
	var width: float = maxf(items.size(), 1) * (TILE + TILE_GAP) - TILE_GAP + TRAY_PAD * 2.0
	var height: float = TILE + TRAY_PAD * 2.0
	var x: float = tab_rect.get_center().x - width / 2.0
	if is_first:
		x = tab_rect.position.x
	elif is_last:
		x = tab_rect.end.x - width
	tray = Panel.new()
	tray.position = Vector2(roundf(clampf(x, 4.0, size.x - width - 4.0)), tab_rect.position.y - height - 8.0)
	tray.size = Vector2(width, height)
	tray.add_theme_stylebox_override("panel", UiStyle.floating_style())
	add_child(tray)
	for index in items.size():
		var item: String = items[index]
		var tile: Panel = UiStyle.make_slot(tray, Rect2(TRAY_PAD + index * (TILE + TILE_GAP), TRAY_PAD, TILE, TILE))
		tile.pivot_offset = Vector2(TILE, TILE) / 2.0
		var icon: TextureRect = UiStyle.make_icon(tile, item, Rect2(4, 4, TILE - 8, TILE - 8))
		var hover_frame: Panel = UiJuice.make_hover_frame(tile, Rect2(Vector2.ZERO, Vector2(TILE, TILE)))
		cards[item] = {Tile = tile, Icon = icon, Corners = _make_corners(tile, Rect2(-2, -2, TILE + 4, TILE + 4))}
		tile.gui_input.connect(_on_card_input.bind(item))
		tile.mouse_entered.connect(func() -> void:
			hover_frame.visible = true
			UiJuice.hover(tile, true)
			_hover(item))
		tile.mouse_exited.connect(func() -> void:
			hover_frame.visible = false
			UiJuice.hover(tile, false)
			if hovered == item:
				_hover(""))
	_update_costs()
	_update_selection()

# Трей вырастает из вкладки, иконки выскакивают по очереди
func _animate_tray() -> void:
	tray.pivot_offset = Vector2(0, tray.size.y)
	tray.scale = Vector2(1.0, 0.4)
	tray.modulate.a = 0.0
	var tween: Tween = tray.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(tray, "scale", Vector2.ONE, OPEN_TIME)
	tween.tween_property(tray, "modulate:a", 1.0, OPEN_TIME)
	var index: int = 0
	for item in cards:
		var tile: Panel = cards[item]["Tile"]
		tile.scale = Vector2(0.6, 0.6)
		tile.create_tween().tween_property(tile, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(OPEN_TIME * 0.5 + index * TILE_DELAY)
		index += 1

# Уголки выбранной постройки: оранжевые, с тёмной обводкой
func _make_corners(parent: Control, rect: Rect2) -> Control:
	var corners: Control = Control.new()
	corners.position = rect.position
	corners.size = rect.size
	corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corners.visible = false
	parent.add_child(corners)
	var arm: float = 8.0
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var origin: Vector2 = corner * rect.size
		var sign_x: float = 1.0 if corner.x == 0.0 else -1.0
		var sign_y: float = 1.0 if corner.y == 0.0 else -1.0
		for part in [Vector2(arm * sign_x, 2.0 * sign_y), Vector2(2.0 * sign_x, arm * sign_y)]:
			var line: ColorRect = ColorRect.new()
			line.position = Rect2(origin, part).abs().position
			line.size = Rect2(origin, part).abs().size
			line.color = UiStyle.ORANGE
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			corners.add_child(line)
	return corners

# На что не хватает материалов — иконка бледнее
func _update_costs() -> void:
	for item in cards:
		cards[item]["Icon"].modulate = Color.WHITE if can_afford(item) else FADED

# Выбранная для стройки постройка — в уголках
func _update_selection() -> void:
	var build_item: String = _get_build_item()
	for item in cards:
		cards[item]["Corners"].visible = item == build_item

func _hover(item: String) -> void:
	hovered = item
	_show_tip()

# Подсказка над иконкой: название, описание, размер и цена «есть / нужно»
func _show_tip() -> void:
	if tip:
		tip.queue_free()
		tip = null
	if hovered == "" or tray == null or not cards.has(hovered):
		return
	var cost: Dictionary = Database.get_build_cost(hovered)
	var description: String = Database.items[hovered].get("Description", "")
	var footprint: Vector2i = Database.get_building_size(hovered)
	var height: float = 66.0 + cost.size() * 20.0
	var tile: Panel = cards[hovered]["Tile"]
	var x: float = clampf(tray.position.x + tile.position.x + TILE / 2.0 - TIP_WIDTH / 2.0, 4.0, size.x - TIP_WIDTH - 4.0)
	tip = UiStyle.make_panel(self, Rect2(x, tray.position.y - height - 6.0, TIP_WIDTH, height))
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.make_icon(tip, hovered, Rect2(8, 6, 32, 32))
	UiStyle.make_label(tip, hovered, Vector2(46, 4), UiStyle.WHITE, true)
	UiStyle.make_label(tip, "%dx%d" % [footprint.x, footprint.y], Vector2(46, 24), UiStyle.STEEL)
	var line: Label = UiStyle.make_label(tip, description, Vector2(10, 42), UiStyle.LIGHT)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.size = Vector2(TIP_WIDTH - 20.0, 16)
	var y: float = 62.0
	for ingredient in cost:
		var have: int = _get_amount(ingredient)
		UiStyle.make_icon(tip, ingredient, Rect2(10, y, 16, 16))
		UiStyle.make_label(tip, ingredient, Vector2(30, y), UiStyle.WHITE)
		var amount: Label = UiStyle.make_label(tip, "%d/%d" % [have, cost[ingredient]], Vector2(180, y), UiStyle.GREEN if have >= cost[ingredient] else UiStyle.RED)
		amount.size = Vector2(90, 16)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 20.0

func _on_tab_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseMotion and tab_looks[index]["Pressed"]:
		_update_tab_look(index)
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	tab_looks[index]["Pressed"] = event.pressed
	_update_tab_look(index)
	if not event.pressed and Rect2(Vector2.ZERO, tab_looks[index]["Tab"].size).has_point(event.position):
		toggle(index)

# Щелчок по иконке: пружинка и стройка; не хватает материалов — покачивание
func _on_card_input(event: InputEvent, item: String) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	var tile: Panel = cards[item]["Tile"]
	if not can_afford(item):
		UiJuice.shake(tile)
		return
	UiJuice.press(tile)
	select(item)
