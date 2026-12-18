extends Control

signal slot_selected(index: int)
signal mode_changed(mode: String)

const TITLES_RU := {"Mining": "Добыча", "Logistics": "Логистика", "Production": "Станки", "Power": "Энергия", "Base": "База"}
const FADED := Color(0.63, 0.63, 0.72, 0.83)
const TIP_WIDTH := 252.0
const BUILD_COLOR := Color("62d4d0")
# Слот 24×24 при масштабе 2×. По две клетки поля с каждой стороны.
const ICON_CANVAS := 24
const MODE_ICONS := {
	"build_catalog": [
		"...........XXX......",
		".........XXXXXX.....",
		"........XXXXXXXX....",
		".......XXXXXXXXXX...",
		"......XXXXXXXXXXXX..",
		".....XXX..XXXXXXXXX.",
		"....XXX....XXXXXXXXX",
		"....XX.....XXXXXXXXX",
		"....X.....XXXXXXXXXX",
		".........XXXXX.XXXX.",
		"........XXXXX...XX..",
		".......XXXXX........",
		"......XXXXX.........",
		".....XXXXX..........",
		"....XXXXX...........",
		"...XXXXX............",
		"..XXXXX.............",
		".XXXXX..............",
		"XXXXX...............",
		".XXX................"
	],
	"inventory": [
		".......XXXXXX.......",
		"......XXXXXXXX......",
		"......XX....XX......",
		"....XXXXXXXXXXXX....",
		"...XXXXXXXXXXXXXX...",
		"..XXX..........XXX..",
		"..XX............XX..",
		"..XX..XXXXXXXX..XX..",
		"..XX..XXXXXXXX..XX..",
		"..XX............XX..",
		"XXXX............XXXX",
		"XXXX..XXXXXXXX..XXXX",
		"XX.X.XXXXXXXXXX.X.XX",
		"XX.X.XX......XX.X.XX",
		"XX.X.XXXXXXXXXX.X.XX",
		"XX.X.XX......XX.X.XX",
		"XXXX.XX......XX.XXXX",
		".XXX.XX......XX.XXX.",
		"...XXXXXXXXXXXXXX...",
		"....XXXXXXXXXXXX...."
	],
	"dismantle": [
		"..XX............XX..",
		".XXXX..........XXXX.",
		"XXXXXX........XXXXXX",
		"XXXXXXX......XXXXXXX",
		".XXXXXXX....XXXXXXX.",
		"..XXXXXXX..XXXXXXX..",
		"...XXXXXXXXXXXXXX...",
		"....XXXXXXXXXXXX....",
		".....XXXXXXXXXX.....",
		"......XXXXXXXX......",
		"......XXXXXXXX......",
		".....XXXXXXXXXX.....",
		"....XXXXXXXXXXXX....",
		"...XXXXXXXXXXXXXX...",
		"..XXXXXXX..XXXXXXX..",
		".XXXXXXX....XXXXXXX.",
		"XXXXXXX......XXXXXXX",
		"XXXXXX........XXXXXX",
		".XXXX..........XXXX.",
		"..XX............XX.."
	]
}

var _hotbar_textures: Dictionary[String, Texture2D] = {}

var active := -1
var _map_visible := false
var bar: HBoxContainer
var slots: Array[Button] = []
var modes := {}
var cards := {}
var catalog: PanelContainer
var tip: Control
var hovered := ""
var hovered_tile: Button
var model: RefCounted
@onready var drop_area: Control = $"../HotbarDrop"
var unlocks := preload("res://UI/BuildMenu/build_unlocks.gd").new()

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	add_child(unlocks)
	drop_area.set_drag_forwarding(Callable(), _can_discard, _discard)
	model = GameManager.player.hotbar
	model.changed.connect(_rebuild)
	GameManager.settings.bindings_changed.connect(_rebuild)
	EventBus.stage_opened.connect(func(_stage: String) -> void: _rebuild())
	EventBus.inventory_changed.connect(_update_costs)
	EventBus.build_mode_changed.connect(_on_build)
	EventBus.map_view_changed.connect(func(on: bool) -> void:
		_map_visible = on
		_sync_visibility())
	GameManager.player_inventory_ui.visibility_changed.connect(_sync_visibility)
	_rebuild()
	_sync_visibility()

func _sync_visibility() -> void:
	visible = not _map_visible and not GameManager.is_modal_ui_open() and not GameManager.player_inventory_ui.visible
	if not visible and (is_open() or GameManager.buildings.demolishing):
		_cancel()

func _process(_delta: float) -> void:
	_sync_visibility()
	if not visible and tip:
		_clear_tip()
	if tip and get_viewport().gui_is_dragging():
		_clear_tip()

func _input(event: InputEvent) -> void:
	if not visible or GameManager.is_modal_ui_open() or GameManager.is_typing():
		return
	var right: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	if right or event.is_action_pressed("ui_cancel"):
		if get_viewport().gui_is_dragging():
			get_viewport().gui_cancel_drag()
			get_viewport().set_input_as_handled()
			return
		if right:
			for i in slots.size():
				if slots[i].get_global_rect().has_point(event.position):
					_clear_slot(i)
					get_viewport().set_input_as_handled()
					return
		if is_open() or GameManager.buildings.demolishing or GameManager.buildings.build_item != "":
			_cancel()
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or GameManager.is_modal_ui_open() or GameManager.is_typing():
		return
	if event.is_action_pressed("build_catalog"):
		_mode("build_catalog")
	elif event.is_action_pressed("dismantle"):
		_mode("dismantle")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_open():
			_cancel()
		else:
			return
	else:
		for i in slots.size():
			if event.is_action_pressed("build_tab_%d" % (i + 1)):
				_pick(i)
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()

func _cancel() -> void:
	active = -1
	catalog.hide()
	_clear_tip()
	GameManager.buildings.demolishing = false
	if GameManager.buildings.build_item != "":
		EventBus.build_mode_requested.emit("")
	_update_selection()

func _mode(action: String) -> void:
	var close: bool = (action == "build_catalog" and is_open()) or (action == "dismantle" and GameManager.buildings.demolishing)
	_cancel()
	if close:
		mode_changed.emit("")
		return
	match action:
		"build_catalog":
			toggle(0)
		"inventory":
			GameManager.player_inventory_ui.set_expanded(true)
		"dismantle":
			GameManager.buildings.demolishing = true
	_update_selection()
	mode_changed.emit(action)

func is_open() -> bool:
	return active != -1

func toggle(index: int) -> void:
	active = -1 if active == index else index
	catalog.visible = is_open()
	_clear_tip()
	_update_selection()

func _pick(index: int) -> void:
	var item: String = model.get_item(index)
	slot_selected.emit(index)
	if item == "":
		var tile := slots[index]
		var pulse := UiStyle.make_frame(tile, Rect2(Vector2.ZERO, tile.size), BUILD_COLOR, 2)
		var tween := pulse.create_tween()
		tween.tween_property(pulse, "modulate:a", 0.0, 0.28)
		tween.tween_callback(pulse.queue_free)
	else:
		_choose(item, slots[index])

func _choose(item: String, tile: Button) -> void:
	var same: bool = GameManager.buildings.build_item == item
	var affordable := can_afford(item)
	if not affordable and is_open():
		UiJuice.shake(tile)
		return
	_cancel()
	if not affordable:
		UiJuice.shake(tile)
	elif not same:
		select(item)

func select(item: String) -> void:
	if Database.is_item_open(item) and can_afford(item):
		EventBus.build_mode_requested.emit(item)

func _on_build(item: String) -> void:
	if item != "":
		GameManager.buildings.demolishing = false
	_update_selection()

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

func _center(bottom: float) -> CenterContainer:
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	center.grow_vertical = GROW_DIRECTION_BEGIN
	center.offset_bottom = -bottom
	center.offset_top = -bottom
	center.mouse_filter = MOUSE_FILTER_IGNORE
	return center

func _rebuild() -> void:
	_clear_tip()
	for child in get_children():
		if child == unlocks:
			continue
		child.hide()
		child.queue_free()
	cards.clear()
	slots.clear()
	modes.clear()
	bar = HBoxContainer.new()
	bar.mouse_filter = MOUSE_FILTER_STOP
	_center(12).add_child(bar)
	_make_mode("inventory", "Инвентарь", "Inventory")
	_make_mode("build_catalog", "Постройки", "Buildings")
	_gap()
	for i in model.SIZE:
		var tile := _button(bar, 48)
		slots.append(tile)
		var item: String = model.get_item(i)
		if item != "":
			_item(tile, item, 48)
		_key(tile, "build_tab_%d" % (i + 1))
		tile.pressed.connect(_pick.bind(i))
		tile.set_drag_forwarding(_drag.bind(item, i), _can_drop, _drop.bind(i))
	_gap()
	_make_mode("dismantle", "Снос", "Dismantle")
	catalog = PanelContainer.new()
	var frame := UiStyle.floating_style(UiStyle.NAVY_1, 0.98, UiStyle.STEEL)
	frame.set_content_margin_all(8)
	catalog.add_theme_stylebox_override("panel", frame)
	catalog.mouse_filter = MOUSE_FILTER_STOP
	_center(70).add_child(catalog)
	var categories := VBoxContainer.new()
	catalog.add_child(categories)
	for index in get_visible_categories():
		var row := HBoxContainer.new()
		categories.add_child(row)
		var header := Control.new()
		header.custom_minimum_size.x = 127
		row.add_child(header)
		var data: Array = Database.build_categories[index]
		UiIcons.make_icon(header, data[2], Vector2(3, 11), UiStyle.ORANGE)
		UiStyle.make_label(header, GameManager.settings.menu_text(TITLES_RU[data[0]], data[0]), Vector2(29, 11))
		var grid := GridContainer.new()
		grid.columns = 7
		row.add_child(grid)
		for item in get_category_items(index):
			var tile := _button(grid, 40)
			_item(tile, item, 40)
			cards[item] = tile
			tile.pressed.connect(_choose.bind(item, tile))
			tile.set_drag_forwarding(_drag.bind(item), Callable(), Callable())
	catalog.visible = is_open()
	_update_costs()
	_update_selection()

func _gap() -> void:
	var space := Control.new()
	space.custom_minimum_size.x = 4
	bar.add_child(space)

func _button(parent: Control, side: int) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2.ONE * side
	tile.focus_mode = FOCUS_NONE
	tile.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	parent.add_child(tile)
	tile.mouse_exited.connect(func() -> void:
		if hovered_tile == tile:
			_clear_tip())
	return tile

func _key(tile: Button, action: String) -> void:
	var key := UiStyle.make_keycap(tile, action)
	key.name = "Key"
	key.mouse_filter = MOUSE_FILTER_IGNORE
	key.scale = Vector2.ONE * minf(1.0, 48.0 / key.size.x)
	key.position = (tile.custom_minimum_size - key.size * key.scale).floor()

func _make_mode(action: String, ru: String, en: String) -> void:
	var inventory := action == "inventory"
	var tile := _button(self as Control if inventory else bar as Control, 48)
	modes[action] = tile
	if inventory:
		tile.set_anchors_preset(PRESET_BOTTOM_LEFT)
		tile.position = Vector2(UiStyle.HUD_CORNER.x, size.y - 60)
	var color := UiStyle.LIGHT if inventory else (BUILD_COLOR if action == "build_catalog" else UiStyle.RED)
	if not _hotbar_textures.has(action):
		_hotbar_textures[action] = _centered_texture(UiStyle.make_pixel_texture(PackedStringArray(MODE_ICONS[action]), color).get_image())
	_hotbar_icon(tile, _hotbar_textures[action])
	_key(tile, action)
	tile.pressed.connect(_mode.bind(action))
	tile.mouse_entered.connect(func() -> void:
		_clear_tip()
		hovered_tile = tile
		tip = UiStyle.make_panel(self, Rect2(tile.global_position + Vector2(0 if inventory else -40, -36), Vector2(132, 30)))
		tip.mouse_filter = MOUSE_FILTER_IGNORE
		UiStyle.make_label(tip, GameManager.settings.menu_text(ru, en), Vector2(8, 6)))

func _centered_texture(art: Image) -> ImageTexture:
	art.convert(Image.FORMAT_RGBA8)
	var canvas := Image.create(ICON_CANVAS, ICON_CANVAS, false, Image.FORMAT_RGBA8)
	canvas.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), Vector2i(Vector2(canvas.get_size() - art.get_size()) * 0.5))
	return ImageTexture.create_from_image(canvas)

func _hotbar_icon(tile: Button, texture: Texture2D) -> void:
	var icon := TextureRect.new()
	icon.name = "Image"
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = TEXTURE_FILTER_NEAREST
	icon.size = Vector2.ONE * ICON_CANVAS * 2
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(icon)

func _item(tile: Button, item: String, side: int) -> void:
	tile.set_meta("item", item)
	var icon: TextureRect
	if side == 48:
		icon = UiStyle.make_icon(tile, item, Rect2(0, 0, side, side))
		icon.expand_mode = TextureRect.EXPAND_KEEP_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	else:
		icon = UiStyle.make_icon(tile, item, Rect2((side - 32) / 2.0, 4, 32, 32))
	icon.name = "Image"
	tile.mouse_entered.connect(func() -> void:
		_clear_tip()
		hovered = item
		hovered_tile = tile
		_show_tip())

func _clear_slot(index: int) -> void:
	var item: String = model.get_item(index)
	if item != "" and item == GameManager.buildings.build_item:
		_cancel()
	model.clear_slot(index)

func _drag(_pos: Vector2, item: String, source := -1) -> Variant:
	if item == "":
		return null
	_clear_tip()
	var preview := Control.new()
	UiStyle.make_icon(preview, item, Rect2(-16, -16, 32, 32))
	set_drag_preview(preview)
	# Слой под всеми окнами принимает сброс только над свободной частью мира.
	drop_area.mouse_filter = MOUSE_FILTER_STOP
	return {"building": item, "source": source}

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and is_instance_valid(drop_area):
		drop_area.mouse_filter = MOUSE_FILTER_IGNORE

func _can_discard(_pos: Vector2, data: Variant) -> bool:
	return visible and _can_drop(_pos, data) and data.get("source", -1) >= 0 and model.get_item(data.source) == data.building

func _discard(_pos: Vector2, data: Variant) -> void:
	_clear_slot(data.source)

func _can_drop(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and cards.has(data.get("building", ""))

func _drop(_pos: Vector2, data: Variant, index: int) -> void:
	model.assign(index, data.building)

func _update_costs() -> void:
	for tile: Button in slots + cards.values():
		if tile.has_meta("item"):
			tile.get_node("Image").modulate = Color.WHITE if can_afford(tile.get_meta("item")) else FADED
	if hovered != "":
		_show_tip()

func _update_selection() -> void:
	for tile: Button in slots + cards.values():
		_style(tile, tile.has_meta("item") and tile.get_meta("item") == GameManager.buildings.build_item)
	for action in modes:
		match action:
			"build_catalog": _style(modes[action], is_open(), BUILD_COLOR)
			"dismantle": _style(modes[action], GameManager.buildings.demolishing, UiStyle.RED)
			_: _style(modes[action], false)

func _style(tile: Button, selected: bool, edge := UiStyle.ORANGE) -> void:
	var bg := UiStyle.NAVY_3 if selected else UiStyle.NAVY_1
	if edge == UiStyle.RED:
		bg = Color("582637") if selected else Color("30202e")
	elif edge == BUILD_COLOR:
		bg = Color("174252") if selected else Color("172e3d")
	var style := UiStyle.floating_style(bg, 0.97, edge if selected or edge != UiStyle.ORANGE else UiStyle.STEEL)
	style.set_border_width_all(2 if selected else 1)
	tile.add_theme_stylebox_override("normal", style)
	tile.add_theme_stylebox_override("hover", UiStyle.floating_style(bg.lightened(0.17), 1, edge if selected else UiStyle.WHITE))
	tile.add_theme_stylebox_override("pressed", UiStyle.floating_style(UiStyle.NAVY_3, 1, edge))

func _clear_tip() -> void:
	hovered = ""
	hovered_tile = null
	if tip:
		tip.queue_free()
		tip = null

func _show_tip() -> void:
	if tip:
		tip.queue_free()
		tip = null
	if hovered == "" or not hovered_tile or get_viewport().gui_is_dragging():
		return
	var cost: Dictionary = Database.get_build_cost(hovered)
	var footprint: Vector2i = Database.get_building_size(hovered)
	var height: float = 46.0 + cost.size() * 20.0
	var x := hovered_tile.global_position.x + 20 - TIP_WIDTH / 2
	var y_top := hovered_tile.global_position.y - height - 6
	if is_open():
		x = catalog.global_position.x + catalog.size.x + 8
		y_top = minf(hovered_tile.global_position.y, size.y - height - 72)
	tip = UiStyle.make_panel(self, Rect2(x, y_top, TIP_WIDTH, height))
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.make_icon(tip, hovered, Rect2(8, 6, 32, 32))
	UiStyle.make_label(tip, UiStyle.item_title(hovered), Vector2(46, 4), UiStyle.WHITE, true)
	UiStyle.make_label(tip, "%dx%d" % [footprint.x, footprint.y], Vector2(46, 24), UiStyle.STEEL)
	var y: float = 42.0
	for ingredient in cost:
		var have: int = _get_amount(ingredient)
		UiStyle.make_icon(tip, ingredient, Rect2(10, y, 16, 16))
		UiStyle.make_label(tip, UiStyle.item_title(ingredient), Vector2(30, y), UiStyle.WHITE)
		var amount: Label = UiStyle.make_label(tip, "%d/%d" % [have, cost[ingredient]], Vector2(152, y), UiStyle.GREEN if have >= cost[ingredient] else UiStyle.RED)
		amount.size = Vector2(90, 16)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 20.0
