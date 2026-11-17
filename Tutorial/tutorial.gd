extends Control

# Состояние заданий квестбука: что выполнено, что открыто и сколько собрано.
# Данные лежат в Questbook/questbook_data.gd, интерфейс только спрашивает состояние.
# Задание проходит четыре состояния: закрыто -> доступно -> условия выполнены
# (ждёт награду) -> завершено. Завершённым оно становится только после получения
# награды; следующее открывается по Requires. Цели не блокируют игру.
# Состояние (выполненные задания, ожидающие награды и счётчики крафта) лежит
# в сохранении мира.

const Data = preload("res://Questbook/questbook_data.gd")
const CHECK_INTERVAL: float = 0.25

var completed: Dictionary = {}
# Условия выполнены, награда ещё не получена: Id -> true
var awaiting_reward: Dictionary = {}
# Сколько предметов скрафчено за игру: для требований Kind = "Crafted"
var counters: Dictionary = {}

var _check_timer: float = 0.0
var _all_done_announced: bool = false

func _ready() -> void:
	GameManager.tutorial = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.item_crafted.connect(_on_item_crafted)

func _process(delta: float) -> void:
	if not is_instance_valid(GameManager.world) or not GameManager.world.is_started:
		return
	_check_timer += delta
	if _check_timer < CHECK_INTERVAL:
		return
	_check_timer = 0.0
	_check_goals()

# Активные задания для быстрой панели: все открытые и ещё не завершённые.
# Готовые к получению награды тоже активны, пока награда не забрана.
# Веток может быть несколько — панель показывает каждую.
func get_active_goals() -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	for chapter in Data.all_chapters():
		for quest in chapter.get("Quests", []):
			if is_quest_active(quest):
				active.append(quest)
	return active

# Первое активное задание — для совместимости со старым линейным обучением
func get_current_goal() -> Dictionary:
	var active: Array[Dictionary] = get_active_goals()
	return active[0] if not active.is_empty() else {}

func is_quest_completed(quest_id: String) -> bool:
	return completed.has(quest_id)

# Условия закрыты, но награда ещё не получена
func is_quest_ready(quest_id: String) -> bool:
	return awaiting_reward.has(quest_id)

func has_rewards_ready() -> bool:
	return not awaiting_reward.is_empty()

# Задание открыто, когда выполнены все его предшественники
func is_quest_unlocked(quest: Dictionary) -> bool:
	for required in quest.get("Requires", []):
		if not completed.has(String(required)):
			return false
	return true

# Открыто и ещё не завершено — задание видно в списке активных
func is_quest_active(quest: Dictionary) -> bool:
	if completed.has(String(quest.get("Id", ""))):
		return false
	return is_quest_unlocked(quest)

# Открыто, но условия ещё не выполнены и награда не ждёт
func is_quest_available(quest: Dictionary) -> bool:
	var quest_id: String = String(quest.get("Id", ""))
	if completed.has(quest_id) or awaiting_reward.has(quest_id):
		return false
	return is_quest_unlocked(quest)

# Состояние для интерфейса: locked, available, ready, completed
func get_quest_state(quest: Dictionary) -> String:
	var quest_id: String = String(quest.get("Id", ""))
	if completed.has(quest_id):
		return "completed"
	if awaiting_reward.has(quest_id):
		return "ready"
	if is_quest_unlocked(quest):
		return "available"
	return "locked"

func find_quest(quest_id: String) -> Dictionary:
	for chapter in Data.all_chapters():
		for quest in chapter.get("Quests", []):
			if String(quest.get("Id", "")) == quest_id:
				return quest
	return {}

# Закрыты ли все требования задания (задание без требований считается выполненным)
func is_quest_complete(quest: Dictionary) -> bool:
	for requirement in get_quest_requirements(quest):
		if not bool(requirement.Met):
			return false
	return true

# Требования задания для интерфейса: подпись, предмет для значка, сколько есть и нужно
func get_quest_requirements(quest: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for requirement in quest.get("Requirements", []):
		var kind: String = String(requirement.get("Kind", ""))
		var amount: int = int(requirement.get("Amount", 1))
		if kind == "AnyInventory":
			var items: Array = requirement.get("Items", [])
			var current: int = 0
			for item in items:
				current = maxi(current, _inventory_amount(String(item)))
			result.append({
				Label = "Any ingot",
				Item = String(items[0]) if not items.is_empty() else "",
				Current = current,
				Amount = amount,
				Met = current >= amount,
			})
			continue
		var item: String = String(requirement.get("Item", ""))
		var have: int = _requirement_progress(requirement)
		result.append({
			Label = item,
			Item = item,
			Current = have,
			Amount = amount,
			Met = have >= amount,
		})
	return result

# Старое имя для панели заданий
func get_goal_requirements(goal: Dictionary) -> Array[Dictionary]:
	return get_quest_requirements(goal)

# Сколько выполнено по первому требованию задания (не больше Amount)
func get_goal_progress(goal: Dictionary) -> int:
	var requirements: Array[Dictionary] = get_goal_requirements(goal)
	if requirements.is_empty():
		return 0
	return mini(int(requirements[0].Current), int(requirements[0].Amount))

# Прогресс главы: сколько заданий выполнено из скольких
func get_chapter_progress(chapter: Dictionary) -> Dictionary:
	var quests: Array = chapter.get("Quests", [])
	var done: int = 0
	for quest in quests:
		if completed.has(String(quest.get("Id", ""))):
			done += 1
	return {Done = done, Total = quests.size()}

func _inventory_amount(item: String) -> int:
	if is_instance_valid(GameManager.player) and GameManager.player.inventory:
		return GameManager.player.inventory.get_amount(item)
	return 0

func _count_placed(item: String) -> int:
	if not is_instance_valid(GameManager.buildings):
		return 0
	var count: int = 0
	for building in GameManager.buildings.get_placed_buildings():
		if building.item_name == item:
			count += 1
	return count

# Прогресс одного требования без ограничения сверху
func _requirement_progress(requirement: Dictionary) -> int:
	match String(requirement.get("Kind", "")):
		"Inventory":
			return _inventory_amount(String(requirement.get("Item", "")))
		"Crafted":
			return int(counters.get(requirement.get("Item", ""), 0))
		"Placed":
			return _count_placed(String(requirement.get("Item", "")))
	return 0

func _check_goals() -> void:
	# Условия закрываем отдельно от выполнения: задание ждёт, пока игрок заберёт награду.
	# За один проход может стать готовым не одно задание, если материалы уже в рюкзаке.
	var newly_ready: Array[Dictionary] = []
	for chapter in Data.all_chapters():
		for quest in chapter.get("Quests", []):
			var quest_id: String = String(quest.get("Id", ""))
			if completed.has(quest_id) or awaiting_reward.has(quest_id):
				continue
			if not is_quest_unlocked(quest) or not is_quest_complete(quest):
				continue
			awaiting_reward[quest_id] = true
			newly_ready.append(quest)
	for quest in newly_ready:
		EventBus.quest_ready.emit(quest)
		_announce("Условия выполнены: %s" % quest.Title, GameManager.TEXT_GOOD)
	if not _all_done_announced and _has_quests() and get_active_goals().is_empty():
		_all_done_announced = true
		_announce("Обучение завершено — дальше свободная игра", GameManager.TEXT_GOOD)

# Забрать награду и только тогда завершить задание
func claim_reward(quest_id: String) -> bool:
	if not awaiting_reward.has(quest_id):
		return false
	var quest: Dictionary = find_quest(quest_id)
	if quest.is_empty():
		return false
	# Старое или повреждённое сохранение не должно позволить забрать награду
	# за заданием, которое ещё закрыто предшественником
	if not is_quest_unlocked(quest):
		return false
	awaiting_reward.erase(quest_id)
	completed[quest_id] = true
	for reward in quest.get("Rewards", []):
		var item: String = String(reward.get("Item", ""))
		var amount: int = int(reward.get("Amount", 1))
		if item != "" and amount > 0:
			EventBus.add_item_to_inventory.emit(item, amount)
	EventBus.quest_completed.emit(quest)
	# Следующее задание может быть уже готово к награде — проверяем сразу
	_check_goals()
	return true

func _has_quests() -> bool:
	for chapter in Data.all_chapters():
		if not (chapter.get("Quests", []) as Array).is_empty():
			return true
	return false

func _announce(text: String, color: Color) -> void:
	if is_instance_valid(GameManager.player):
		GameManager.show_text(text, GameManager.player.global_position + Vector2(0, -16), color)

func _on_item_crafted(item: String, amount: int) -> void:
	counters[item] = int(counters.get(item, 0)) + amount

func get_save_data() -> Dictionary:
	return {
		Completed = completed.keys(),
		Ready = awaiting_reward.keys(),
		Counters = counters.duplicate(),
	}

func load_save_data(data: Dictionary) -> void:
	completed.clear()
	awaiting_reward.clear()
	counters.clear()
	var saved_completed = data.get("Completed", [])
	if saved_completed is Array:
		for id in saved_completed:
			if id is String:
				completed[id] = true
	var saved_ready = data.get("Ready", [])
	if saved_ready is Array:
		for id in saved_ready:
			if id is String and not completed.has(id):
				awaiting_reward[id] = true
	var saved_counters = data.get("Counters", {})
	if saved_counters is Dictionary:
		counters.assign(saved_counters)
	# Загруженный мир с уже пройденным обучением не хвалим повторно
	_all_done_announced = not completed.is_empty() and get_current_goal().is_empty()
