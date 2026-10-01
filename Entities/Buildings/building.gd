class_name Building
extends StaticBody2D

# Энергоузел: провод, генератор, машина. Постройка подключается через провод на своей клетке,
# провода соединяются с соседними проводами
@export var is_power_node: bool = false
# Узел сети данных: дата-кабель, ядро сети
@export var is_data_node: bool = false
# Подключается к сети данных, если под ней дата-кабель: машины, хранилища, терминал
@export var is_data_endpoint: bool = false

var item_name: String = ""
var cell: Vector2i = Vector2i.ZERO
var network: PowerNetwork = null
var data_network: DataNetwork = null

func get_power_supply() -> float:
	return 0.0

func get_power_demand() -> float:
	return 0.0

# F по постройке
func interact() -> void:
	pass

# Что вернётся игроку при разборке, кроме самой постройки
func get_contents() -> Dictionary:
	return {}

func get_info() -> String:
	return item_name

# Обмен предметами с соседней машиной через Servo: сколько можно забрать, забрать, положить
func get_extractable(_item: String) -> int:
	return 0

func extract_item(_item: String, _amount: int) -> int:
	return 0

func insert_item(_item: String, _amount: int) -> int:
	return 0

# Соединение соседей: для проводов между собой (и для переноса старых сохранений)
func connects_power(other: Building) -> bool:
	return is_power_node and other.is_power_node

func connects_data(other: Building) -> bool:
	if is_data_node:
		return other.is_data_node or other.is_data_endpoint
	return is_data_endpoint and other.is_data_node

func is_data_online() -> bool:
	return data_network != null and data_network.is_online

# Своё состояние для сохранения. Тип и клетку сохраняет World/Buildings
func get_save_data() -> Dictionary:
	return {}

# Вызывается до добавления в дерево
func load_save_data(_data: Dictionary) -> void:
	pass
