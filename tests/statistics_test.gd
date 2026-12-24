extends SceneTree

# Ввод идёт только в игровой viewport. Не перемещаем системный курсор.
var gm
var main: Node
var stats
var bar
var bus
var failures := 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_statistics.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_statistics.sav"
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.size = Vector2i(1280, 720)
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	stats = main.get_node("UI/RecipeBook")
	bar = main.get_node("UI/TopBar")
	run.call_deferred()
	create_timer(30).timeout.connect(func() -> void: quit(1))

func check(ok: bool, label: String) -> void:
	print("  ok " if ok else "  FAIL ", label)
	if not ok:
		failures += 1

func frames(n: int = 3) -> void:
	for i in n:
		await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)

func click(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)

func place(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	gm.buildings.place(item, cell)
	return gm.buildings.get_building(cell)

func test_periods() -> void:
	var h = load("res://Core/Managers/factory_history.gd").new()
	for second in 330:
		h.record("Coal", 1, 2 if second >= 300 else 0)
		h.power("Electric Drill", 0, 20, 1)
		h.power("Burner Generator", 40, 0, 1)
		h.advance(1)
	check(h.samples.size() == 300 and h.report("items", 300).seconds == 300, "5 min")
	for period: int in [30, 60, 300]:
		var rate := Vector2(60, 3600.0 / period)
		check(h.report("items", period).rates.Coal.is_equal_approx(rate), "Coal /min %d" % period)
		var total := Vector2.ZERO
		var series: Array = h.series("Coal", period, 60)
		for point in series:
			total += point
		check(series.size() <= 60 and (total / series.size()).is_equal_approx(rate), "график %d" % period)
		check(h.report("power", period).grid.is_equal_approx(Vector2(40, 20)), "W %d" % period)
	h.reset()
	h.record("Iron Ingot", 2, 0)
	for i in 6:
		h.advance(1)
	check(h.report("items", 300).rates["Iron Ingot"].x == 20.0, "неполный период")

func test_live_power() -> void:
	var b = gm.buildings
	var language: String = gm.settings.menu_language
	gm.settings.menu_language = "en"
	bus.statistics_requested.emit(true)
	check(stats.grid_now == Vector2.ZERO and stats.installed_watts == 0, "новая игра без источников")
	var burner = place("Burner Generator", Vector2i(14, 11))
	var load_machine = place("Electric Furnace", Vector2i(18, 11))
	load_machine.put_input("Raw Iron", 2)
	load_machine.enqueue("Electric Iron Ingot", 1)
	b.networks[0].update(0.1)
	stats._refresh(false)
	check(stats.installed_watts == 40 and stats.grid_now == Vector2.ZERO, "нет топлива — номинал сохранён, потребление нулевое")
	var extra = place("Burner Generator", Vector2i(21, 11))
	for source in [burner, extra]:
		source.put_input("Coal", 1)
		source.enqueue("Burn Coal", 1)
	b.networks[0].update(0.1)
	stats._period(300)
	var production = stats.metrics.get_child(0).get_child(1)
	for col: Control in stats.metrics.get_children():
		check(col.get_child(0).get_theme_font("font") == UiText.THEME.default_font, "подпись энергосети Medium")
	for value: Label in stats.grid_numbers:
		check(value.get_theme_font("font") == UiText.THEME.get_font("font", "Button"), "текущее значение SemiBold")
	check(production.get_child(1).get_theme_font("font") == UiText.THEME.default_font, "номинал в скобках Medium")
	check(production.get_child(0).text == "40 W" and production.get_child(1).text == "(max. 80 W)" and stats.report.grid == Vector2.ZERO, "половина нагрузки до первого отсчёта истории")
	load_machine.paused = true
	extra.paused = true
	b.networks[0].update(0.1)
	stats._process(0.0)
	check(stats.grid_now == Vector2.ZERO and stats.installed_watts == 80 and production.get_child(0).text == "0 W", "сняли нагрузку, один источник на паузе")
	load_machine.paused = false
	b.networks[0].update(0.1)
	burner._physics_process(0.1)
	extra._physics_process(0.1)
	stats.open("Burner Generator")
	check(stats.metrics.get_child(0).text == "Built on map: 2" and stats.metrics.get_child(1).text == "Active: 1" and stats.metrics.get_child(3).text == "Idle: 1", "две машины 2×2, одна работает")
	bus.statistics_requested.emit(true)
	b.dismantle(extra.cell)
	var turbine = place("Steam Turbine", Vector2i(24, 11))
	var panel = place("Solar Panel", Vector2i(27, 11))
	stats._refresh(false)
	check(stats.installed_watts == 170, "после удаления генератора учтены пустая турбина и солнечная панель")
	stats.close()
	for device in [burner, load_machine, turbine, panel]:
		b.dismantle(device.cell)
	b.history.reset()
	gm.settings.menu_language = language

func run() -> void:
	await frames()
	test_periods()
	var inv = gm.player_inventory_ui
	var h = gm.buildings.history
	var badges = main.get_node("MachineBadges")
	gm.is_mouse_in_window = true
	gm.player.global_position = gm.world.terrain.map_to_local(Vector2i(20, 16))
	gm.camera.snap_to_player()
	for x in range(13, 30):
		for y in range(10, 23):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	check(stats.size == Vector2(1280, 720), "1280×720 %s" % stats.size)
	key(KEY_TAB)
	key(KEY_P)
	await frames()
	check(stats.visible and not stats.energy and not inv.panel.visible and not paused, "Tab → P")
	check(not inv.dismiss.is_visible_in_tree() and not main.get_node("UI/BuildMenu").is_visible_in_tree(), "сводка скрывает оба блока нижней панели")
	check(not stats.rows.is_empty() and stats.report.rates.is_empty() and stats.rows[stats.item].text.begins_with("0/"), "пустой мир с каталогом и нулями")
	key(KEY_ESCAPE)
	await frames()
	check(not stats.visible and inv.slots[17].is_visible_in_tree() and not paused, "Esc возвращает инвентарь")
	check(inv.dismiss.is_visible_in_tree() and not main.get_node("UI/BuildMenu").is_visible_in_tree(), "после сводки инвентарь без стройки")
	key(KEY_TAB)
	test_live_power()
	var furnace = place("Electric Furnace", Vector2i(17, 16))
	var crate = place("Warehouse", Vector2i(22, 16))
	var generator = place("Burner Generator", Vector2i(20, 11))
	gm.station_window.open(furnace)
	await frames()
	check(gm.station_window.is_open() and inv.slots[17].is_visible_in_tree(), "станок и инвентарь")
	key(KEY_P)
	await frames()
	check(stats.visible and not gm.station_window.is_open(), "станок → P")
	key(KEY_ESCAPE)
	await frames()
	check(gm.station_window.machine == furnace, "P → Esc вернул ту же печь")
	gm.storage_panel.open(crate)
	await frames()
	check(gm.storage_panel.is_open() and inv.slots[17].is_visible_in_tree(), "склад и инвентарь")
	bar._refresh()
	await frames()
	click(bar.sections.energy.Section.get_global_rect().get_center())
	await frames()
	check(stats.visible and stats.energy and not gm.storage_panel.is_open(), "склад → сети")
	click(bar.get_node("EngineerBook").get_global_rect().get_center())
	check(stats.visible and not stats.energy, "сети → предметы")
	click(bar.sections.energy.Section.get_global_rect().get_center())
	check(stats.visible and stats.energy, "предметы → сети")
	key(KEY_TAB)
	await frames()
	check(not stats.visible and inv.slots[17].is_visible_in_tree(), "сводка → Tab")
	stats.close()
	h.reset()
	crate.add("Raw Iron", 3)
	furnace.put_input("Raw Iron", crate.extract_item("Raw Iron", 2))
	generator.put_input("Coal", 2)
	generator.enqueue("Burn Coal", 2)
	check(h.current.items.is_empty(), "перенос и загрузка не считаются производством")
	furnace.enqueue("Electric Iron Ingot", 1)
	for i in 245:
		await physics_frame
	var r: Dictionary = h.report("items", 60)
	print("cycles ", r)
	check(r.rates.get("Iron Ingot", Vector2.ZERO) == Vector2(15, 0) and r.rates.get("Raw Iron", Vector2.ZERO) == Vector2(0, 15), "1 цикл за 4 с")
	crate.add("Iron Ingot", furnace.extract_item("Iron Ingot", 1))
	check(h.current.items.is_empty() and crate.get_stock("Iron Ingot") == 1, "выгрузка без повторного выпуска")
	var second = place("Electric Furnace", Vector2i(16, 13))
	second.put_input("Raw Iron", 2)
	second.auto_recipe = "Electric Iron Ingot"
	second.output["Iron Ingot"] = 50
	furnace.paused = true
	h.reset()
	for i in 4:
		gm.buildings.networks[0].update(1.0)
		second._physics_process(1.0)
		h.advance(1.0)
	check(h.report("items", 30).rates.is_empty() and h.report("power", 30).grid == Vector2.ZERO, "полный выход и нулевая нагрузка")
	stats.open("Iron Ingot")
	check(stats.machines.get_child_count() >= 1 and stats.rows["Iron Ingot"].text.begins_with("0/"), "настроенная печь с полным выходом видна с нулём")
	stats.close()
	furnace.paused = false
	second.extract_item("Iron Ingot", 1)
	furnace.auto_recipe = "Electric Iron Ingot"
	h.reset()
	for i in 8:
		gm.buildings.networks[0].update(1.0)
		second._physics_process(1.0)
		furnace._physics_process(1.0)
		h.advance(1.0)
	var sources: Dictionary = h.machine_rates("Iron Ingot", 30)
	check(sources.size() == 2 and sources[furnace.get_instance_id()].cell == furnace.cell and sources[second.get_instance_id()].rate == Vector2(7.5, 0), "два производителя на разных клетках")
	check(h.machine_rates("Raw Iron", 30).size() == 2 and h.report("items", 30).rates.get("Raw Iron") == Vector2(0, 15) and h.report("items", 30).rates.get("Iron Ingot") == Vector2(15, 0), "два потребителя, без удвоения")
	check(h.report("power", 30).grid.x == h.report("power", 30).grid.y and h.report("power", 30).grid.x > 0, "фактическая мощность при дефиците")
	var loads: Dictionary = h.machine_rates("Electric Furnace", 30, true)
	check(loads.size() == 2 and loads[furnace.get_instance_id()].rate + loads[second.get_instance_id()].rate == h.report("power", 30).rates["Electric Furnace"], "фактические ватты по двум печам")
	bar._refresh()
	await frames()
	var energy_pos: Vector2 = bar.sections.energy.Section.get_global_rect().get_center()
	click(energy_pos)
	await frames()
	check(stats.visible and stats.energy and stats.item == "", "энергия → общая сеть")
	click(stats.rows["Burner Generator"].get_global_rect().get_center())
	await frames()
	check(stats.item == "Burner Generator" and not stats.chart.points.is_empty() and stats.chart.points[0].y == 0, "вклад одного типа машин")
	click(stats.rows["Burner Generator"].get_global_rect().get_center())
	await frames()
	check(stats.item == "" and stats.chart.points[0].y > 0, "повторный клик возвращает всю сеть")
	key(KEY_P)
	check(stats.visible and not stats.energy, "энергетика → P")
	click(energy_pos)
	check(stats.visible and stats.energy, "производство → кнопка энергии")
	stats.open("Iron Ingot")
	await frames()
	check(stats.machines.get_child_count() == 2 and stats.rows["Iron Ingot"].text.begins_with("+"), "две печи и положительный баланс")
	check(stats.rows["Raw Iron"].text.begins_with("-"), "отрицательный баланс сырья")
	var zoom_before: int = gm.camera.zoom_level
	var scroll = stats.list_scroll
	for i in 40:
		click(scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await frames()
	var vbar = scroll.get_v_scroll_bar()
	check(vbar.max_value > vbar.page and vbar.value + vbar.page >= vbar.max_value and gm.camera.zoom_level == zoom_before, "прокрутка до конца без зума")
	var last: String = stats.rows.keys().back()
	click(stats.rows[last].get_global_rect().get_center())
	await frames()
	check(stats.item == last, "последняя строка")
	click(stats.periods[300].get_global_rect().get_center())
	check(stats.period == 300 and stats.chart.period == 300, "5 минут")
	click(stats.periods[30].get_global_rect().get_center())
	check(stats.period == 30 and stats.chart.period == 30, "30 секунд")
	click(scroll.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	check(not gm.player.is_attacking and not gm.storage_panel.is_open() and not gm.station_window.is_open(), "нет кликов в мир")
	key(KEY_M)
	await frames()
	check(not stats.visible and gm.camera.is_map_view and not badges.visible and not bar.visible, "сводка → карта")
	key(KEY_ESCAPE)
	check(not gm.camera.is_map_view and not paused, "Esc с карты")
	print("FAILURES: ", failures)
	quit(failures)
