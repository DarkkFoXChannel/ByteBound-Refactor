class_name Building
extends StaticBody2D

# Энергоузел: провод, генератор, машина. Постройка подключается через провод на своей клетке,
# провода соединяются с соседними проводами
@export var is_power_node: bool = false
# Узел сети данных: дата-кабель, ядро сети
@export var is_data_node: bool = false
# Подключается к сети данных, если под ней дата-кабель: машины, хранилища, терминал,
# источники энергии и батареи (всё, что стоит на дата-кабеле, — часть его сети)
@export var is_data_endpoint: bool = false
# Берёт или отдаёт жидкости через трубу на своей клетке: насос, котёл, турбина
@export var is_fluid_node: bool = false

var item_name: String = ""
# Левая верхняя клетка постройки и сколько клеток она занимает
var cell: Vector2i = Vector2i.ZERO
var size: Vector2i = Vector2i.ONE
# Отражена по горизонтали (R у несимметричных машин: у бура жёлоб слева, а не справа)
var mirrored: bool = false
var network: PowerNetwork = null
var data_network: DataNetwork = null
var fluid_network: FluidNetwork = null

func get_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			result.append(cell + Vector2i(x, y))
	return result

# Клетки вокруг постройки и направление от неё к каждой: [[клетка, направление], ...]
func get_neighbors() -> Array:
	var result: Array = []
	for x in size.x:
		result.append([cell + Vector2i(x, -1), Vector2i.UP])
		result.append([cell + Vector2i(x, size.y), Vector2i.DOWN])
	for y in size.y:
		result.append([cell + Vector2i(-1, y), Vector2i.LEFT])
		result.append([cell + Vector2i(size.x, y), Vector2i.RIGHT])
	return result

func get_power_supply() -> float:
	return 0.0

func get_power_demand() -> float:
	return 0.0

# F по постройке
func interact() -> void:
	pass

# Делает ли F что-нибудь — иначе подсказка «F use» не нужна
func can_interact() -> bool:
	return false

# Что вернётся игроку при разборке, кроме самой постройки
func get_contents() -> Dictionary:
	return {}

func get_info() -> String:
	return item_name

# Ячейки хранения, которые постройка даёт складу сети (ящик — свою, накопитель — диски)
func get_storage_cells() -> Array[StorageCell]:
	return []

# Принимает ли предметы от соседа с этой стороны (направление — от себя к соседу).
# Ящики берут с любой стороны, машины — только на вход, конвейер — не с конца
func accepts_items_from(_direction: Vector2i) -> bool:
	return false

# Возьмёт ли предмет, который в неё везёт лента: ящики и склады — да, машины — нет (их загружают руки)
func takes_from_belts() -> bool:
	return true

# Лента, на которую постройка сама выдаёт продукцию (бур — под жёлобом), или null
func get_output_belt() -> Conveyor:
	return null

# Обмен предметами с соседями (руки, конвейер): сколько можно забрать, забрать, положить
func get_extractable(_item: String) -> int:
	return 0

func extract_item(_item: String, _amount: int) -> int:
	return 0

func insert_item(_item: String, _amount: int) -> int:
	return 0

# Для рук: что из постройки можно забрать (готовое у машины, содержимое ящика, предметы на ленте),
# сколько штук этого предмета она примет сейчас и сколько его уже лежит (для Keep amount)
func get_takeable_items() -> Array[String]:
	return []

func get_insert_space(_item: String) -> int:
	return 0

# Нести ли руке этот предмет сюда. Обычно — только если место есть сейчас: рука с углём, ждущая
# места у печи, где буфер угля полон, а руды нет, ждала бы вечно. Лента берёт любой предмет —
# рука несёт его заранее и кладёт в первый же пробел
func can_accept_item(item: String) -> bool:
	return get_insert_space(item) > 0

func get_stock(_item: String) -> int:
	return 0

func connects_data(other: Building) -> bool:
	if is_data_node:
		return other.is_data_node or other.is_data_endpoint
	return is_data_endpoint and other.is_data_node

func is_data_online() -> bool:
	return data_network != null and data_network.is_online

# Строки сетей внизу подсказки: имя сети, энергия, склад (у дата-кабелей и ядра). Вне сети — ничего
func get_network_text(with_name: bool = true) -> String:
	var lines: PackedStringArray = []
	var network_name: String = data_network.get_network_name() if data_network else ""
	if with_name and network_name != "":
		lines.append("Network: %s%s" % [network_name, "" if data_network.is_online else "  (offline)"])
	if network and shows_energy():
		lines.append(network.get_summary())
	if shows_storage() and data_network:
		if data_network.is_online:
			lines.append(data_network.get_summary())
		elif network_name == "":
			lines.append("No Network Core")
	return "\n".join(lines)

# Энергосеть видна у проводов, источников и батарей. У потребителей своё «Power %»
func shows_energy() -> bool:
	return true

# Склад сети виден у дата-кабелей, ядра и терминалов. У хранилищ — свои лимиты
func shows_storage() -> bool:
	return is_data_node

# Своё состояние для сохранения. Тип и клетку сохраняет World/Buildings
func get_save_data() -> Dictionary:
	return {}

# Вызывается до добавления в дерево
func load_save_data(_data: Dictionary) -> void:
	pass
