extends SceneTree

# Пошаговая проверка шаблонов: нет в наличии, но сеть скрафтит — жёлтым
var main: Node
var gm
var bus
var b
var menu
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_craftable.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func gear_label() -> Label:
	for detail in menu.ingredients_list.get_children():
		if detail.item == "Iron Gear":
			return detail.amount_label
	return null

func refresh() -> void:
	menu._select_recipe("Motor", false)
	await frames(2)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	b = gm.buildings
	menu = gm.crafting_menu
	for x in range(24, 56):
		for y in range(12, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	# Клетка 16: машины 2x2 в ряд, кабель под их верхним рядом и вниз к терминалу
	var cells := {
		Vector2i(30, 20): "Burner Generator", Vector2i(32, 20): "Network Core", Vector2i(34, 20): "Storage Drive",
		Vector2i(36, 20): "Pattern Provider", Vector2i(38, 20): "Crafting CPU", Vector2i(40, 20): "Assembler",
		Vector2i(36, 24): "Network Terminal",
	}
	for x in range(30, 42):
		bus.add_item_to_inventory.emit("Data Cable", 1)
		b.place("Data Cable", Vector2i(x, 20))
	for y in [21, 22, 23, 24]:
		bus.add_item_to_inventory.emit("Data Cable", 1)
		b.place("Data Cable", Vector2i(36, y))
	for cell in cells:
		bus.add_item_to_inventory.emit(cells[cell], 1)
		b.place(cells[cell], cell)
	b.get_building(Vector2i(30, 20)).enqueue("Burn Coal", 50)
	var drive = b.get_building(Vector2i(34, 20))
	drive.add("Data Disk 4K", 4)
	drive.insert_item("Copper Wire", 10)
	drive.insert_item("Iron Ingot", 3)
	drive.insert_item("Blank Pattern", 2)
	var provider = b.get_building(Vector2i(36, 20))
	provider.patterns.assign(["Iron Gear"])
	gm.player.global_position = Vector2(18, 13) * 32.0 + Vector2(16, 16)
	await frames(10)
	menu.open(null)
	await frames(3)
	check(menu.network != null and menu.network.is_online, "меню у терминала видит сеть")
	await refresh()
	var label: Label = gear_label()
	check(label != null and label.modulate == gm.TEXT_CRAFTABLE and label.text.contains("craft"), "шестерни нет, но сеть скрафтит — жёлтым: " + (label.text if label else "-"))
	check(menu.network.can_autocraft("Iron Gear", 1) and not menu.network.can_autocraft("Iron Gear", 2), "железа на 1 шестерню, а на 2 уже нет")
	# железо нужно и шестерне (2), и мотору (2): по отдельности хватает, вместе — нет
	check(menu.craft_hint.text == "Missing: 1 Iron Ingot" and menu.craft_hint.modulate == gm.TEXT_BAD and menu.craft_button.disabled, "весь заказ целиком: " + menu.craft_hint.text)
	drive.insert_item("Iron Ingot", 1)
	await refresh()
	check(menu.craft_hint.text == "Missing parts will be autocrafted first" and menu.craft_hint.modulate == gm.TEXT_CRAFTABLE, "железа хватает: " + menu.craft_hint.text)
	check(not menu.craft_button.disabled, "Craft доступен без Encode")
	if OS.get_environment("SHOTS_DIR") != "":
		root.mouse_exited.emit()
		await frames(4)
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS_DIR") + "/craftable.png")

	print("== Craft докрафчивает недостающее")
	var cpu = b.get_building(Vector2i(38, 20))
	menu._on_craftbutton_pressed()
	var steps: Array = cpu.order.get("Steps", []).map(func(step): return step["Recipe"])
	check(steps == ["Iron Gear", "Motor"] and cpu.order["Steps"][-1]["Manual"], "заказ: шестерня в сети, мотор — руками: %s" % [steps])
	check(not menu.network.has_pattern("Motor"), "мотор не кодировали")
	Engine.time_scale = 4.0
	await create_timer(4.0).timeout
	Engine.time_scale = 1.0
	check(gm.player.inventory.get_amount("Motor") == 1, "мотор в инвентаре: %d" % gm.player.inventory.get_amount("Motor"))
	check(cpu.order.is_empty() and drive.get_extractable("Iron Ingot") == 0, "железо потрачено, ядро свободно")

	print("== Проваливание по ингредиентам")
	drive.insert_item("Iron Ingot", 4)
	menu.order_message_end = 0
	await refresh()
	check(not menu.nav_bar.visible, "из списка — без пути")
	menu._open_ingredient("Iron Gear")
	await frames(2)
	check(menu.selected_recipe == "Iron Gear" and menu.nav_bar.visible and menu.nav_path.text == "Motor", "щелчок по шестерне, путь: " + menu.nav_path.text)
	menu._open_ingredient("Iron Ingot")
	await frames(2)
	check(menu.variant_recipes.size() >= 2 and menu.variant_box.visible, "у слитка несколько рецептов: %s" % [menu.variant_recipes])
	check(menu.craft_hint.text.begins_with("Made in") and menu.craft_button.disabled, "чужая машина: " + menu.craft_hint.text)
	var first: String = menu.selected_recipe
	menu._switch_variant(1)
	check(menu.selected_recipe != first and menu.variant_recipes.has(menu.selected_recipe), "стрелка — другой рецепт: " + menu.selected_recipe)
	var raw: String = "Raw Iron"
	menu._open_ingredient(raw)
	await frames(2)
	check(menu.info_item == raw and menu.name_label.text == "???" and menu.description_label.text == "Not discovered yet", "неизученное сырьё — ???")
	menu._go_back()
	gm.discover(raw)
	menu._open_ingredient(raw)
	await frames(2)
	check(menu.name_label.text == raw and menu.description_label.text.contains("Raw material: break"), "сырьё: откуда брать — " + menu.description_label.text.replace("\n", " | "))
	check(not menu.recipe_container.get_node("Craft").visible, "у сырья нет кнопок крафта")
	menu._go_back()
	menu._go_back()
	check(menu.selected_recipe == "Iron Gear", "назад — шестерня")
	menu._go_back()
	check(menu.selected_recipe == "Motor" and not menu.nav_bar.visible, "назад — мотор, путь пропал")
	menu._open_ingredient("Iron Gear")
	menu._on_entry_selected(menu.entries.keys()[0])
	check(menu.history.is_empty() and not menu.nav_bar.visible, "выбор в списке сбрасывает путь")
	menu._select_recipe("Motor", false)
	await frames(2)

	# На каком-то этапе не хватает — красным
	drive.extract_item("Iron Ingot", drive.get_extractable("Iron Ingot"))
	menu.order_message_end = 0
	await refresh()
	label = gear_label()
	check(label != null and label.modulate == gm.TEXT_BAD and not label.text.contains("craft"), "без железа шестерня красная")
	check(menu.craft_hint.text == "Not enough resources", "подсказка: не хватает ресурсов")

	# Без ассемблера ручной шаблон некому выполнить
	drive.insert_item("Iron Ingot", 3)
	bus.cell_dismantle.emit(Vector2(20, 10) * 32.0 + Vector2(16, 16))
	await frames(3)
	await refresh()
	label = gear_label()
	check(b.buildings.get(Vector2i(40, 20)) == null and label != null and label.modulate == gm.TEXT_BAD, "без ассемблера шестерня красная")
	print("FAILURES: ", failures)
	quit(failures)
