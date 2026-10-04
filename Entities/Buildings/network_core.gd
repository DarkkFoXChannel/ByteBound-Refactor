class_name NetworkCore
extends Machine

# Ядро сети данных: всегда потребляет энергию, без неё вся сеть офлайн.
# Хранит имя сети, его видно в подсказках подключённых построек

var network_name: String = ""

func _ready() -> void:
	if network_name != "":
		return
	# Второе ядро на готовой сети берёт её имя
	for area_cell in get_cells():
		var cable: Cable = GameManager.buildings.get_cable(area_cell)
		if cable and cable.data_network and cable.data_network.get_network_name() != "":
			network_name = cable.data_network.get_network_name()
			return
	# Новая сеть (и ядро из старого сохранения) — первое свободное имя «Network N»
	var taken: Array[String] = []
	for building in GameManager.buildings.get_placed_buildings():
		if building is NetworkCore and building != self:
			taken.append(building.network_name)
	var number: int = 1
	while taken.has("Network %d" % number):
		number += 1
	network_name = "Network %d" % number

func _physics_process(_delta: float) -> void:
	is_working = is_powered()

func has_job() -> bool:
	return true

func is_powered() -> bool:
	return get_power_ratio() > 0.0

func interact() -> void:
	EventBus.network_core_opened.emit(self)

func can_interact() -> bool:
	return true

# Ядро — центр сети: показывает и энергию, хоть само её потребляет
func shows_energy() -> bool:
	return true

func get_status_text() -> String:
	return _get_power_text() if data_network else _get_power_text() + "\nNot on a data cable"

func get_save_data() -> Dictionary:
	var data: Dictionary = super()
	data["Name"] = network_name
	return data

func load_save_data(data: Dictionary) -> void:
	super(data)
	network_name = data.get("Name", "")
