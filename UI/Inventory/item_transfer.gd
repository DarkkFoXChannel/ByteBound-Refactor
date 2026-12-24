extends Control

# Перенос стопок мышью между инвентарём и открытым хранилищем (ящик, накопитель, терминал,
# диск на верстаке дисков или вход и выход машины в её панели).
# ЛКМ или Shift+ЛКМ — всё, ПКМ — половина (без окна — разделить), Ctrl+ЛКМ — одна штука, колесо — по одной (Shift — по 10):
# вверх — туда, вниз — обратно. Зажал и потянул — стопка едет за курсором: над другим окном —
# переложить, над миром — бросить в точку (не дальше рабочего квадрата). Q — уронить рядом.
# Пока стопка на курсоре, предметы остаются на месте: переносятся только при отпускании

const INVENTORY: String = "Inventory"
const STORAGE: String = "Storage"
const WORLD: String = "World"
const DRAG_THRESHOLD: float = 6.0
const LABEL_SETTINGS: LabelSettings = preload("res://UI/Theme/quantity.tres")
const FITS_COLOR: Color = Color(0.22, 0.72, 0.26)
const NO_SPACE_COLOR: Color = Color(0.85, 0.22, 0.2)
# Тёмная обводка рамки: на траве и на зелёных окнах цвет иначе теряется
const FRAME_OUTLINE: Color = Color("131327")

# Нажатие над стопкой, которое ещё не стало перетаскиванием: {Source, Item, Button, Position, Ctrl}
var press: Dictionary = {}
# Стопка на курсоре: {Source, Item, Amount, Button}
var drag: Dictionary = {}
var held_icon: TextureRect = null
var held_label: Label = null
# Рамка вокруг окна, над которым держим стопку (пустой прямоугольник — нет рамки)
var highlight_rect: Rect2 = Rect2()
var highlight_color: Color = FITS_COLOR

func _ready() -> void:
	GameManager.item_transfer = self
	EventBus.map_view_changed.connect(func(_is_map: bool) -> void: cancel())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	held_icon = TextureRect.new()
	held_icon.custom_minimum_size = Vector2(32, 32)
	held_icon.size = Vector2(32, 32)
	held_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	held_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	held_icon.visible = false
	add_child(held_icon)
	held_label = Label.new()
	held_label.texture_filter = UiText.FILTER
	held_label.label_settings = LABEL_SETTINGS
	held_label.position = Vector2(20, 12)
	held_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	held_icon.add_child(held_label)

func is_busy() -> bool:
	return not press.is_empty() or not drag.is_empty()

# Пауза посреди переноса — просто отменяем, предметы и так на месте
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		cancel()

func _process(_delta: float) -> void:
	if is_busy() and GameManager.is_modal_ui_open():
		cancel()
	if drag.is_empty():
		return
	if _get_amount(drag["Source"], drag["Item"]) <= 0:
		cancel()
		return
	held_icon.position = get_viewport().get_mouse_position() + Vector2(4, 4)
	_update_highlight()
	queue_redraw()

func _draw() -> void:
	if highlight_rect.has_area():
		draw_rect(highlight_rect, Color(highlight_color, 0.15))
		draw_rect(highlight_rect.grow(-2.0), FRAME_OUTLINE, false, 4.0)
		draw_rect(highlight_rect.grow(-2.0), highlight_color, false, 2.0)

func _input(event: InputEvent) -> void:
	if GameManager.is_modal_ui_open():
		if is_busy():
			cancel()
		return
	if not drag.is_empty():
		_drag_input(event)
	elif event is InputEventMouseButton:
		_button_input(event)
	elif event is InputEventMouseMotion and not press.is_empty():
		if get_viewport().get_mouse_position().distance_to(press["Position"]) > DRAG_THRESHOLD:
			_start_drag()
	elif event.is_action_pressed("drop_item") and not GameManager.is_typing():
		var hovered: Dictionary = _get_hovered()
		if not hovered.is_empty():
			_drop(hovered["Source"], hovered["Item"], event)
			get_viewport().set_input_as_handled()

func _button_input(event: InputEventMouseButton) -> void:
	if not event.pressed:
		if not press.is_empty() and event.button_index == press["Button"]:
			_click(press)
			press = {}
			get_viewport().set_input_as_handled()
		return
	var hovered: Dictionary = _get_hovered()
	if hovered.is_empty():
		return
	var source: String = hovered["Source"]
	var item: String = hovered["Item"]
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step: int = 10 if event.shift_pressed else 1
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_move(source, item, step, int(hovered.get("Slot", -1)))
		elif _has_other(source):
			_move(_get_other(source), item, step)
		get_viewport().set_input_as_handled()
	elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.button_index == MOUSE_BUTTON_LEFT and event.shift_pressed and _has_other(source):
			_move(source, item, hovered.Amount, int(hovered.get("Slot", -1)))
			get_viewport().set_input_as_handled()
			return
		press = {Source = source, Item = item, Amount = hovered["Amount"], Slot = hovered.get("Slot", -1), Button = event.button_index, Position = get_viewport().get_mouse_position(), Ctrl = event.ctrl_pressed}
		get_viewport().set_input_as_handled()

func _click(pressed: Dictionary) -> void:
	var source: String = pressed["Source"]
	var item: String = pressed["Item"]
	var amount: int = mini(pressed["Amount"], _get_amount(source, item))
	# Строка кармана под курсором пружинит
	var slot: Control = GameManager.player_inventory_ui.get_hovered_inv_slot() if source == INVENTORY else null
	if slot:
		UiJuice.press(slot.icon)
	if pressed["Button"] == MOUSE_BUTTON_RIGHT:
		if source == INVENTORY and not _has_other(source):
			if amount > 1 and GameManager.player.inventory.split_slot(pressed.Slot) < 0 and slot:
				UiJuice.shake(slot.icon)
		else:
			_move(source, item, ceili(amount / 2.0), int(pressed.get("Slot", -1)))
	elif _has_other(source):
		_move(source, item, 1 if pressed["Ctrl"] else amount, int(pressed.get("Slot", -1)))
	# Хранилище закрыто: щелчок по постройке в инвентаре — начать строить, по снаряжению — надеть
	elif source == INVENTORY and Database.items[item]["Type"] == "Building":
		EventBus.build_mode_requested.emit(item)
	elif source == INVENTORY and Database.items[item]["Type"] == "Equipment" and not Database.items[item].get("Legacy", false):
		equip_from_pocket(item)

# Надеть снаряжение из кармана: предмет уходит из кармана, прежний из того же слота пропадает
func equip_from_pocket(item: String) -> void:
	var equipment: Node = GameManager.player.equipment if GameManager.player else null
	if equipment == null or Database.items[item].get("Legacy", false) or equipment.is_equipped(item) or GameManager.player.inventory.get_amount(item) <= 0:
		return
	EventBus.remove_item_from_inventory.emit(item, 1)
	equipment.equip(item)
	GameManager.show_text("Equipped %s" % item, GameManager.player.global_position, GameManager.TEXT_GOOD)

func _start_drag() -> void:
	var amount: int = mini(press["Amount"], _get_amount(press["Source"], press["Item"]))
	if amount <= 0:
		press = {}
		return
	var held: int = amount
	if press["Button"] == MOUSE_BUTTON_RIGHT:
		held = ceili(amount / 2.0)
	elif press["Ctrl"]:
		held = 1
	drag = {Source = press["Source"], Item = press["Item"], Amount = held, Maximum = amount, Slot = press.get("Slot", -1), Button = press["Button"]}
	press = {}
	held_icon.texture = Database.get_item_icon(drag["Item"])
	held_icon.visible = true
	_update_held_label()
	_process(0.0)

func _drag_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step: int = 10 if event.shift_pressed else 1
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				step = -step
			drag["Amount"] = clampi(drag["Amount"] + step, 1, mini(drag["Maximum"], _get_amount(drag["Source"], drag["Item"])))
			_update_held_label()
		elif not event.pressed and event.button_index == drag["Button"]:
			_finish_drag()
		elif event.pressed:
			cancel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()

func _finish_drag() -> void:
	var target: String = _get_target()
	var source: String = drag["Source"]
	var item: String = drag["Item"]
	var source_slot: int = int(drag.get("Slot", -1))
	var available: int = _get_amount(source, item)
	if source == INVENTORY and source_slot >= 0:
		var source_data: Array[Dictionary] = GameManager.player.inventory.get_slots()
		if source_slot >= source_data.size() or source_data[source_slot]["Item"] != item:
			available = 0
		else:
			available = int(source_data[source_slot]["Amount"])
	var amount: int = mini(drag["Amount"], mini(drag["Maximum"], available))
	if target == INVENTORY:
		var target_slot: InventorySlot = GameManager.player_inventory_ui.get_hovered_inv_slot()
		var target_index: int = target_slot.slot_index if target_slot else -1
		cancel()
		if target_slot == null or amount <= 0:
			return
		var inventory: Node = GameManager.player.inventory
		if source == STORAGE:
			inventory.preferred_add_slot = target_index
			_move(source, item, mini(amount, inventory.space_in_slot(target_index, item)))
			inventory.preferred_add_slot = -1
		elif inventory.move_stack(source_slot, target_index, amount):
			UiJuice.press(target_slot.icon)
		return
	cancel()
	if amount <= 0 or target == "" or target == source:
		return
	if target == WORLD:
		_take(source, item, amount, source_slot)
		GameManager.world.throw_item(item, amount, GameManager.world.get_global_mouse_position())
	else:
		_move(source, item, amount, source_slot)

func cancel() -> void:
	press = {}
	drag = {}
	if held_icon:
		held_icon.visible = false
	highlight_rect = Rect2()
	queue_redraw()

func _update_held_label() -> void:
	held_label.text = str(drag["Amount"])

# Окно, над которым держим стопку: зелёная рамка — влезет, красная — места нет
func _update_highlight() -> void:
	var target: String = _get_target()
	var item: String = drag["Item"]
	highlight_rect = Rect2()
	if target == STORAGE and drag["Source"] != STORAGE:
		highlight_rect = _get_window().get_drop_rect()
		highlight_color = FITS_COLOR if _get_window().storage.get_free_space(item) > 0 else NO_SPACE_COLOR
	elif target == INVENTORY:
		var slot: InventorySlot = GameManager.player_inventory_ui.get_hovered_inv_slot()
		if slot:
			highlight_rect = slot.get_global_rect()
			var fits: bool = GameManager.player.inventory.space_in_slot(slot.slot_index, item) > 0
			if drag.Source == INVENTORY:
				if slot.slot_index == drag.Slot:
					highlight_rect = Rect2()
					return
				if slot.item_name not in ["", item]:
					fits = drag.Amount >= GameManager.player_inventory_ui.slots[drag.Slot].amount
			highlight_color = FITS_COLOR if fits else NO_SPACE_COLOR

# Q — одна штука, Ctrl+Q — стак, Ctrl+Shift+Q — всё; падает рядом с игроком
func _drop(source: String, item: String, event: InputEvent) -> void:
	var hovered: Dictionary = _get_hovered()
	var amount: int = int(hovered.get("Amount", 0))
	if amount <= 0:
		return
	var dropped: int = 1
	var whole_stack: bool = event is InputEventWithModifiers and event.ctrl_pressed
	var all_stacks: bool = whole_stack and event.shift_pressed
	if whole_stack:
		dropped = _get_amount(source, item) if event.shift_pressed else mini(Database.items[item]["Stacksize"], amount)
	_take(source, item, dropped, -1 if all_stacks else int(hovered.get("Slot", -1)))
	GameManager.world.drop_near_player(item, dropped)

# ---------- источники ----------

func _get_hovered() -> Dictionary:
	var slot: InventorySlot = GameManager.player_inventory_ui.get_hovered_inv_slot()
	if slot:
		var item: String = slot.get_item_name()
		if item != "":
			return {Source = INVENTORY, Item = item, Amount = slot.amount, Slot = slot.slot_index}
	var stored: String = _get_window().get_hovered_item() if _get_window() else ""
	if stored != "":
		return {Source = STORAGE, Item = stored, Amount = _get_amount(STORAGE, stored)}
	return {}

func _get_target() -> String:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var pocket: Rect2 = GameManager.player_inventory_ui.get_drop_rect()
	if pocket.has_point(mouse):
		return INVENTORY
	var window := _get_window()
	if window:
		var other: Rect2 = window.get_drop_rect()
		if other.has_point(mouse):
			return STORAGE
		# Промах между двумя панелями не должен выбросить стопку на землю.
		if pocket.merge(other).has_point(mouse):
			return ""
	if GameManager.is_mouse_over_world() and get_viewport().gui_get_hovered_control() == null:
		return WORLD
	return ""

# Открытое окно-хранилище: окно ящика (накопителя, терминала), верстак с диском или панель машины
# (вход и выход). У всех: get_drop_rect, get_hovered_item, deposit, withdraw и storage (get_items,
# get_free_space, remove)
func _get_window() -> Control:
	if GameManager.storage_panel.is_open():
		return GameManager.storage_panel
	if GameManager.disk_workbench_panel.has_disk():
		return GameManager.disk_workbench_panel
	if GameManager.station_window and GameManager.station_window.is_open():
		return GameManager.station_window
	return null

func _get_other(source: String) -> String:
	return STORAGE if source == INVENTORY else INVENTORY

func _has_other(source: String) -> bool:
	return source == STORAGE or _get_window() != null

func _get_amount(source: String, item: String) -> int:
	if source == INVENTORY:
		return GameManager.player.inventory.get_amount(item)
	if _get_window() == null:
		return 0
	return _get_window().storage.get_items().get(item, 0)

# Переложить в другое окно. Числа над курсором — сколько пришло в инвентарь или ушло из него
func _move(source: String, item: String, amount: int, source_slot: int = -1) -> int:
	if amount <= 0 or not _has_other(source):
		return 0
	var moved: int = 0
	var window: Control = _get_window()
	if source == INVENTORY:
		if source_slot >= 0:
			var slot: Dictionary = GameManager.player.inventory.get_slots()[source_slot]
			if slot.Item != item:
				return 0
			amount = mini(amount, slot.Amount)
		GameManager.player.inventory.prefer_next_removal_from_slot(source_slot)
		moved = window.deposit(item, amount)
		GameManager.player.inventory.preferred_remove_slot = -1
	else:
		moved = window.withdraw(item, amount)
	if moved > 0:
		_pop(("-%d" if source == INVENTORY else "+%d") % moved, GameManager.TEXT_BAD if source == INVENTORY else GameManager.TEXT_GOOD)
		_fly(item, source, window)
	return moved

# Иконка летит от курсора туда, куда ушёл предмет: в строку кармана или в ячейку окна (get_drop_point,
# если окно его знает, иначе середина окна)
func _fly(item: String, source: String, window: Control) -> void:
	var to: Vector2 = Vector2.ZERO
	if source == INVENTORY:
		to = window.get_drop_point(item) if window.has_method("get_drop_point") else window.get_drop_rect().get_center()
	else:
		to = GameManager.player_inventory_ui.get_drop_point(item)
	UiJuice.fly(self, item, get_viewport().get_mouse_position(), to)

func _take(source: String, item: String, amount: int, slot_index: int = -1) -> void:
	if source == INVENTORY:
		if slot_index >= 0:
			GameManager.player.inventory.take_from_slot(slot_index, amount)
		else:
			EventBus.remove_item_from_inventory.emit(item, amount)
	else:
		_get_window().storage.remove(item, amount)

func _pop(text: String, color: Color) -> void:
	var label: Label = Label.new()
	label.texture_filter = UiText.FILTER
	label.text = text
	label.label_settings = LABEL_SETTINGS
	label.modulate = color
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = get_viewport().get_mouse_position() + Vector2(14, -18)
	add_child(label)
	var tween: Tween = label.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 14.0, 0.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.15)
	tween.chain().tween_callback(label.queue_free)
