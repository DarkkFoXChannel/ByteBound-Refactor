extends SceneTree

# Данные целей без интерфейса: активная цель, требования для панели,
# выполнение по инвентарю и сохранение прогресса

var main: Node
var gm
var bus
var tutorial
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.save_manager.save_path = "user://test_tutorial.sav"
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

func run() -> void:
	await frames(6)
	tutorial = gm.tutorial
	check(is_instance_valid(tutorial), "данные целей есть в игре")

	print("== Активная цель")
	tutorial.load_save_data({})
	var active: Array = tutorial.get_active_goals()
	check(active.size() == 2 and active[0].Id == "FirstWood" and active[1].Id == "FirstStone", "сначала активны дерево и камень")
	var requirements: Array = tutorial.get_goal_requirements(active[0])
	check(requirements.size() == 1, "у цели одно требование")
	check(requirements[0].Label == "Wood" and requirements[0].Amount == 10, "требование: 10 дерева")
	check(requirements[0].Current == 0 and not requirements[0].Met, "собрано 0 из 10")

	print("== Прогресс")
	bus.add_item_to_inventory.emit("Wood", 4)
	requirements = tutorial.get_goal_requirements(tutorial.get_current_goal())
	check(requirements[0].Current == 4 and not requirements[0].Met, "панель видит 4 из 10")
	bus.add_item_to_inventory.emit("Wood", 10)
	requirements = tutorial.get_goal_requirements(tutorial.get_current_goal())
	check(requirements[0].Current == 14 and requirements[0].Met, "излишек виден, требование закрыто")
	tutorial._check_goals()
	check(not tutorial.completed.has("FirstWood"), "без награды задание не завершено")
	check(tutorial.is_quest_ready("FirstWood"), "условия выполнены — ждёт награды")
	check(tutorial.get_quest_state(tutorial.get_current_goal()) == "ready", "для книги состояние ready")
	var chapter: Dictionary = load("res://Questbook/questbook_data.gd").first_chapter()
	check(tutorial.get_quest_state(tutorial.find_quest("BuildWorkbench")) == "locked", "верстак закрыт, пока награды за дерево и камень не получены")
	check(tutorial.get_chapter_progress(chapter).Done == 0, "в главе пока ноль завершённых")

	print("== Награда")
	var rewards: Array = []
	bus.add_item_to_inventory.connect(func(item: String, amount: int) -> void: rewards.append([item, amount]))
	check(not tutorial.claim_reward("FirstStone"), "награду незавершённого задания забрать нельзя")
	check(tutorial.claim_reward("FirstWood"), "награда первого задания получена")
	check(tutorial.completed.has("FirstWood") and not tutorial.is_quest_ready("FirstWood"), "задание завершено после награды")
	check(rewards.size() == 1 and rewards[0][0] == "Sapling" and rewards[0][1] == 4, "выдано 4 саженца")
	check(tutorial.get_current_goal().Id == "FirstStone", "следующая цель — камень")
	check(tutorial.get_goal_requirements(tutorial.get_current_goal())[0].Amount == 16, "нужно 16 камня")
	check(tutorial.get_chapter_progress(chapter).Done == 1, "в главе завершено одно задание")
	check(tutorial.is_quest_available(tutorial.get_current_goal()), "следующее задание открылось")
	check(not tutorial.is_quest_unlocked({"Requires": ["BuildWorkbench"]}), "задание за невыполненным остаётся закрытым")

	print("== Завершение")
	tutorial.load_save_data({Completed = ["FirstWood", "FirstStone", "BuildWorkbench", "FirstOre", "FirstCoal", "BuildFurnace", "OptionalStorage"]})
	check(tutorial.get_current_goal().Id == "FirstIngot", "остался первый слиток")
	bus.add_item_to_inventory.emit("Copper Ingot", 1)
	tutorial._check_goals()
	check(tutorial.is_quest_ready("FirstIngot"), "последнее задание ждёт награды")
	check(not tutorial.get_active_goals().is_empty(), "пока награда не забрана, активное задание есть")
	check(tutorial.claim_reward("FirstIngot"), "награда последнего задания получена")
	check(tutorial.get_active_goals().is_empty(), "после слитка активных целей нет")
	check(tutorial.get_current_goal().is_empty(), "все цели выполнены")

	print("== Сохранение")
	tutorial.load_save_data({})
	tutorial.completed["FirstWood"] = true
	tutorial.awaiting_reward["FirstStone"] = true
	tutorial.counters["Workbench"] = 2
	tutorial.load_save_data(tutorial.get_save_data())
	check(tutorial.completed.has("FirstWood"), "выполненная цель переживает сохранение")
	check(tutorial.awaiting_reward.has("FirstStone"), "задание, ждущее награды, переживает сохранение")
	check(int(tutorial.counters.get("Workbench", 0)) == 2, "счётчик крафта переживает сохранение")
	tutorial.load_save_data({Ready = ["BuildWorkbench"]})
	check(not tutorial.claim_reward("BuildWorkbench"), "награда задания за незавершённым не выдаётся")

	print("FAILURES: ", failures)
	quit(failures)
