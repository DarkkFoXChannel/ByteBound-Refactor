extends Control

const Model = preload("res://Entities/Player/Inventory/player_inventory_list.gd")
const ITEM_TRANSFER = preload("res://UI/Inventory/item_transfer.gd")
const SLOT_SCENE = preload("res://UI/Inventory/Item/inventory_item.tscn")
const WindowDim = preload("res://UI/WindowDim/window_dim.gd")
const CELL := 48
const GAP := 6
const STATION_CELL := 38
const STATION_GAP := 4
const BORDER := 2
const PAD := 15
const MODULE_WIDTH := Model.COLUMNS * CELL + (Model.COLUMNS - 1) * GAP + 2 * (PAD + BORDER)

# expanded запоминает самостоятельное окно, в том числе под сводкой и при обмене.
var expanded := false
var exchange: Control
var upper := MarginContainer.new()
var panel := PanelContainer.new()
var divider := ColorRect.new()
var pocket := MarginContainer.new()
var stack := VBoxContainer.new()
var grid := GridContainer.new()
var slots: Array[InventorySlot] = []
var header := HBoxContainer.new()
var heading: Label
var status: Label
var merge_button: Button
var dismiss: Button
var _full := false
var _map_visible := false
var _language := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameManager.player_inventory_ui = self
	hide()
	_build()
	EventBus.inventory_changed.connect(_refresh_slots)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.map_view_changed.connect(_on_map_view_changed)
	_refresh_slots(false)
	var transfer: Control = ITEM_TRANSFER.new()
	transfer.name = "ItemTransfer"
	get_parent().add_child.call_deferred(transfer)

func _input(event: InputEvent) -> void:
	if _map_visible or GameManager.is_typing() or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if not GameManager.settings.is_inventory_pressed(event) and not (visible and event.is_action_pressed("ui_cancel")):
		return
	if GameManager.is_modal_ui_open():
		return
	if not visible:
		for window in get_tree().get_nodes_in_group(WindowDim.WINDOWS_GROUP):
			if WindowDim.is_window_open(window):
				return
	get_viewport().set_input_as_handled()
	if GameManager.item_transfer.is_busy():
		GameManager.item_transfer.cancel()
	elif exchange:
		exchange.close()
	else:
		set_expanded(not expanded)

func set_expanded(value: bool) -> void:
	if value and GameManager.buildings and GameManager.buildings.build_item != "":
		GameManager.buildings.set_build_item("")
	expanded = value
	_sync_visibility()

# Окно владеет своим содержимым. При перестройке того же станка перенос не прерываем.
func dock_window(partner: Control, content: Control, pocket_host: Control = null) -> void:
	if exchange != partner:
		if exchange:
			exchange.close()
		if GameManager.item_transfer:
			GameManager.item_transfer.cancel()
		exchange = partner
		if GameManager.buildings and GameManager.buildings.build_item != "":
			GameManager.buildings.set_build_item("")
	if not content.get_parent():
		upper.add_child(content)
	elif content.get_parent() != upper:
		content.reparent(upper, false)
	_place_pocket(pocket_host)
	content.show()
	_sync_visibility()

# Один и тот же карман переезжает в правую колонку станка и обратно.
func _place_pocket(host: Control) -> void:
	var compact := host != null
	var destination := host if compact else stack
	if pocket.get_parent() == destination:
		return
	pocket.reparent(destination, false)
	panel.custom_minimum_size.x = 0 if compact else MODULE_WIDTH
	pocket.size_flags_horizontal = SIZE_SHRINK_CENTER if compact else SIZE_FILL
	pocket.add_theme_constant_override("margin_left", 0 if compact else PAD)
	pocket.add_theme_constant_override("margin_right", 0 if compact else PAD)
	pocket.add_theme_constant_override("margin_bottom", 6 if compact else 10)
	grid.add_theme_constant_override("h_separation", STATION_GAP if compact else GAP)
	grid.add_theme_constant_override("v_separation", STATION_GAP if compact else GAP)
	for slot in slots:
		slot.custom_minimum_size = Vector2.ONE * (STATION_CELL if compact else CELL)
		slot.set_compact(compact)

func undock_window(partner: Control) -> void:
	if partner != exchange:
		return
	if GameManager.item_transfer:
		GameManager.item_transfer.cancel()
	_place_pocket(null)
	exchange = null
	_sync_visibility()

func _on_build_mode_changed(item: String) -> void:
	if item != "":
		expanded = false
		if exchange:
			exchange.close()
		_sync_visibility()

func _on_map_view_changed(is_map: bool) -> void:
	_map_visible = is_map
	if is_map and exchange:
		exchange.close()
	_sync_visibility()

func _sync_visibility() -> void:
	var show_panel := (expanded or exchange != null) and not _map_visible and not GameManager.is_modal_ui_open()
	if show_panel and not exchange:
		for window in get_tree().get_nodes_in_group(WindowDim.WINDOWS_GROUP):
			if WindowDim.is_window_open(window):
				show_panel = false
				break
	if visible and not show_panel and GameManager.item_transfer:
		GameManager.item_transfer.cancel()
	upper.visible = exchange != null
	divider.visible = upper.visible and pocket.get_parent() == stack
	header.visible = exchange == null
	panel.visible = show_panel
	visible = show_panel

func _process(_delta: float) -> void:
	if expanded or exchange:
		_sync_visibility()
	if not visible:
		return
	if _language != GameManager.settings.menu_language:
		_labels()
	var hovered := get_hovered_inv_slot()
	var station := exchange != null and exchange == GameManager.station_window
	for slot in slots:
		slot.set_hovered(slot == hovered)
		slot.set_accepted(station and slot.item_name != "" and exchange.get_free_space(slot.item_name) > 0)

func _button(parent: Control, pattern: PackedStringArray, callback: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(26, 26)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.icon = UiStyle.make_pixel_texture(pattern, UiStyle.LIGHT, 2)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_stylebox_override("normal", UiStyle.soft_style(UiStyle.NAVY_2, 3))
	button.add_theme_stylebox_override("hover", UiStyle.soft_style(UiStyle.DIVIDER, 3, UiStyle.STEEL, 1))
	button.add_theme_stylebox_override("pressed", UiStyle.soft_style(UiStyle.NAVY_0, 3, UiStyle.ORANGE, 1))
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build() -> void:
	var center := CenterContainer.new()
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(panel)
	panel.custom_minimum_size.x = MODULE_WIDTH
	var style := UiStyle.soft_style(UiStyle.SOFT_WINDOW, 6, UiStyle.SOFT_EDGE, BORDER)
	style.set_content_margin_all(BORDER)
	panel.add_theme_stylebox_override("panel", style)
	stack.add_theme_constant_override("separation", 0)
	panel.add_child(stack)
	stack.add_child(upper)
	upper.hide()
	divider.custom_minimum_size.y = 2
	divider.color = UiStyle.DIVIDER
	divider.hide()
	stack.add_child(divider)
	stack.add_child(pocket)
	pocket.add_theme_constant_override("margin_left", PAD)
	pocket.add_theme_constant_override("margin_right", PAD)
	pocket.add_theme_constant_override("margin_top", 6)
	pocket.add_theme_constant_override("margin_bottom", 10)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	pocket.add_child(body)
	header.custom_minimum_size.y = 26
	header.add_theme_constant_override("separation", 8)
	body.add_child(header)
	var mark := TextureRect.new()
	mark.texture = UiStyle.make_pixel_texture(["XXX.XXX", "XXX.XXX", "XXX.XXX", ".......", "XXX.XXX", "XXX.XXX", "XXX.XXX"], UiStyle.ORANGE, 2)
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(mark)
	heading = UiStyle.make_label(header, "", Vector2.ZERO)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status = UiStyle.make_label(header, "", Vector2.ZERO, UiStyle.LIGHT)
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	merge_button = _button(header, ["..X...X..", ".XX...XX.", "XXX...XXX", ".........", "XXXXXXXXX", ".........", "XXXXXXXXX"], _merge)
	dismiss = _button(header, ["X.....X", ".X...X.", "..X.X..", "...X...", "..X.X..", ".X...X.", "X.....X"], set_expanded.bind(false))
	_labels()
	grid.columns = Model.COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	body.add_child(grid)
	for index in Model.SLOT_COUNT:
		var slot := SLOT_SCENE.instantiate() as InventorySlot
		slot.name = "Slot%d" % index
		slot.slot_index = index
		slot.custom_minimum_size = Vector2.ONE * CELL
		grid.add_child(slot)
		slots.append(slot)

func _labels() -> void:
	_language = GameManager.settings.menu_language
	heading.text = GameManager.settings.menu_text("Инвентарь", "Inventory")
	merge_button.tooltip_text = GameManager.settings.menu_text("Объединить стопки", "Merge stacks")

func _merge() -> void:
	if not GameManager.item_transfer.is_busy():
		GameManager.player.inventory.merge_stacks()

func is_full() -> bool:
	return _full

func get_hovered_inv_slot() -> InventorySlot:
	if not GameManager.is_mouse_in_window or not is_visible_in_tree() or GameManager.is_modal_ui_open():
		return null
	var mouse_pos := get_viewport().get_mouse_position()
	if pocket.get_global_rect().has_point(mouse_pos):
		for slot in slots:
			if slot.get_global_rect().has_point(mouse_pos):
				return slot
	return null

func get_drop_rect() -> Rect2:
	return pocket.get_global_rect() if pocket.is_visible_in_tree() else Rect2()

func get_drop_point(item: String) -> Vector2:
	for slot in slots:
		if slot.item_name == item:
			return slot.get_global_rect().get_center()
	return get_drop_rect().get_center()

func _refresh_slots(animate: bool = true) -> void:
	var inventory: Node = GameManager.player.inventory if GameManager.player else null
	var current: Array[Dictionary] = inventory.get_slots() if inventory else []
	var partial := {}
	var occupied := 0
	merge_button.visible = false
	for i in slots.size():
		var item: String = current[i].Item if i < current.size() else ""
		var count: int = current[i].Amount if i < current.size() else 0
		slots[i].set_slot(item, count, animate and visible)
		if item.is_empty():
			continue
		occupied += 1
		if partial.has(item):
			merge_button.visible = true
		if inventory.space_in_slot(i, item) > 0:
			partial[item] = true
	_full = occupied == slots.size()
	status.label_settings.font_color = UiStyle.ORANGE if _full else UiStyle.LIGHT
	status.text = "%d/%d" % [occupied, slots.size()]
