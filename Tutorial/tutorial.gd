extends Control

# Состояние заданий квестбука: что выполнено, что открыто и сколько собрано.
# Данные лежат в Questbook/questbook_data.gd, интерфейс только спрашивает состояние.
# Задание проходит четыре состояния: закрыто -> доступно -> условия выполнены
# (ждёт награду) -> завершено. Завершённым оно становится только после получения
# награды; следующее открывается по Requires. Цели не блокируют игру.
# Состояние (выполненные задания, ожидающие награды и счётчики крафта) лежит
# в сохранении мира. Цели без награды сразу завершаются.

const Data = preload("res://Questbook/questbook_data.gd")
const CHECK_INTERVAL: float = 0.25

var completed: Dictionary = {}
# Условия выполнены, награда ещё не получена: Id -> true
var awaiting_reward: Dictionary = {}
# Условия закрытого задания уже выполнялись, но цепочка ещё не дошла до него.
# В интерфейсе эти задания остаются закрытыми без прогресса и подробностей.
var pending_completion: Dictionary = {}
# Сколько предметов скрафчено за игру: для требований Kind = "Crafted"
var counters: Dictionary = {}
var auto_claim: bool = false

var _check_timer: float = 0.0
var _all_done_announced: bool = false
var _checking_goals: bool = false
var _loading_save_data: bool = false

func _ready() -> void:
	GameManager.tutorial = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.item_crafted.connect(_on_item_crafted)
	EventBus.recipe_completed.connect(_on_recipe_completed)
	EventBus.loot_collected.connect(_on_loot_collected)
	EventBus.drill_delivery.connect(_record_transfer.bind("DrillDelivery"))
	EventBus.arm_delivered.connect(_on_arm_delivered)
	EventBus.inventory_changed.connect(_on_progress_source_changed)
	EventBus.building_placed.connect(_on_building_placed)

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
	var quest_id: String = String(quest.get("Id", ""))
	var requirement_was_met: bool = completed.has(quest_id) or awaiting_reward.has(quest_id)
	for requirement in quest.get("Requirements", []):
		var kind: String = String(requirement.get("Kind", ""))
		var amount: int = int(requirement.get("Amount", 1))
		if kind == "AnyInventory":
			var items: Array = requirement.get("Items", [])
			var current: int = 0
			for item in items:
				current = maxi(current, _inventory_amount(String(item)))
			if requirement_was_met:
				current = maxi(current, amount)
			result.append({
				Label = String(requirement.get("Label", "Any ingot")),
				Item = String(items[0]) if not items.is_empty() else "",
				Current = current,
				Amount = amount,
				Met = current >= amount,
			})
			continue
		var item: String = String(requirement.get("Item", ""))
		var have: int = _requirement_progress(requirement)
		if requirement_was_met:
			have = maxi(have, amount)
		result.append({
			Label = Data.translated(requirement, "Label", item),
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
	var total: int = 0
	for quest in quests:
		if bool(quest.get("Optional", false)):
			continue
		total += 1
		if completed.has(String(quest.get("Id", ""))):
			done += 1
	return {Done = done, Total = total}

func get_chapter_state(chapter_id: String) -> String:
	var chapters: Array[Dictionary] = Data.all_chapters()
	if chapters.is_empty():
		return "locked"
	var current_index: int = -1
	var last_populated_index: int = -1
	for index in range(chapters.size()):
		var chapter: Dictionary = chapters[index]
		var has_required: bool = false
		var all_required_done: bool = true
		for quest in chapter.get("Quests", []):
			if bool(quest.get("Optional", false)):
				continue
			has_required = true
			if not completed.has(String(quest.get("Id", ""))):
				all_required_done = false
		if has_required:
			last_populated_index = index
			if current_index < 0 and not all_required_done:
				current_index = index
	# После выполнения всей известной прогрессии её последняя глава остаётся
	# читаемой, а следующая раскрывается только как неизвестная.
	if current_index < 0:
		current_index = last_populated_index
	if current_index < 0:
		return "unknown" if chapter_id == String(chapters[0].get("Id", "")) else "locked"
	for index in range(chapters.size()):
		if String(chapters[index].get("Id", "")) != chapter_id:
			continue
		if index < current_index:
			return "completed"
		if index == current_index:
			return "current"
		if index == current_index + 1:
			return "unknown"
		return "locked"
	return "locked"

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
		"Bay", "Flights", "AutoDelivery", "AutoFlights":
			var terminal := get_tree().get_first_node_in_group("planet")
			if not terminal:
				return 0
			if requirement.Kind == "Bay":
				return terminal.progress(requirement.Bay)
			if requirement.Kind == "AutoFlights":
				return terminal.best_streak
			return terminal.flights if requirement.Kind == "Flights" else terminal.delivered
		"Inventory":
			return _inventory_amount(String(requirement.get("Item", "")))
		"Gathered":
			var item: String = requirement.Item
			return maxi(_inventory_amount(item), int(counters.get("Gathered:" + item, 0)))
		"DrillDelivery", "FeedFurnace", "FeedGenerator", "FeedDust", "FeedBoards":
			return int(counters.get(requirement.Kind, 0))
		"Recipe":
			return int(counters.get("Recipe:" + requirement.Recipe, 0))
		"Crafted":
			return int(counters.get(requirement.get("Item", ""), 0))
		"Placed":
			return _count_placed(String(requirement.get("Item", "")))
	return 0

func _check_goals() -> void:
	if _checking_goals or _loading_save_data:
		return
	_checking_goals = true
	# Условия могут быть выполнены до открытия задания. Запоминаем это скрыто,
	# чтобы игроку не пришлось повторять уже сделанную работу после разблокировки.
	var changed: bool = true
	while changed:
		changed = false
		for chapter in Data.all_chapters():
			for quest in chapter.get("Quests", []):
				var quest_id: String = String(quest.get("Id", ""))
				if completed.has(quest_id) or awaiting_reward.has(quest_id):
					continue
				if is_quest_unlocked(quest):
					if not pending_completion.has(quest_id) and not is_quest_complete(quest):
						continue
					pending_completion.erase(quest_id)
					# Пустую награду не нужно забирать, цель сразу ведёт к следующей.
					if quest.get("Rewards", []).is_empty():
						completed[quest_id] = true
						EventBus.quest_completed.emit(quest)
						changed = true
						continue
					awaiting_reward[quest_id] = true
					EventBus.quest_ready.emit(quest)
					_announce("Условия выполнены: %s" % quest.Title, GameManager.TEXT_GOOD)
					changed = true
				elif is_quest_complete(quest):
					pending_completion[quest_id] = true
		if auto_claim:
			var claimable_id: String = ""
			for chapter in Data.all_chapters():
				for quest in chapter.get("Quests", []):
					var quest_id: String = String(quest.get("Id", ""))
					if awaiting_reward.has(quest_id) and is_quest_unlocked(quest):
						claimable_id = quest_id
						break
				if claimable_id != "":
					break
			if claimable_id != "":
				_grant_reward(claimable_id)
				changed = true
	_checking_goals = false
	if not _all_done_announced and _has_required_quests() and not _has_required_active_quests():
		_all_done_announced = true
		_announce("Основная линия заданий завершена", GameManager.TEXT_GOOD)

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
	_grant_reward(quest_id)
	# Следующее задание может быть уже готово к награде — проверяем сразу
	_check_goals()
	return true

func _grant_reward(quest_id: String) -> void:
	var quest: Dictionary = find_quest(quest_id)
	if quest.is_empty() or not awaiting_reward.has(quest_id) or not is_quest_unlocked(quest):
		return
	awaiting_reward.erase(quest_id)
	pending_completion.erase(quest_id)
	completed[quest_id] = true
	for reward in quest.get("Rewards", []):
		var item: String = String(reward.get("Item", ""))
		var amount: int = int(reward.get("Amount", 1))
		if item != "" and amount > 0:
			EventBus.add_item_to_inventory.emit(item, amount)
	EventBus.quest_completed.emit(quest)

func claim_all_available_rewards() -> int:
	var claimed: int = 0
	_check_goals()
	while true:
		var claimable_id: String = ""
		for chapter in Data.all_chapters():
			for quest in chapter.get("Quests", []):
				var quest_id: String = String(quest.get("Id", ""))
				if awaiting_reward.has(quest_id) and is_quest_unlocked(quest):
					claimable_id = quest_id
					break
			if claimable_id != "":
				break
		if claimable_id == "":
			break
		_grant_reward(claimable_id)
		claimed += 1
		_check_goals()
	return claimed

func set_auto_claim(enabled: bool) -> void:
	auto_claim = enabled
	if auto_claim:
		_check_goals()

func _has_required_quests() -> bool:
	for chapter in Data.all_chapters():
		for quest in chapter.get("Quests", []):
			if not bool(quest.get("Optional", false)):
				return true
	return false

func _has_required_active_quests() -> bool:
	for chapter in Data.all_chapters():
		for quest in chapter.get("Quests", []):
			if not bool(quest.get("Optional", false)) and is_quest_active(quest):
				return true
	return false

func _announce(text: String, color: Color) -> void:
	if is_instance_valid(GameManager.player):
		GameManager.show_text(text, GameManager.player.global_position + Vector2(0, -16), color)

func _on_loot_collected(item: String, amount: int) -> void:
	if item in ["Wood", "Stone"]:
		var key: String = "Gathered:" + item
		counters[key] = int(counters.get(key, 0)) + amount

func _on_arm_delivered(target: String, item: String) -> void:
	if target == "Stone Furnace" and (item.begins_with("Raw ") or item.begins_with("Crushed ")):
		_record_transfer("FeedFurnace")
	elif target == "Burner Generator" and item == "Coal":
		_record_transfer("FeedGenerator")
	elif target == "Electric Furnace" and item.begins_with("Crushed "):
		_record_transfer("FeedDust")
	elif target == "Advanced Assembler" and item == "Blank Board":
		_record_transfer("FeedBoards")

# Считаем изделия по способу, чтобы простые схемы не закрыли серийный выпуск.
func _on_recipe_completed(recipe: String, amount: int) -> void:
	var key: String = "Recipe:" + recipe
	counters[key] = int(counters.get(key, 0)) + amount

func _record_transfer(kind: String) -> void:
	if not counters.has(kind):
		counters[kind] = 1
		_check_goals()

func _on_item_crafted(item: String, amount: int) -> void:
	counters[item] = int(counters.get(item, 0)) + amount
	_check_goals()

func _on_progress_source_changed() -> void:
	_check_goals()

func _on_building_placed(_building: Node) -> void:
	_check_goals()

func get_save_data() -> Dictionary:
	return {
		Completed = completed.keys(),
		Ready = awaiting_reward.keys(),
		Pending = pending_completion.keys(),
		Counters = counters.duplicate(),
		AutoClaim = auto_claim,
	}

# Состояние квестов загружается до предметов и построек, чтобы события их
# восстановления не засчитали уже выполненные задания повторно.
func begin_save_load(data: Dictionary) -> void:
	_loading_save_data = true
	load_save_data(data)

func finish_save_load() -> void:
	_loading_save_data = false
	_check_goals()

func load_save_data(data: Dictionary) -> void:
	completed.clear()
	awaiting_reward.clear()
	pending_completion.clear()
	counters.clear()
	auto_claim = bool(data.get("AutoClaim", false))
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
	var saved_pending = data.get("Pending", [])
	if saved_pending is Array:
		for id in saved_pending:
			if id is String and not completed.has(id) and not awaiting_reward.has(id):
				pending_completion[id] = true
	var saved_counters = data.get("Counters", {})
	if saved_counters is Dictionary:
		counters.assign(saved_counters)
	# Убраны цели на верстак и обязательный уголь. Старые награды без
	# действующего задания не должны навсегда зажигать индикатор на HUD.
	for id in awaiting_reward.keys():
		var quest: Dictionary = find_quest(id)
		if quest.is_empty() or quest.get("Rewards", []).is_empty():
			awaiting_reward.erase(id)
			if not quest.is_empty():
				completed[id] = true
	# Старые сохранения могли отметить поздний этап до новых предшественников.
	# Снимаем такое состояние каскадом: оно станет снова доступным по мере цепочки.
	var invalidated: bool = true
	while invalidated:
		invalidated = false
		for chapter in Data.all_chapters():
			for quest in chapter.get("Quests", []):
				var quest_id: String = String(quest.get("Id", ""))
				if is_quest_unlocked(quest):
					continue
				# Pending — корректное скрытое состояние невыполненного predecessor.
				# Сбрасываем только пометки о завершении/награде, которые обошли цепочку.
				if completed.has(quest_id) or awaiting_reward.has(quest_id):
					completed.erase(quest_id)
					awaiting_reward.erase(quest_id)
					invalidated = true
	# Загруженный мир с уже пройденным обучением не хвалим повторно
	_all_done_announced = not completed.is_empty() and get_current_goal().is_empty()
