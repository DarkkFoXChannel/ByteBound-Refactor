extends SceneTree
var palette

# Проверяем окно станции, фильтры, способы, перенос, производство и совместимость окон.
var view := SubViewport.new()
var main: Node
var gm
var bus
var b
var db
var inv
var station
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_station_window.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	view.add_child(main)
	create_timer(50).timeout.connect(func() -> void: quit(1))
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func clear_inventory() -> void:
	for item in inv.inventory_list.keys():
		bus.remove_item_from_inventory.emit(item, inv.get_amount(item))

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func open(machine) -> void:
	bus.station_opened.emit(machine)
	await frames(4)
	check_layout()

func fits(label: Label) -> bool:
	var settings := label.label_settings
	var text_size := settings.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, settings.font_size)
	return label.size.x >= text_size.x and label.size.y >= label.get_minimum_size().y

func check_formula_item(icon: TextureRect) -> void:
	var box := icon.get_global_rect()
	var amount: Label = icon.get_node("Count")
	var count := amount.get_global_rect()
	check(box.size == Vector2(32, 32) and icon.texture != null and icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "чёткая иконка 32 × 32")
	check(amount.label_settings.font_size >= 12 and fits(amount) and box.encloses(count) and count.end == box.end, "количество %s в нижнем правом углу %s" % [amount.text, count])

func work_geometry() -> Array:
	return [gm.player_inventory_ui.panel.get_global_rect(), station.work.get_global_rect(),
		station.work.find_child("Progress", true, false).get_global_rect(), gm.player_inventory_ui.get_drop_rect()]

func fuel_geometry() -> Array:
	return [station.transfer_cells[0].Control.get_global_rect(), station.work.find_child("Burn", true, false).get_global_rect()]

func return_coal() -> void:
	for slot: Control in gm.player_inventory_ui.slots:
		if slot.item_name == "Coal":
			await gesture(slot)
			return
	check(false, "в кармане нет угля")

func check_layout() -> void:
	var frame: Rect2 = gm.player_inventory_ui.panel.get_global_rect()
	var pocket: Rect2 = gm.player_inventory_ui.get_drop_rect()
	var column: Rect2 = station.window.find_child("Production", true, false).get_global_rect()
	var axis := column.get_center().x
	var window: Control = station.window
	var work: PanelContainer = window.find_child("Work", true, false)
	var progress: Control = work.find_child("Progress", true, false)
	var progress_rect := progress.get_global_rect()
	check(frame.size.x == column.size.x + (201 if station.list_scroll else 14) and progress_rect.size == Vector2(60, 18) and progress_rect.get_center().x == axis, "%s — рабочая стрелка %.1f, отклонение %.1f" % [station.machine.item_name, progress_rect.get_center().x, progress_rect.get_center().x - axis])
	var last_input := 0.0
	for cell: Dictionary in station.transfer_cells:
		var slot: Rect2 = cell.Control.get_global_rect()
		check(work.get_global_rect().encloses(slot) and not progress_rect.intersects(slot), "стрелка не перекрывает " + cell.Item)
		if cell.Kind == "in":
			check(slot.position.x >= last_input + 4, "между входами есть зазор")
			last_input = slot.end.x
		elif cell.Kind == "out":
			check(slot.position.x == progress_rect.end.x + 6, "выход сразу за стрелкой")
		for child: Control in cell.Control.get_children():
			check(slot.encloses(child.get_global_rect()) and (not child is Label or fits(child)), "содержимое внутри слота " + cell.Item)
	if last_input > 0.0:
		if station.machine.station in ["Boiler", "Burner Generator"]:
			var gauge: Rect2 = work.find_child("Burn", true, false).get_global_rect()
			check(gauge.position.x == last_input + 2 and gauge.size == Vector2(8, 38), "шкала сразу за топливом")
			last_input = gauge.end.x
		check(last_input == progress_rect.position.x - 6, "последний вход у стрелки")
	var skin: StyleBoxFlat = work.get_theme_stylebox("panel")
	check(skin.bg_color == Color("24304a") and work.size.x == (420 if station.methods_scroll else 276) and work.get_global_rect().get_center().x == axis and work.get_global_rect().get_center().x == pocket.get_center().x and work.get_global_rect().end.y + 4 == pocket.position.y, "отдельная рабочая панель сразу над сеткой")
	check(pocket.size == Vector2(248, 134) and frame.encloses(pocket) and not gm.player_inventory_ui.header.is_visible_in_tree(), "карман без заголовка в общей рамке")
	if station.list_scroll:
		var left: Rect2 = window.find_child("Products", true, false).get_global_rect()
		check(left.end.y == pocket.end.y and left.end.x < work.get_global_rect().position.x, "каталог во всю высоту слева")
		for tile: Button in station.product_rows.values():
			check(tile.get_child(0).get_global_rect().end.x < tile.get_child(1).get_global_rect().position.x, "значок каталога левее названия")
	var header: Control = window.find_child("Header", true, false)
	check(header.get_child_count() == 3 and header.get_child(0) is TextureRect and header.get_child(1).name == "Title" and header.get_child(2).name == "Close" and not window.find_child("Specs", true, false), "в шапке только значок, название и крестик")
	check(not work.find_child("Power", true, false) and not work.find_child("Status", true, false), "нет постоянных подписей мощности и статуса")
	if station.machine.get_power_use() > 0.0:
		var meter: Rect2 = station.power_bar.get_global_rect()
		var lamp: Rect2 = station.power_bolt.get_parent().get_global_rect()
		check(station.power_bar.get_theme_stylebox("fill").bg_color == palette.YELLOW, "жёлтая шкала расхода")
		check(lamp.size == Vector2(38, 38) and lamp.end.x == progress_rect.position.x - 6 and lamp.end.y == work.get_global_rect().end.y - 4, "молния на оси топлива")
		check(meter.size == Vector2(8, 38) and station.power_bar.fill_mode == ProgressBar.FILL_BOTTOM_TO_TOP and meter.position == lamp.position + Vector2(40, 0), "вертикальная шкала 8×38, зазор 2 px")
		check(work.get_global_rect().encloses(lamp.merge(meter)) and not station.get_drop_rect().intersects(lamp.merge(meter)), "молния и шкала вне зоны переноса")
		for node: Control in work.find_child("PowerSupply", true, false).find_children("*", "Control", true, false):
			check(node.mouse_filter == Control.MOUSE_FILTER_IGNORE and node.focus_mode == Control.FOCUS_NONE, "индикатор не принимает ввод " + node.name)
		for cell: Dictionary in station.transfer_cells:
			check(station.get_drop_rect().encloses(cell.Control.get_global_rect()) and cell.Control.get_global_rect().end.y < lamp.position.y, "нижняя строка не перекрывает " + cell.Item)
	else:
		check(station.power_bar == null and station.power_bolt == null, "нет счётчика мощности без электрической нагрузки")
	var bolt = load("res://UI/Theme/ui_icons.gd").get_texture("energy")
	for texture: TextureRect in work.find_children("*", "TextureRect", true, false):
		if texture.texture == bolt:
			check(texture == station.power_bolt or station.machine.station == "Burner Generator", "молния у потребления или выхода генератора")
	if not station.methods_scroll:
		return
	var recipes: Control = window.find_child("Recipes", true, false)
	var viewport: Rect2 = station.methods_scroll.get_global_rect()
	var panel := recipes.get_global_rect()
	check(not window.find_child("ProductTitle", true, false) and viewport.position.y == panel.position.y + 5 and viewport.end.y == panel.end.y - 5, "способы без заголовка, отступы сверху и снизу вне прокрутки")
	var methods: VBoxContainer = station.methods_scroll.find_child("Methods", true, false)
	check(panel.size.x == 420 and panel.get_center().x == axis and pocket.get_center().x == axis, "панель рецептов и сетка по центру")
	check(viewport.size.y in [130.0, 175.0] and methods.get_theme_constant("separation") == 5, "список вмещает три или четыре строки с зазором 5 px")
	for row: Button in methods.get_children():
		var bounds := row.get_global_rect()
		if row.get_index() > 0:
			check(bounds.position.y - method(row.get_index() - 1).get_global_rect().end.y == 5, "между способами 5 px")
		check(bounds.position.x == panel.position.x + 10 and bounds.end.x == panel.end.x - 10 and bounds.size == Vector2(400, 40), "оба края плашки внутри панели")
		var inputs: HBoxContainer = row.get_node("Inputs")
		check(inputs.mouse_filter == Control.MOUSE_FILTER_IGNORE and bounds.encloses(inputs.get_global_rect()), "входы без подложки")
		var arrow: Rect2 = row.get_node("Arrow").get_global_rect()
		var output: Rect2 = row.get_node("Output").get_global_rect()
		var time: Rect2 = row.get_node("Time").get_global_rect()
		check(arrow.get_center().x == axis and arrow.get_center().y == time.get_center().y and output.position.x == arrow.end.x + 8, "стрелка %.1f, отклонение %.1f, выход рядом" % [arrow.get_center().x, arrow.get_center().x - axis])
		check_formula_item(row.get_node("Output"))
		check(time.position.x > output.end.x and time.end.x == bounds.end.x - 8 and fits(row.get_node("Time")), "время целиком справа")
		var edge := bounds.position.x
		for component: Control in inputs.get_children():
			var box := component.get_global_rect()
			check(inputs.get_global_rect().encloses(box) and box.position.x >= edge and box.end.x <= arrow.position.x - 8, "компонент без перекрытий")
			edge = box.end.x
			if component is TextureRect:
				check_formula_item(component)
			else:
				check(component.text == "+" and component.label_settings.font_size == 12 and fits(component), "плюс помещается")
		check(edge == arrow.position.x - 8, "ингредиенты справа у стрелки")
	for group in [methods, station.list_scroll.get_child(0)] if station.list_scroll else [methods]:
		for button: Button in group.get_children():
			for state in ["normal", "hover", "pressed"]:
				var style: StyleBoxFlat = button.get_theme_stylebox(state)
				if style.border_width_top or style.border_width_right or style.border_width_bottom or (style.border_width_left and style.border_color != Color("ff9a3c")):
					check(false, "лишняя обводка " + state)

func button_texts() -> Array:
	var texts: Array = []
	for node in station.window.find_children("*", "Button", true, false):
		texts.append(node.text)
	return texts

func has_texture(texture: Texture2D) -> bool:
	return station.window.find_children("*", "TextureRect", true, false).any(func(icon: TextureRect) -> bool: return icon.texture == texture)

func has_cell(kind: String, item: String, available: bool) -> bool:
	return station.transfer_cells.any(func(cell: Dictionary) -> bool: return cell["Kind"] == kind and cell["Item"] == item and cell["Available"] == available)

func take_output(item: String) -> void:
	await frames(3)
	for cell: Dictionary in station.transfer_cells:
		if cell.Kind == "out" and cell.Item == item:
			await gesture(cell.Control)
			return
	check(false, "нет выхода " + item)

func method(index: int = 0) -> Button:
	return station.methods_scroll.find_child("Methods", true, false).get_child(index)

func check_input_grid() -> Array:
	var recipes: Array = station.get_methods("Motor")
	var columns: Array[float] = []
	var tail: Array = []
	for n in range(4, 0, -1):
		var recipe := "Variant %d" % n
		var row := method(recipes.find(recipe))
		var parts := row.get_node("Inputs").get_children()
		var ingredients: Dictionary = db.craftings[recipe].Ingredients
		var positions: Array[float] = []
		var ordered := parts.size() == n * 2 - 1
		for i in n:
			var item: String = ingredients.keys()[i]
			var icon: Control = parts[2 * i]
			var amount: Control = icon.get_node("Count")
			ordered = ordered and icon is TextureRect and icon.texture == db.get_item_icon(item)
			ordered = ordered and amount is Label and amount.text == str(ingredients[item])
			if i > 0:
				ordered = ordered and parts[2 * i - 1] is Label and parts[2 * i - 1].text == "+"
			positions.append(icon.get_global_rect().position.x)
		var axes := [row.get_node("Arrow").get_global_rect().get_center().x, row.get_node("Output").get_global_rect().position.x, row.get_node("Time").get_global_rect().position.x]
		if n == 4:
			columns = positions
			tail = axes
			var step := columns[1] - columns[0]
			check(step == 48 and columns[2] - columns[1] == step and columns[3] - columns[2] == step, "одинаковый шаг четырёх входов %d px" % step)
		check(ordered and positions == columns.slice(4 - n) and axes == tail, "входов %d, X %s, ось стрелки / выход / время %s" % [n, positions, axes])
	return [columns, tail]

func product_tile(product: String) -> Button:
	return station.product_rows[product]

func click_row(index: int = 0, shift: bool = false, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await gesture(method(index).get_node("Arrow"), button, shift)

# Ввод только в игровой SubViewport, аппаратный курсор не трогаем.
func gesture(control: Control, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	await click_at(control.get_global_rect().get_center(), button, shift)

func hover(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	view.push_input(motion, true)
	await frames(3)

func check_gauge_tip(expected: String) -> void:
	var tip: Label = station.gauge_tip
	var box := tip.get_global_rect()
	var bar := tip.get_parent_control().get_global_rect()
	check(tip.is_visible_in_tree() and tip.text == expected and fits(tip) and tip.get_line_count() == 1, "живая подсказка «%s», ожидалось «%s»" % [tip.text, expected])
	check(tip.mouse_filter == Control.MOUSE_FILTER_IGNORE and box.position.x >= bar.end.x + 16 and station.work.get_global_rect().encloses(box) and not box.has_point(view.get_mouse_position()), "табличка справа от курсора внутри рабочей панели")
	for cell: Dictionary in station.transfer_cells:
		check(not box.intersects(cell.Control.get_global_rect()), "табличка не закрывает " + cell.Item)

func check_power_input() -> void:
	var transfer := main.get_node("UI/ItemTransfer")
	var wire: Control = gm.player_inventory_ui.slots.filter(func(slot: Control) -> bool: return slot.item_name == "Copper Wire")[0]
	var stock: Dictionary = inv.inventory_list.duplicate()
	for indicator: Control in [station.power_bolt, station.power_bar]:
		await gesture(indicator)
		await gesture(indicator, MOUSE_BUTTON_RIGHT)
		check(station.gauge_tip.visible == (indicator == station.power_bar), "подсказка только на шкале")
		check(station.get_hovered_item() == "" and not transfer.is_busy(), "индикатор не выдаёт предмет по клику")
		for down: bool in [true, false]:
			var point := wire.get_global_rect().get_center() if down else indicator.get_global_rect().get_center()
			var motion := InputEventMouseMotion.new()
			motion.position = point
			motion.global_position = point
			view.push_input(motion, true)
			if not down:
				await frames(2)
				check(not station.gauge_tip.visible, "при переносе подсказка скрыта")
				check(not transfer.drag.is_empty() and transfer._get_target() == "", "индикатор не принимает перетаскиваемую проволоку")
			var click := InputEventMouseButton.new()
			click.position = point
			click.global_position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			view.push_input(click, true)
		await frames(2)
		check(station.machine.input.is_empty() and inv.inventory_list == stock and not transfer.is_busy(), "после сброса на индикатор запасы на месте")

func click_at(point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	view.push_input(motion, true)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = button
		click.shift_pressed = shift
		click.pressed = down
		view.push_input(click, true)
	await frames(3)

func key(code: Key, unicode: int = 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		view.push_input(event, true)

func check_search(assembler: Node) -> void:
	var field: LineEdit = station.search_field
	var products: Array = station.get_products()
	check(not products.has("Copper Ingot") and products.size() == station.product_rows.size(), "только продукция сборщика")
	var first_group: Button = station.list_scroll.get_child(0).get_child(0)
	await gesture(first_group)
	check(not station.product_rows.has("Copper Wire") and station.product_rows.has("Motor"), "свёрнута только электроника")
	await gesture(field)
	var query := "ebx1 cpmq"
	for letter in query:
		key(letter.to_upper().unicode_at(0) as Key, letter.unicode_at(0))
	await frames(3)
	check(gm.is_typing() and field.text == query and not gm.camera.is_map_view and not gm.is_modal_ui_open() and not b.demolishing and b.build_item == "" and not main.get_node("UI/BuildMenu").visible, "поиск поглотил E B X 1 пробел C P M Q: " + field.text)
	check(station.is_open() and station.product_rows.is_empty() and station.window.find_child("NoResults", true, false) != null, "пустая выдача без чужих строк")
	assembler.output["Motor"] = 1
	station.refresh()
	check(field.has_focus() and field.text == query, "обновление выхода сохраняет фокус")
	assembler.output.clear()
	station.refresh()
	await click_at(field.get_global_rect().end - Vector2(11, 12))
	check(field.text == "" and not station.product_rows.has("Copper Wire") and station.product_rows.has("Motor"), "очистка поля возвращает группы")
	var term: String = gm.settings.menu_text("МЕДНАЯ", "COPPER")
	for letter in term:
		key(KEY_A, letter.unicode_at(0))
	await frames(3)
	check(station.product_rows.keys() == ["Copper Wire"], "локальный поиск видит свёрнутую группу")
	key(KEY_ESCAPE)
	await frames(2)
	check(station.is_open() and not gm.is_typing() and station.query == term, "первый Esc освобождает фокус")
	await gesture(product_tile("Copper Wire"))
	await gesture(field)
	await gesture(method().get_node("Inputs").get_child(0))
	check(main.get_node("UI/RecipeBook").is_open and assembler.auto_recipe == "", "карточка после ввода без назначения способа")
	key(KEY_ESCAPE)
	await frames(5)
	check(station.machine == assembler and station.search_field.text == term and station.viewed_product == "Copper Wire" and not gm.is_typing(), "вернулись к запросу и продукту")
	await click_at(station.search_field.get_global_rect().end - Vector2(11, 12))
	check(not station.product_rows.has("Copper Wire"), "сворачивание сохранилось после карточки")
	await gesture(station.list_scroll.get_child(0).get_child(0))
	check(station.product_rows.size() == products.size() and not gm.is_typing(), "раскрыты все группы")

func run() -> void:
	palette = load("res://UI/Theme/ui_style.gd")
	await frames(5)
	bus = root.get_node("EventBus")
	db = root.get_node("Database")
	b = gm.buildings
	inv = gm.player.inventory
	station = gm.station_window
	gm.is_mouse_in_window = true
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	for x in range(24, 48):
		for y in range(18, 40):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	clear_inventory()

	print("== Бур с лентой и индикацией выхода")
	var site := Vector2i(36, 24)
	gm.world.deposits.set_deposit(site, "Coal Deposit")
	var drill = put("Electric Drill", site)
	put("Conveyor Belt", drill.get_chute_cell())
	await open(drill)
	await create_timer(0.15).timeout
	var drill_rect: Rect2 = station.window.get_global_rect()
	check(station.get_drop_rect().size.x == 276, "бур без рецептов сохранил ширину 276 px")
	check(drill.get_output_belt() != null and not button_texts().has("+") and not button_texts().has("-"), "у бура есть лента, без слотов улучшения")
	check(drill_rect.merge(gm.player_inventory_ui.get_drop_rect()).get_center().distance_to(station.size / 2.0) <= 1.0, "окно с инвентарём по центру: %s" % drill_rect)
	var belt_icon: Texture2D = db.get_item_icon("Conveyor Belt")
	var icons = load("res://UI/Theme/ui_icons.gd")
	check(not has_texture(belt_icon) and not has_texture(icons.get_texture("mining")), "никаких значков кирки и ленты")
	check(station.list_scroll == null and station.methods_scroll == null and station.transfer_cells.size() == 1 and has_cell("out", "Coal", false), "у бура только один выходной буфер")
	check(station.window.find_child("Ore", true, false).get_global_rect().end.x + 6 == station.work.find_child("Progress", true, false).get_global_rect().position.x, "руда рядом со стрелкой")
	check(station.window.find_child("Ore", true, false).texture == db.get_item_icon("Coal"), "на входе руда из залежи")
	var original_network = drill.network
	drill.network = load("res://Entities/Buildings/power_network.gd").new()
	var suffix: String = " / 20" + gm.settings.menu_text(" Вт", " W")
	var meter: ProgressBar = station.power_bar
	var lamp: TextureRect = station.power_bolt
	var meter_rect := meter.get_global_rect()
	var initial_work: Control = station.work
	await hover(meter_rect.get_center())
	for ratio: float in [0.0, 0.5, 0.625, 1.0]:
		drill.network.satisfaction = ratio
		await create_timer(0.3).timeout
		check(lamp.modulate == (palette.YELLOW if ratio > 0.0 else palette.STEEL) and is_equal_approx(meter.ratio, ratio) and meter.get_global_rect() == meter_rect, "яркость молнии и доля питания бура %s" % ratio)
		check_gauge_tip(String.num(20.0 * ratio, 1).trim_suffix(".0") + suffix)
		check(station.work == initial_work, "бур при питании %s без перестройки" % ratio)
	drill.paused = true
	station.refresh()
	await frames(2)
	check_gauge_tip("0" + suffix)
	check(meter.ratio == 0.0 and lamp.modulate == palette.STEEL, "пауза при наличии питания, шкала пустая")
	drill.paused = false
	drill.output["Coal"] = drill.output_limit
	station.refresh()
	await frames(3)
	check_gauge_tip("0" + suffix)
	check(station.power_bar.ratio == 0.0 and station.power_bolt.modulate == palette.STEEL, "при полном выходе бур не потребляет энергию")
	drill.output.clear()
	drill.install_upgrade("Motor")
	station.refresh()
	await frames(3)
	check_gauge_tip("30 / 30" + gm.settings.menu_text(" Вт", " W"))
	await hover(meter_rect.get_center() + Vector2(4, 0))
	check(not station.gauge_tip.visible, "сразу за правым краем шкалы нет подсказки")
	await hover(meter_rect.get_center() - Vector2(5, 0))
	check(not station.gauge_tip.visible, "в зазоре слева нет подсказки")
	drill.remove_upgrade("Motor")
	drill.network = original_network
	station.refresh()
	for control: Control in station.window.find_children("*", "Control", true, false):
		if control is Button or control is Label:
			check(station.get_global_rect().encloses(control.get_global_rect()), "в пределах экрана — " + (control.text if control.text != "" else "крестик"))
	var initial_size: Vector2i = view.size
	view.size += Vector2i(320, 100)
	await frames(2)
	check(station.window.get_global_rect().merge(gm.player_inventory_ui.get_drop_rect()).get_center().distance_to(station.get_global_rect().get_center()) <= 1.0, "пара остаётся в центре после изменения размера")
	view.size = initial_size
	b.dismantle(drill.get_chute_cell())
	station.refresh()
	await frames(2)
	check(not has_texture(belt_icon) and station.window.get_global_rect() == drill_rect, "разборка ленты не меняет окно")
	station.close()
	b.dismantle(site)
	clear_inventory()

	print("== Печь: окно, продукты, ничего не выбрано")
	var furnace = put("Stone Furnace", Vector2i(34, 26))
	await open(furnace)
	check(station.is_open() and station.machine == furnace and station.window != null, "F по печи открыл окно")
	await frames(15)
	var rect: Rect2 = station.window.get_global_rect()
	var ui = gm.player_inventory_ui
	check(rect.grow(2) == ui.panel.get_global_rect() and rect.size == Vector2(617, 408) and rect.encloses(ui.get_drop_rect()), "станок и инвентарь внутри общей рамки: %s" % rect)
	check(station.get_drop_rect().size.x == 420 and method().get_node("Inputs").get_child(0).get_global_rect().end.x == method().get_node("Arrow").get_global_rect().position.x - 8, "единственный вход печи у стрелки")
	check(station.methods_scroll.size.y == 130, "для двух способов печи зарезервированы три полные строки")
	var furnace_geometry := work_geometry()
	var empty_fuel := fuel_geometry()
	check(product_tile(station.viewed_product).size.y == 26, "строка каталога 26 px")
	check(station.get_products().size() >= 5 and station.get_products()[0] == "Copper Ingot", "продукты начинаются с меди: %s" % [station.get_products()])
	check(station.selected == "" and furnace.auto_recipe == "" and station.viewed_product == "Copper Ingot", "новая печь: способ не выбран, видны способы меди")
	check(station.get_methods("Copper Ingot").size() >= 2, "у меди два способа — из руды и из пыли: %s" % [station.get_methods("Copper Ingot")])
	check(has_cell("fuel", "", false), "пустая топка — силуэт огня")
	for n in 3:
		db.craftings["Test Glass %d" % n] = {Station = "Stone Furnace", Ingredients = {"Sand": 1}, Result = "Glass"}
	# Четыре доступных способа задают общую высоту до смены продукта.
	station._rebuild()
	await frames(3)
	var pair: Rect2 = ui.panel.get_global_rect()
	var work: Rect2 = station.window.find_child("Work", true, false).get_global_rect()
	var pocket: Rect2 = ui.get_drop_rect()
	var top := method().get_global_rect().position.y
	for product: String in ["Glass", "Copper Ingot", "Glass", "Copper Ingot"]:
		await gesture(product_tile(product))
		var count: int = station.get_methods(station.viewed_product).size()
		var expected := 2 if product == "Copper Ingot" else 4
		check(count == expected and top == method().get_global_rect().position.y and top == station.methods_scroll.get_global_rect().position.y and pair == ui.panel.get_global_rect() and work == station.window.find_child("Work", true, false).get_global_rect() and pocket == ui.get_drop_rect(), "%d способов с y=%d, окно %s, линия %s, инвентарь %s" % [count, top, pair, work, pocket])
		if count == 4:
			check(station.methods_scroll.size.y == 175 and station.methods_scroll.get_global_rect().encloses(method(3).get_global_rect()), "четвёртая строка видна целиком")
	for n in 3:
		db.craftings.erase("Test Glass %d" % n)
	station._rebuild()
	await frames(3)
	await gesture(product_tile("Glass"))
	check(station.get_methods("Glass").size() == 1 and ui.panel.get_global_rect() == rect.grow(2), "один способ в общей рамке с двумя")
	await gesture(product_tile("Copper Ingot"))
	var texts: Array = button_texts()
	check(not texts.has("Loop") and not texts.has("Stop") and not texts.has("Craft") and not texts.has("Take all") and not texts.has("Max"), "нет Loop, Stop, Craft, Max и Take all: %s" % [texts])
	await gesture(method(1).get_node("Inputs"))
	check(furnace.auto_recipe == "Copper Ingot (Dust)" and furnace.input.is_empty(), "ЛКМ по второму способу без сырья назначил фильтр")
	await click_row()
	check(furnace.get_insert_space("Crushed Copper") == 0 and furnace.get_insert_space("Raw Copper") > 0, "фильтр автоматической подачи сменился")
	check(station.selected == "Copper Ingot" and furnace.auto_recipe == "Copper Ingot", "щелчок по способу выбрал рецепт, печь его держит")
	check(station.get_state()[0].begins_with("Needs "), "печь просит сырьё: %s" % station.get_state()[0])
	check(method().get_theme_stylebox("normal").bg_color != method(1).get_theme_stylebox("normal").bg_color, "выбранный способ отличается подложкой")
	check(has_cell("in", "Raw Copper", false), "пустой вход — силуэт руды выбранного способа")

	print("== Выбор способа с запасом сырья для обоих вариантов")
	bus.add_item_to_inventory.emit("Raw Copper", 10)
	bus.add_item_to_inventory.emit("Crushed Copper", 10)
	bus.add_item_to_inventory.emit("Raw Iron", 3)
	bus.add_item_to_inventory.emit("Coal", 5)
	await frames(3)
	var stock: Dictionary = inv.inventory_list.duplicate()
	for index: int in [1, 0]:
		var recipe := "Copper Ingot (Dust)" if index == 1 else "Copper Ingot"
		var action := "Shift+ЛКМ" if index == 1 else "ЛКМ"
		for attempt in 2:
			await click_row(index, index == 1)
			check(station.selected == recipe and furnace.auto_recipe == recipe and furnace.input.is_empty() and furnace.fuel_count == 0 and inv.inventory_list == stock, "%s по %s, клик %d — только фильтр, сырьё и топливо в кармане" % [action, recipe, attempt + 1])

	print("== Топливо отдельно от сырья, вход — только сырьё способа")
	check(station.deposit("Coal") == 5 and furnace.fuel_item == "Coal" and furnace.fuel_count == 4 and furnace.fuel_remaining > 0.0 and furnace.input.is_empty(), "уголь из кармана — в топку, один сразу горит")
	station.hovered_kind = "fuel"
	check(station.withdraw("Coal", 1) == 1 and furnace.fuel_count == 3, "запас угля в топке можно забрать обратно")
	await frames(3)
	await return_coal()
	await create_timer(0.2).timeout
	check(furnace.fuel_count == 4 and inv.get_amount("Coal") == 0 and station.get_drop_point("Coal") == empty_fuel[0].get_center(), "клик по углю в кармане отправляет его в нижний слот")
	await click_at(empty_fuel[0].get_center(), MOUSE_BUTTON_RIGHT)
	check(furnace.fuel_count == 2 and inv.get_amount("Coal") == 2 and furnace.input.is_empty(), "ПКМ по топке возвращает половину запаса")
	await return_coal()
	await create_timer(0.2).timeout
	await click_at(empty_fuel[0].get_center())
	check(furnace.fuel_count == 0 and inv.get_amount("Coal") == 4 and furnace.fuel_remaining > 0.0, "ЛКМ возвращает весь запас, активное топливо продолжает гореть")
	await create_timer(0.2).timeout
	check(fuel_geometry() == empty_fuel, "без запаса во время горения топка и шкала не сдвинулись")
	await return_coal()
	check(furnace.fuel_count == 4 and inv.get_amount("Coal") == 0, "весь уголь вернулся в нижний слот")
	check(station.deposit("Raw Iron") == 0 and inv.get_amount("Raw Iron") == 3, "железная руда в медный способ не ложится")
	check(station.deposit("Raw Copper") == 10 and furnace.input.get("Raw Copper", 0) == 10 and inv.get_amount("Raw Copper") == 0, "медная руда из кармана — во вход")
	await frames(10)
	check(furnace.is_working and furnace.progress_recipe == "Copper Ingot" and station.get_state()[0] == "Smelting", "с рудой и углём печь плавит: %s" % station.get_state()[0])
	await create_timer(0.2).timeout # закончилась анимация загрузки руды
	var fuel: Rect2 = station.work.find_child("Fuel", true, false).get_global_rect()
	var burn: Rect2 = station.work.find_child("Burn", true, false).get_global_rect()
	var coal: Rect2 = station.transfer_cells[0].Control.get_global_rect()
	var ore: Rect2 = station.transfer_cells[1].Control.get_global_rect()
	check_layout()
	check(work_geometry() == furnace_geometry and fuel_geometry() == empty_fuel, "при горении и без топлива геометрия печи одинакова")
	check(fuel.encloses(coal) and fuel.encloses(burn) and coal.get_center().x == ore.get_center().x and coal.position.y == ore.end.y + 4 and station.power_bar == null, "топка %s под рудой %s, без счётчика ватт" % [coal, ore])
	check(ore.get_center().y == furnace_geometry[2].get_center().y and station.transfer_cells[2].Control.get_global_rect().get_center().y == ore.get_center().y and station.bars.size() == 2, "руда, стрелка и слиток на одной высоте, только плавка и горение")
	check(burn.size == Vector2(8, 38) and burn.position == Vector2(coal.end.x + 2, coal.position.y), "полоса горения вплотную к углю")
	await hover(burn.get_center())
	var initial_time: String = station.gauge_tip.text
	await create_timer(0.22).timeout
	var seconds: String = gm.settings.menu_text(" с", " s")
	check(station.gauge_tip.visible and station.gauge_tip.text.ends_with(seconds) and station.gauge_tip.text.to_float() < initial_time.to_float(), "неподвижный курсор видит отсчёт горения")
	await hover(coal.get_center())
	check(not station.gauge_tip.visible, "на угле нет подсказки шкалы")
	var badge: Dictionary = furnace.get_badge()
	check(badge.get("Item") == "Copper Ingot" and badge.get("State") == "working", "значок над печью: медный слиток, работает: %s" % badge)

	print("== Окно перестраивается только при изменениях")
	station.refresh()
	var window_before = station.window
	var work_before = station.work
	var method_before := method()
	station.refresh()
	station.refresh()
	check(station.window == window_before, "ничего не поменялось — окно то же")
	furnace.output["Copper Ingot"] = 4
	station.refresh()
	check(station.window == window_before and station.work != work_before and method() == method_before and has_cell("out", "Copper Ingot", true), "выход обновился, поиск и карман остались")

	print("== Выход: ячейки и перенос мышью")
	var transfer = main.get_node("UI/ItemTransfer")
	furnace.output["Tin Ingot"] = 2
	station._rebuild()
	await frames(3)
	check(station.get_drop_rect().size.x == 420 and ui.panel.get_global_rect().size.x == 621, "два разных выхода сохраняют ширину печи")
	check_layout()
	check(has_cell("out", "Copper Ingot", true) and has_cell("out", "Tin Ingot", true), "в выходе ячейки меди и чужого олова")
	check(transfer._get_window() == station, "окно машины — окно для переноса мышью")
	await take_output("Tin Ingot")
	check(not furnace.output.has("Tin Ingot") and furnace.output.get("Copper Ingot", 0) == 4 and inv.get_amount("Tin Ingot") == 2, "щелчок по ячейке выхода забрал только олово")
	await take_output("Copper Ingot")
	check(furnace.output.is_empty() and inv.get_amount("Copper Ingot") == 4, "щелчок по меди забрал слитки")

	print("== Печь без руды не плавит")
	furnace.input.clear()
	furnace.progress = 0.0
	furnace.progress_recipe = ""
	Engine.time_scale = 4.0
	await create_timer(1.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.is_empty() and not furnace.is_working, "вход пуст — печь стоит")

	print("== Один уголь дожигает две плавки")
	furnace.output.clear()
	furnace.input.clear()
	furnace.fuel_item = ""
	furnace.fuel_count = 0
	furnace.burning_item = ""
	furnace.fuel_remaining = 0.0
	furnace.progress = 0.0
	furnace.progress_recipe = ""
	furnace.put_fuel("Coal", 1)
	station._rebuild()
	check(has_cell("fuel", "", false), "горящий уголь не остаётся иконкой в топке")
	furnace.input["Raw Copper"] = 2
	Engine.time_scale = 8.0
	await create_timer(21.0).timeout
	Engine.time_scale = 1.0
	check(furnace.output.get("Copper Ingot", 0) == 2 and furnace.input.is_empty(), "20 секунд одного угля хватает ровно на две плавки по 10: %s" % [furnace.output])

	print("== Сменить способ мешают чужое сырьё и другой продукт")
	furnace.output["Copper Ingot"] = 4
	furnace.input["Raw Copper"] = 2
	station._view("Iron Ingot")
	station._rebuild()
	check(station.selected == "Copper Ingot" and station.viewed_product == "Iron Ingot" and furnace.auto_recipe == "Copper Ingot", "просмотр продукта только показывает его способы")
	await frames(3)
	await click_row()
	check(station.selected == "Copper Ingot" and furnace.auto_recipe == "Copper Ingot", "во входе медная руда, в выходе медь — способ не сменить")
	station.hovered_kind = "in"
	station.withdraw("Raw Copper")
	station.hovered_kind = "out"
	station.withdraw("Copper Ingot")
	check(furnace.input.is_empty() and furnace.output.is_empty(), "остатки забраны")
	furnace.progress = 0.0
	await frames(3)
	await click_row()
	check(furnace.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot", "печь пуста — способ сменился")
	check(has_cell("in", "Raw Iron", false) and not has_cell("in", "Raw Copper", false), "ячейка входа — руда нового способа")

	print("== ПКМ по выбранному способу снимает выбор")
	await frames(3)
	await click_row(0, false, MOUSE_BUTTON_RIGHT)
	check(furnace.auto_recipe == "" and station.selected == "" and not furnace.auto_pick and station.viewed_product == "Iron Ingot", "выбор снят — печь стоит, видны способы железа")
	check(furnace.put_input("Raw Iron", 2) == 0 and furnace.put_input("Raw Copper", 2) == 0, "без выбранного способа руда не принимается")
	station.refresh()
	check(station.selected == "" and furnace.auto_recipe == "", "обновление окна не выбирает способ само")
	station._pick("Iron Ingot")
	check(furnace.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot", "щелчок снова выбрал способ")

	print("== Потолок выхода")
	station._pick("Copper Ingot")
	furnace.output["Copper Ingot"] = furnace.OUTPUT_LIMIT
	furnace.input["Raw Copper"] = 2
	furnace.fuel_item = "Coal"
	furnace.fuel_count = 5
	await frames(5)
	check(furnace._is_output_full("Copper Ingot") and not furnace.is_working and station.get_state()[0] == "Output full", "50 слитков в выходе — печь стоит")
	station.hovered_kind = "out"
	station.withdraw("Copper Ingot")
	await frames(10)
	check(furnace.is_working or furnace.output.get("Copper Ingot", 0) > 0, "забрали — печь снова плавит")

	print("== Новая печь выбирает способ по первой руде")
	var fresh = put("Stone Furnace", Vector2i(38, 26))
	await open(fresh)
	bus.add_item_to_inventory.emit("Raw Iron", 3)
	check(station.deposit("Raw Iron", 3) == 3 and fresh.auto_recipe == "Iron Ingot" and station.selected == "Iron Ingot" and station.viewed_product == "Iron Ingot", "руда легла, способ выбран по ней")

	print("== Генератор: топливо — способы энергии")
	var generator = put("Burner Generator", Vector2i(34, 30))
	await open(generator)
	check(station.get_products() == [station.POWER] and station.get_product_name(station.POWER) == "Power", "у генератора один продукт — энергия")
	check(station.get_methods(station.POWER).has("Burn Wood") and station.get_methods(station.POWER).has("Burn Coal"), "способы — дерево и уголь")
	station._pick("Burn Wood")
	bus.add_item_to_inventory.emit("Wood", 4)
	bus.add_item_to_inventory.emit("Coal", 2)
	check(station.deposit("Wood") == 4 and generator.input.get("Wood", 0) == 4, "дрова легли во вход")
	check(station.deposit("Coal") == 0, "уголь в способ дерева не ложится")
	check(generator.get_power_supply() > 0.0, "генератор с дровами даёт энергию")

	print("== Сборщик, рецепты и переход к ингредиентам")
	bus.add_item_to_inventory.emit("Iron Gear", 1) # открывает мотор
	var assembler = put("Assembler", Vector2i(38, 30))
	await open(assembler)
	check(work_geometry() == furnace_geometry and station.work.size.y == 88 and station.power_bolt.get_parent().get_global_rect() == coal, "окно, рабочая панель, молния, стрелка и карман совпадают с печью")
	await check_search(assembler)
	await gesture(product_tile("Motor"))
	check(station.viewed_product == "Motor" and assembler.auto_recipe == "", "продукт показывает способ без назначения фильтра")
	var names: Array = []
	for node in method().find_children("*", "Label", true, false):
		names.append(node.text)
	check(not names.has("Copper Wire") and not names.has("Медная проволока") and names.count("+") == 2 and names.has("4"), "только значки, числа и знаки: %s" % [names])
	bus.add_item_to_inventory.emit("Copper Wire", 18)
	bus.add_item_to_inventory.emit("Iron Ingot", 12)
	await frames(3)
	var card = main.get_node("UI/RecipeBook")
	var old_slots: Array = gm.player_inventory_ui.slots.duplicate()
	for item: String in ["Copper Wire", "Iron Ingot", "Iron Gear"]:
		var ingredients: Array = method().find_children("*", "TextureRect", true, false)
		var icon: TextureRect = ingredients.filter(func(node: TextureRect) -> bool: return node.texture == db.get_item_icon(item))[0]
		check(icon.tooltip_text == gm.settings.menu_text({"Copper Wire": "Медная проволока", "Iron Ingot": "Железный слиток", "Iron Gear": "Железная шестерня"}[item], item), "подсказка — только имя " + item)
		await gesture(icon, MOUSE_BUTTON_LEFT, true)
		check(card.is_open and card.item == item and not station.is_open() and assembler.auto_recipe == "" and assembler.input.is_empty() and inv.get_amount("Copper Wire") == 18, "клик по ингредиенту открывает только карточку " + item)
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true
		view.push_input(esc, true)
		await frames(4)
		check(not card.is_open and station.machine == assembler and station.viewed_product == "Motor" and old_slots == gm.player_inventory_ui.slots, "Esc возвращает тот же продукт и карман")
	stock = inv.inventory_list.duplicate()
	await click_row()
	check(assembler.auto_recipe == "Motor" and assembler.input.is_empty() and inv.inventory_list == stock, "ЛКМ назначает мотор без загрузки полного набора")
	await check_power_input()
	check(station.deposit("Copper Wire", 2) == 2 and inv.get_amount("Copper Wire") == 16, "две проволоки вручную переложены во вход")
	stock = inv.inventory_list.duplicate()
	await frames(3)
	for shift: bool in [false, true]:
		await click_row(0, shift)
		check(assembler.auto_recipe == "Motor" and assembler.input == {"Copper Wire": 2} and inv.inventory_list == stock, "%s не дополняет неполный набор" % ("Shift+ЛКМ" if shift else "ЛКМ"))
	await gesture(product_tile("Copper Wire"))
	await click_row(0, true)
	check(assembler.auto_recipe == "Motor" and assembler.input == {"Copper Wire": 2} and inv.inventory_list == stock, "чужие материалы сохраняют фильтр и запасы")
	clear_inventory()
	station.close()
	# Продуктов больше, чем строк в списке, — список прокручивается
	var extra: Array = []
	for item in db.items:
		if extra.size() >= 23:
			break
		if db.is_item_open(item) and db.items[item].get("Type", "") != "Building":
			extra.append(item)
	for n in extra.size():
		db.craftings["Test Part %d" % n] = {Station = "Hand", Ingredients = {"Stone": 1}, Result = extra[n]}
	for n in 5:
		db.craftings["Variant %d" % n] = {Station = "Hand", Ingredients = {"Stone": 1}, Result = "Motor"}
	db.craftings["Variant 1"].Time = 4.0
	db.craftings["Variant 2"].Ingredients = {"Iron Gear": 2, "Stone": 3}
	db.craftings["Variant 3"].Ingredients = {"Iron Ingot": 4, "Stone": 1, "Copper Wire": 6}
	db.craftings["Variant 4"].Ingredients = {"Stone": 1, "Copper Wire": 8, "Iron Ingot": 2, "Iron Gear": 1}
	await open(assembler)
	var single_digit_grid := check_input_grid()
	station.close()
	db.craftings["Variant 2"].Ingredients["Iron Gear"] = 12
	db.craftings["Variant 2"].Amount = 15
	db.craftings["Variant 3"].Ingredients["Copper Wire"] = 16
	db.craftings["Variant 4"].Ingredients = {"Stone": 12, "Copper Wire": 34, "Iron Ingot": 16, "Iron Gear": 12}
	await open(assembler)
	await frames(3)
	check(station.get_products().size() >= 20 and station.get_products().size() <= 30 and station.product_rows.size() == station.get_products().size(), "20–30 уникальных продуктов: %d" % station.get_products().size())
	var bar: VScrollBar = station.list_scroll.get_v_scroll_bar()
	check(bar.max_value > station.list_scroll.size.y + 1.0, "список прокручивается: %s > %s" % [bar.max_value, station.list_scroll.size.y])
	var initial_line: Rect2 = station.work.get_global_rect()
	var initial_grid: Rect2 = ui.get_drop_rect()
	station.list_scroll.scroll_vertical = 9999
	await frames(3)
	var final_product: String = station.product_rows.keys().back()
	var final_button := product_tile(final_product)
	check(station.list_scroll.get_global_rect().encloses(final_button.get_global_rect()), "виден последний продукт " + final_product)
	await gesture(final_button)
	check(station.viewed_product == final_product and assembler.auto_recipe == "Motor", "последний продукт доступен без смены способа")
	station.list_scroll.scroll_vertical = 0
	await frames(3)
	await gesture(product_tile("Motor"))
	var rows: ScrollContainer = station.methods_scroll
	check(rows.size.y == station.METHOD_HEIGHT * 4 + station.LIST_GAP * 3 and rows.get_v_scroll_bar().max_value > rows.size.y, "после четырёх вариантов доступна прокрутка")
	check(ui.panel.size == Vector2(621, 457) and not rows.get_global_rect().intersects(method(4).get_global_rect()), "при двух прокрутках пятый способ за границей четырёх строк")
	assembler.input.clear()
	var grid_before := check_input_grid()
	check(grid_before == single_digit_grid, "двузначные множители не сдвинули столбцы")
	rows.scroll_vertical = 12
	await frames(2)
	var first_visible := method().get_global_rect().intersection(rows.get_global_rect())
	check(first_visible.position.y == rows.get_global_rect().position.y and first_visible.size.y == 28, "частичная прокрутка обрезает плашку до верхнего поля")
	rows.scroll_vertical = 45
	await frames(2)
	check(rows.get_global_rect().encloses(method(4).get_global_rect()) and check_input_grid() == grid_before, "после одного шага прокрутки пятый способ виден целиком")
	rows.scroll_vertical = 9999
	await frames(3)
	check(rows.scroll_vertical > 0 and check_input_grid() == grid_before, "прокрутка не сдвинула столбцы формулы")
	await click_row(station.get_methods("Motor").size() - 1)
	check(assembler.auto_recipe == "Variant 4" and station.methods_scroll.scroll_vertical > 0, "доступен последний вариант, прокрутка сохранена")
	var last := method(station.get_methods("Motor").size() - 1)
	await create_timer(0.2).timeout
	check_layout()
	var bounds := last.get_global_rect()
	check(bounds.end.y == station.methods_scroll.get_global_rect().end.y, "нижний край последнего варианта перед полем рамки")
	check(bounds.end.x + 3 <= station.methods_scroll.get_v_scroll_bar().get_global_rect().position.x, "ползунок не закрывает край формулы даже при покачивании")
	for piece: Control in last.find_children("*", "Control", true, false):
		check(bounds.encloses(piece.get_global_rect()), "четыре ингредиента в одной строке — " + piece.get_class())
	check(station.work.get_global_rect() == initial_line and ui.get_drop_rect() == initial_grid and ui.panel.size.x == initial_line.size.x + 201 and initial_line.end.y + 4 == ui.get_drop_rect().position.y, "четыре входа и выход не расширяют модуль")
	var previous_right := initial_line.position.x
	for cell in station.transfer_cells:
		if cell.Kind == "in":
			var bounds_in: Rect2 = cell.Control.get_global_rect()
			check(bounds_in.position.x - previous_right >= 4 and bounds_in.position.y == initial_line.position.y + 4, "четыре входа в ряд с зазорами")
			previous_right = bounds_in.end.x
		check(cell.Control.size == Vector2(38, 38) and station.get_drop_rect().encloses(cell.Control.get_global_rect()), "ячейка буфера 38 × 38")
	station.list_scroll.scroll_vertical = 9999
	await frames(3)
	var products_y: int = station.list_scroll.scroll_vertical
	var methods_y: int = station.methods_scroll.scroll_vertical
	await gesture(last.get_node("Inputs").get_child(0))
	check(card.is_open and card.item == "Stone" and not station.is_open(), "из последней строки открылась карточка первого ингредиента")
	var back := InputEventKey.new()
	back.keycode = KEY_ESCAPE
	back.pressed = true
	view.push_input(back, true)
	await frames(6)
	check(station.is_open() and station.viewed_product == "Motor" and station.selected == "Variant 4" and products_y > 0 and methods_y > 0 and station.list_scroll.scroll_vertical == products_y and station.methods_scroll.scroll_vertical == methods_y, "Esc вернул оба смещения и активный фильтр")
	await gesture(station.window.find_child("Close", true, false))
	check(not station.is_open(), "закрытие крестиком")
	assembler.stop()
	for n in 5:
		db.craftings.erase("Variant %d" % n)
	for n in extra.size():
		db.craftings.erase("Test Part %d" % n)

	print("== Сохранённый рецепт диска, четыре входа без сжатия")
	assembler.select_recipe("Data Disk 4K")
	await open(assembler)
	var wide_frame: Rect2 = ui.panel.get_global_rect()
	var wide_line: Rect2 = station.work.get_global_rect()
	var wide_pocket: Rect2 = ui.get_drop_rect()
	check(station.transfer_cells.size() == 5 and wide_line.size == Vector2(420, 88) and wide_frame.size.x == 621 and wide_frame.size.y <= 457, "диск 4К, четыре буфера в один ряд")
	# Номинал улучшенного сборщика с двумя моторами. Проверяем самый длинный текст в этой же сетке.
	var old_watts: float = assembler.power_use
	var old_grid = assembler.network
	assembler.power_use = 120.0
	assembler.network = load("res://Entities/Buildings/power_network.gd").new()
	var visible_row := method()
	assembler.input.assign(db.craftings["Data Disk 4K"].Ingredients)
	station.refresh()
	await frames(3)
	var progress: Control = station.work.find_child("Progress", true, false)
	var arrow_rect := progress.get_global_rect()
	var output_rect: Rect2 = station.transfer_cells.back().Control.get_global_rect()
	await hover(station.power_bar.get_global_rect().get_center())
	check_gauge_tip("0 / 120" + gm.settings.menu_text(" Вт", " W"))
	check(method() == visible_row and station.power_bolt.modulate == palette.STEEL and station.power_bar.ratio == 0.0, "станок ждёт питания")
	assembler.network.satisfaction = 119.9 / 120.0
	station.refresh()
	await frames(3)
	check(method() == visible_row and station.power_bolt.modulate == palette.YELLOW and is_equal_approx(station.power_bar.ratio, 119.9 / 120.0), "дробная нагрузка без перестройки способов")
	check_gauge_tip("119.9 / 120" + gm.settings.menu_text(" Вт", " W"))
	check(progress.get_global_rect() == arrow_rect and station.transfer_cells.back().Control.get_global_rect() == output_rect, "дробная нагрузка до 120 Вт не сдвинула стрелку и выход")
	check_layout()
	assembler.paused = true
	station.refresh()
	await frames(2)
	check_gauge_tip("0 / 120" + gm.settings.menu_text(" Вт", " W"))
	check(method() == visible_row and station.power_bar.ratio == 0.0 and station.power_bolt.modulate == palette.STEEL, "пауза без пересоздания строки")
	assembler.paused = false
	assembler.input.clear()
	assembler.power_use = old_watts
	assembler.network = old_grid
	station.refresh()
	await frames(3)
	check(method() == visible_row and station.power_bar.ratio == 0.0 and station.work.find_child("Progress", true, false).get_global_rect() == arrow_rect, "после расходования сырья остаются тот же рецепт и ось")
	await gesture(product_tile("Motor"))
	await gesture(station.search_field)
	key(KEY_M, 109)
	await frames(3)
	check(station.viewed_product == "Motor" and station.selected == "Data Disk 4K" and ui.panel.get_global_rect() == wide_frame and station.work.get_global_rect() == wide_line and ui.get_drop_rect() == wide_pocket, "диск → мотор → поиск, неподвижная рамка, буферы и карман")
	key(KEY_ESCAPE)
	station.close()
	assembler.stop()

	print("== Длинное время плавки с одной спиралью")
	var smelter = put("Alloy Smelter", Vector2i(40, 26))
	smelter.select_recipe("Bronze Ingot")
	smelter.install_upgrade("Heating Coil")
	await open(smelter)
	var duration: Label = method().get_node("Time")
	check(duration.text == gm.settings.menu_text("13.3с", "13.3s") and duration.size.x >= 40 and method().get_global_rect().encloses(duration.get_global_rect()), "дробное время помещается в строке целиком")
	station.close()

	print("== Верстак: выбрал способ, положил — делает сам")
	var bench = put("Workbench", Vector2i(30, 26))
	await open(bench)
	check(station.machine == bench and station.selected == "", "окно верстака, способ не выбран")
	station._pick("Workbench Iron Gear")
	bus.add_item_to_inventory.emit("Iron Ingot", 6)
	check(station.deposit("Iron Ingot") == 6 and bench.input.get("Iron Ingot", 0) == 6 and inv.get_amount("Iron Ingot") == 0, "железо легло во вход верстака")
	check(bench.get_insert_space("Iron Ingot") == 0, "руки в верстак не кладут")
	Engine.time_scale = 4.0
	await create_timer(9.0).timeout
	Engine.time_scale = 1.0
	check(bench.output.get("Iron Gear", 0) == 3 and bench.input.is_empty(), "верстак сам сделал 3 шестерни: %s" % bench.output)

	print("== Окно лёгкое: мир не темнеет, значки рисуются")
	var dim = main.get_node("UI/WindowDim")
	await frames(20)
	check(station.is_open() and not dim.visible, "окно машины мир не затемняет")
	var badges = main.get_node("MachineBadges")
	check(badges.entries.any(func(entry: Array) -> bool: return entry[2] == bench), "значок над верстаком в списке модуля")

	print("== Окна закрывают друг друга")
	var book = main.get_node("UI/RecipeBook")
	book.open()
	check(book.is_open and not station.is_open(), "книга рецептов закрыла окно станции")
	await open(bench)
	check(station.is_open() and not book.is_open, "окно станции закрыло книгу")
	var crate = put("Storage Crate", Vector2i(30, 30))
	gm.storage_panel.open(crate)
	await frames(2)
	check(gm.storage_panel.is_open() and not station.is_open(), "открылся ящик — окно станции закрылось")
	gm.storage_panel.close()
	await open(furnace)
	gm.player.global_position = Vector2(80, 29) * 16.0
	await frames(3)
	check(not station.is_open(), "отошёл — окно закрылось")
	gm.player.global_position = Vector2(36, 29) * 16.0 + Vector2(8, 8)
	await open(furnace)
	b.dismantle(Vector2i(34, 26))
	await frames(3)
	check(not station.is_open(), "печь разобрана — окно закрылось")

	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
