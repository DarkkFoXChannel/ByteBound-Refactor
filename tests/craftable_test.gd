extends SceneTree

# Старое окно крафта: нехватка ингредиента — красным, проваливание по ингредиентам и назад.
# Сырьё — только из кармана: склад сети крафт не трогает, автокрафта нет
var main: Node
var gm
var bus
var menu
var db
var pocket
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

# Открыта шестерня: её рецепт или, если здесь её не сделать, сама шестерня
func shows_gear() -> bool:
	return menu.info_item == "Iron Gear" or (menu.selected_recipe != "" and db.get_recipe_result(menu.selected_recipe) == "Iron Gear")

func refresh() -> void:
	menu._select_recipe("Motor", false)
	await frames(2)

func run() -> void:
	await frames(5)
	bus = root.get_node("EventBus")
	menu = gm.crafting_menu
	db = root.get_node("Database")
	pocket = gm.player.inventory
	bus.add_item_to_inventory.emit("Copper Wire", 10)
	bus.add_item_to_inventory.emit("Iron Ingot", 3)
	gm.discover("Iron Gear")
	menu.open(null)
	await frames(3)
	await refresh()
	var label: Label = gear_label()
	check(label != null and label.modulate == gm.TEXT_BAD and not label.text.contains("craft"), "шестерни в кармане нет — красная: " + (label.text if label else "-"))
	check(menu.craft_hint.text == "Not enough resources" and menu.craft_button.disabled, "Craft недоступен: " + menu.craft_hint.text)
	check(not menu.get_node("%OrderButtonBackground").visible and not menu.get_node("%LinkLabel").visible, "кнопки Encode / Order и строки сети нет")

	print("== Проваливание по ингредиентам")
	await refresh()
	check(not menu.nav_bar.visible, "из списка — без пути")
	menu._open_ingredient("Iron Gear")
	await frames(2)
	check(shows_gear() and menu.nav_bar.visible and menu.nav_path.text == "Motor", "щелчок по шестерне, путь: " + menu.nav_path.text)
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
	check(shows_gear(), "назад — шестерня")
	menu._go_back()
	check(menu.selected_recipe == "Motor" and not menu.nav_bar.visible, "назад — мотор, путь пропал")
	menu._open_ingredient("Iron Gear")
	menu._on_entry_selected(menu.entries.keys()[0])
	check(menu.history.is_empty() and not menu.nav_bar.visible, "выбор в списке сбрасывает путь")

	print("== Хватает — белым")
	bus.add_item_to_inventory.emit("Iron Gear", 1)
	await refresh()
	label = gear_label()
	check(label != null and label.modulate == Color.WHITE, "шестерня в кармане — белая")
	bus.remove_item_from_inventory.emit("Iron Ingot", pocket.get_amount("Iron Ingot"))
	await refresh()
	check(menu.craft_hint.text == "Not enough resources", "без железа — не хватает ресурсов")
	print("FAILURES: ", failures)
	quit(failures)
