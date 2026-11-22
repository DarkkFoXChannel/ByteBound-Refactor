extends Node

# Эры (docs/DESIGN.md): что из построек и предметов игроку уже открыто. Эра из Database.stages открыта,
# если у неё нет Unlock_Item, если игрок хоть раз получил этот предмет (GameManager.discover: карман,
# хранилище, выход машины) или если в мире уже стоит постройка этой эры (старые сохранения).
# Предмет без Stage открыт всегда. Открылась эра — сигнал EventBus.stage_opened, а если это случилось
# в игре, а не при загрузке, — ещё и надпись над игроком.
# Модуль необязательный: без этого узла Database.is_item_open считает открытым всё

const CHECK_TIME: float = 0.5

# Открыть все эры сразу: тесты и отладка
@export var open_all: bool = false

# Эры, о которых уже сообщили сигналом
var opened: Array[String] = []
var check_timer: float = 0.0
# Первая проверка после загрузки мира прошла: дальше новые эры объявляются надписью
var is_loaded: bool = false

func _ready() -> void:
	add_to_group("progression")
	EventBus.inventory_changed.connect(_check)
	EventBus.building_placed.connect(func(_building: Node) -> void: _check())

func _process(delta: float) -> void:
	check_timer += delta
	if check_timer >= CHECK_TIME:
		_check()

func is_item_open(item: String) -> bool:
	return is_stage_open(String(Database.items.get(item, {}).get("Stage", "")))

func is_stage_open(stage: String) -> bool:
	if open_all or stage == "":
		return true
	var data: Dictionary = _get_stage(stage)
	if not data.has("Unlock_Item"):
		return true
	return _is_discovered(String(data["Unlock_Item"])) or _has_placed(stage)

func _get_stage(stage: String) -> Dictionary:
	for data in Database.stages:
		if data["Id"] == stage:
			return data
	return {}

func _is_discovered(item: String) -> bool:
	return is_instance_valid(GameManager.player) and GameManager.player.inventory != null and GameManager.player.inventory.discovered_items.has(item)

func _has_placed(stage: String) -> bool:
	if not is_instance_valid(GameManager.buildings):
		return false
	for building in GameManager.buildings.get_placed_buildings():
		if Database.items.get(building.item_name, {}).get("Stage", "") == stage:
			return true
	return false

func _check() -> void:
	check_timer = 0.0
	if not is_instance_valid(GameManager.world) or not GameManager.world.is_started:
		return
	for data in Database.stages:
		var stage: String = data["Id"]
		if opened.has(stage) or not is_stage_open(stage):
			continue
		opened.append(stage)
		EventBus.stage_opened.emit(stage)
		if is_loaded and data.has("Unlock_Item") and is_instance_valid(GameManager.player):
			GameManager.show_text("New era: %s" % data["Name"], GameManager.player.global_position + Vector2(0, -24), GameManager.TEXT_GOOD)
	is_loaded = true
