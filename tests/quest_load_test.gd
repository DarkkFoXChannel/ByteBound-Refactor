extends SceneTree

# Проверяет, что восстановление сохранённого инвентаря не уведомляет повторно
# о задании, которое уже было завершено.

var main: Node
var gm
var bus
var ready_events: int = 0
var ready_toasts: int = 0
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	bus = root.get_node("EventBus")
	gm.save_manager.save_path = "user://test_quest_load.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	run.call_deferred()

func frames(count: int) -> void:
	for _frame in count:
		await process_frame

func check(condition: bool, description: String) -> void:
	print("  OK   " if condition else "  FAIL ", description)
	if not condition:
		failures += 1

func _on_quest_ready(_quest: Dictionary) -> void:
	ready_events += 1

func _on_floating_text(text: String, _world_pos: Vector2, _color: Color) -> void:
	if text.begins_with("Условия выполнены:"):
		ready_toasts += 1

func run() -> void:
	await frames(6)
	var tutorial = gm.tutorial
	bus.quest_ready.connect(_on_quest_ready)
	bus.floating_text_requested.connect(_on_floating_text)

	# Создаём сохранение с уже завершённым квестом и оставшимся в карманах деревом.
	tutorial.load_save_data({Completed = ["FirstWood"]})
	bus.add_item_to_inventory.emit("Wood", 10)
	gm.save_manager.save_game()
	tutorial.load_save_data({})
	check(gm.save_manager.load_game(), "сохранение с завершённым квестом загрузилось")
	check(tutorial.is_quest_completed("FirstWood"), "завершённое состояние восстановлено")
	check(ready_events == 0 and ready_toasts == 0, "имеющееся дерево не вызывает повторное уведомление после загрузки")
	tutorial._check_goals()
	bus.inventory_changed.emit()
	check(ready_events == 0 and ready_toasts == 0, "повторные проверки не сообщают о завершённом задании")

	print("FAILURES: ", failures)
	quit(failures)
