extends SceneTree

# Квестбук: данные глав и заданий, открытие кнопкой, оглавление слева,
# карта заданий справа, пустая глава, Esc и карта мира

var main: Node
var gm
var bus
var book
var hud
var data
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.save_manager.save_path = "user://test_questbook.sav"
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

func texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node is Label:
		found.append((node as Label).text)
	for child in node.get_children():
		found.append_array(texts(child))
	return found

func has_text(line: String) -> bool:
	return texts(book).has(line)

func button_texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node is Button:
		found.append((node as Button).text)
	for child in node.get_children():
		found.append_array(button_texts(child))
	return found

func has_button(line: String) -> bool:
	return button_texts(book).has(line)

func find_button(node: Node) -> Button:
	if node is Button:
		return node as Button
	for child in node.get_children():
		var found: Button = find_button(child)
		if found != null:
			return found
	return null

# Отпускание кнопки: узлы карты срабатывают на отпускание, чтобы карту можно было тянуть
func release() -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	return event

func click() -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event

func key(code: int) -> void:
	for is_pressed in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.pressed = is_pressed
		event.keycode = code
		event.physical_keycode = code
		Input.parse_input_event(event)
		await frames(2)

func run() -> void:
	await frames(8)
	book = main.get_node("UI/Questbook")
	hud = main.get_node("UI/QuestHud")
	data = load("res://Questbook/questbook_data.gd")
	var tutorial = gm.tutorial
	tutorial.load_save_data({})

	print("== Данные")
	check(data.GROUPS.size() == 4, "четыре эпохи: %d" % data.GROUPS.size())
	check(data.all_chapters().size() == 6, "шесть глав в оглавлении")
	var first: Dictionary = data.first_chapter()
	check(String(first.Id) == "start" and String(first.Title) == "Начало", "первая глава — «Начало»")
	var quests: Array = first.Quests
	check(quests.size() >= 3, "в первой главе есть задания: %d" % quests.size())
	var ids: Dictionary = {}
	var cells: Dictionary = {}
	for quest in quests:
		ids[String(quest.Id)] = true
		cells["%d:%d" % [int(quest.Column), int(quest.Row)]] = true
		check(not String(quest.Title).is_empty() and not (quest.Requirements as Array).is_empty(), "задание «%s» с требованием" % quest.Title)
	check(ids.size() == quests.size() and cells.size() == quests.size(), "у заданий уникальные Id и места на карте")
	# Сколько линий на карте и сколько обязательных заданий в счётчике главы
	var links: int = 0
	var mandatory: int = 0
	for quest in quests:
		links += (quest.Requires as Array).size()
		mandatory += 0 if bool(quest.get("Optional", false)) else 1
	for quest in quests:
		for required in quest.Requires:
			check(ids.has(String(required)), "«%s» ссылается на существующее задание" % quest.Id)
	check(data.find_chapter("steam").is_empty() and not data.find_chapter("automation").Quests.is_empty(), "до автоматизации нет паровой главы")

	print("== Открытие")
	check(not book.visible and not book.is_open, "сначала квестбук закрыт")
	check(book.is_in_group("ui_windows"), "квестбук затемняет мир, как окно")
	hud._on_button_input(click())
	await frames(2)
	check(book.is_open and book.visible, "кнопка заданий открыла квестбук")
	check(not hud.is_panel_open(), "быстрая панель заданий закрылась")
	check(book._chapter_rows.size() == 6, "слева строка на каждую главу")
	check(has_text("Задания") and has_text("Начало"), "заголовок и выбранная глава")
	check(book._map != null and book._map.get_child_count() == quests.size(), "на карте узел на каждое задание")
	check(book._map.links.size() == links, "каждая связь Requires — линия на карте: %d" % links)

	print("== Состояние")
	check(book._quest_state(quests[0]) == book.STATE_AVAILABLE, "первое задание открыто")
	check(book._quest_state(quests[2]) == book.STATE_LOCKED, "печь ждёт камень")
	check(book._map.get_child(2).mouse_filter == Control.MOUSE_FILTER_IGNORE, "закрытый узел не принимает клик")
	check(has_text("0 / %d" % mandatory), "в оглавлении прогресс главы")
	bus.add_item_to_inventory.emit("Wood", 10)
	tutorial._check_goals()
	book.open()
	await frames(2)
	check(book._quest_state(quests[0]) == book.STATE_READY, "условия выполнены — задание ждёт награды")
	check(book._quest_state(quests[2]) == book.STATE_LOCKED, "следующее откроется только после наград")
	check(has_text("0 / %d" % mandatory), "счётчик главы не растёт до награды")
	check(not has_text("✓"), "галочки у незавершённого задания нет")

	print("== Панель задания")
	book._on_quest_input(release(), "FirstWood")
	await frames(2)
	check(book._detail != null, "клик по узлу открыл панель задания")
	check(has_text("Награда ждёт") and has_text("10 / 10"), "в панели состояние и прогресс условий")
	check(has_text("Sapling") and has_text("x4"), "в панели видна награда")
	check(has_button("Получить награду"), "кнопка получения награды доступна")
	var claim_button: Button = find_button(book._detail)
	check(claim_button != null and not claim_button.disabled, "кнопка награды не заблокирована")
	claim_button.pressed.emit()
	await frames(2)
	check(book._quest_state(quests[0]) == book.STATE_COMPLETED, "после награды задание отмечено выполненным")
	check(book._quest_state(quests[2]) == book.STATE_LOCKED, "печь всё ещё ждёт камень")
	check(has_text("0 / %d" % mandatory), "побочное задание не увеличило обязательный счётчик")
	check(has_text("✓"), "у выполненного задания галочка")
	check(has_text("Завершено"), "панель показывает завершение")

	print("== Оглавление")
	book._on_chapter_input(click(), "metallurgy")
	await frames(2)
	check(book.selected_chapter_id == "metallurgy", "щелчок по главе выбрал «Металлургию»")
	check(book.selected_quest_id == "", "смена главы закрыла панель задания")
	book.select_chapter("nope")
	check(book.selected_chapter_id == "metallurgy", "неизвестная глава не выбирается")
	book.select_chapter("start")
	await frames(2)
	check(book._map != null and book.selected_chapter_id == "start", "возврат к «Началу» снова строит карту")

	print("== Закрытие")
	await key(KEY_ESCAPE)
	check(not book.is_open and not book.visible, "Esc закрыл квестбук")
	check(not main.get_node("UI/PauseMenu").visible, "меню паузы не открылось")
	check(not has_text("Задания"), "окно убрано из дерева")

	book.open()
	await frames(2)
	check(book.is_open, "квестбук открылся снова")
	gm.camera.set_map_view(true)
	await frames(2)
	check(not book.is_open and not book.visible, "карта мира закрыла квестбук")
	gm.camera.set_map_view(false)
	await frames(2)

	print("FAILURES: ", failures)
	quit(failures)
