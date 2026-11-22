extends SceneTree

# Кнопка заданий сверху слева: значок книги, панель по наведению, активные
# задания с требованиями и прогрессом, переход к следующей цели, награды,
# задержка скрытия и поведение на карте

var main: Node
var gm
var bus
var hud
var tutorial
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.save_manager.save_path = "user://test_quest_hud.sav"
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

# Все подписи внутри узла: заголовок, названия заданий, требования, прогресс
func texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node is Label:
		found.append((node as Label).text)
	for child in node.get_children():
		found.append_array(texts(child))
	return found

func has_text(line: String) -> bool:
	return texts(hud._rows).has(line)

func run() -> void:
	await frames(8)
	hud = main.get_node("UI/QuestHud")
	tutorial = gm.tutorial
	tutorial.load_save_data({})
	for i in 120:
		if hud.visible:
			break
		await process_frame

	print("== Кнопка и панель")
	check(is_instance_valid(hud), "панель заданий есть в игре")
	check(hud.is_inside_tree() and hud.visible, "в игре панель видна")
	check(hud._button.position == Vector2(16, 6) and hud._button.size == Vector2(28, 28), "кнопка сверху слева, 28×28")
	check(hud._button_icon.texture.get_size() == Vector2(9, 9), "значок книги — белый пиксельный рисунок")
	check(hud._panel.position.y > hud._button.position.y + hud._button.size.y, "панель раскрывается под кнопкой")
	check(is_equal_approx(hud._panel.custom_minimum_size.x, 320.0), "ширина панели 320")
	check(hud._button.mouse_filter == Control.MOUSE_FILTER_STOP and hud._panel.mouse_filter == Control.MOUSE_FILTER_STOP, "кнопка и панель перехватывают мышь")
	check(not hud.is_panel_open() and not hud._panel.visible, "сначала панель закрыта")

	hud._on_button_entered()
	hud._refresh()
	check(hud.is_panel_open() and hud._panel.visible, "наведение на кнопку раскрывает панель")
	check(has_text("Задания"), "в панели заголовок «Задания»")
	check(has_text("Собери древесину") and has_text("Собери камень"), "активные задания названы: дерево и камень")
	check(has_text("Wood") and has_text("0 / 10"), "требование и прогресс: 0 из 10")
	check(not has_text("0 / 5"), "числа всех целей игроку не показываются")

	print("== Прогресс")
	bus.add_item_to_inventory.emit("Wood", 4)
	hud._refresh()
	check(has_text("4 / 10"), "добыли 4 — панель обновилась")
	bus.add_item_to_inventory.emit("Wood", 10)
	hud._refresh()
	check(has_text("14 / 10"), "излишек виден: 14 из 10")
	tutorial._check_goals()
	hud._refresh()
	check(has_text("Собери древесину") and has_text("награда"), "условия выполнены — задание ждёт награды")
	check(not has_text("Построй верстак"), "следующее задание не открылось до награды")
	check(hud._toast.visible and hud._toast_title.text == "Условия выполнены: Собери древесину", "готовность показана плашкой у кнопки")

	print("== Награда")
	check(hud._button_icon.modulate.is_equal_approx(Color("ff9a3c")), "кнопка горит оранжевым, пока награда не получена")
	check(has_text("Есть неполученные награды"), "внизу панели строка о наградах")
	tutorial.claim_reward("FirstWood")
	hud._refresh()
	check(has_text("Собери камень") and has_text("Stone"), "после награды остаётся задание на камень")
	check(not has_text("Собери древесину"), "завершённое задание ушло из активных")
	check(hud._button_icon.modulate.is_equal_approx(Color("eef1f7")), "наград нет — книга снова белая")
	check(not has_text("Есть неполученные награды"), "строка о наградах ушла")
	check(hud._toast.visible and hud._toast_title.text == "Задание завершено: Собери древесину", "завершение показано плашкой")

	print("== Задержка скрытия")
	hud._on_button_entered()
	check(hud.is_panel_open(), "панель открыта")
	hud._on_button_exited()
	await create_timer(0.3).timeout
	check(not hud.is_panel_open(), "курсор ушёл — панель закрылась с задержкой")
	hud._on_button_entered()
	hud._on_button_exited()
	hud._on_panel_entered()
	await create_timer(0.3).timeout
	check(hud.is_panel_open(), "мышь перешла с кнопки на панель — панель осталась")
	hud._on_panel_exited()
	await create_timer(0.3).timeout
	check(not hud.is_panel_open(), "мышь ушла с панели — панель закрылась")

	print("== Клик")
	var requested: Array[int] = [0]
	hud.questbook_requested.connect(func() -> void: requested[0] += 1)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	hud._on_button_input(click)
	check(requested[0] == 1, "клик по кнопке просит открыть квестбук")

	print("== Карта")
	gm.camera.set_map_view(true)
	await frames(2)
	check(not hud.visible and not hud.is_panel_open(), "на карте кнопки и панели нет")
	gm.camera.set_map_view(false)
	await frames(2)
	check(hud.visible, "вернулись — кнопка снова видна")

	print("== Все задания выполнены")
	for chapter in load("res://Questbook/questbook_data.gd").all_chapters():
		for quest in chapter.Quests:
			tutorial.completed[quest.Id] = true
	hud._on_button_entered()
	hud._refresh()
	check(has_text("Все задания завершены"), "пустой список подписан")

	print("FAILURES: ", failures)
	quit(failures)
