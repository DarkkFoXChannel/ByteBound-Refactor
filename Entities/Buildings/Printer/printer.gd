class_name Printer
extends Machine

# Принтер сети: печатает выбранный предмет со склада сети в свой лоток, рука забирает его оттуда —
# и печать идёт дальше, пока лоток не полон. Предмет выбирают заранее (любой), поэтому участок завода
# можно собрать до сети. Пока печатает — занимает процесс CPU (DataNetwork.take_process) и тратит энергию.
# Сеть офлайн, нет предмета на складе, лоток полон, нет свободного процесса — стоит и говорит почему

const TRAY_LIMIT: int = 10

@export var print_time: float = 0.5

var print_item: String = ""
# Работа есть, но все процессы сети заняты
var is_waiting_process: bool = false

func _physics_process(delta: float) -> void:
	is_working = false
	is_waiting_process = false
	if not has_job():
		progress = 0.0
		return
	var rate: float = get_power_ratio() * get_speed()
	if rate <= 0.0:
		return
	if not get_signal_network().take_process():
		is_waiting_process = true
		return
	is_working = true
	progress += delta * rate
	if progress >= print_time:
		progress = 0.0
		if get_signal_network().take(print_item, 1) == 1:
			output[print_item] = output.get(print_item, 0) + 1
			GameManager.discover(print_item)

# Выбрать, что печатать; напечатанное прежде остаётся в лотке, его забирают руки или Take
func set_print_item(item: String) -> void:
	if item == "" or Database.items.has(item):
		print_item = item
		progress = 0.0

func has_job() -> bool:
	var signal_network: DataNetwork = get_signal_network()
	return print_item != "" and signal_network != null and signal_network.get_amount(print_item) > 0 and not is_output_full()

func is_output_full() -> bool:
	return print_item != "" and output.get(print_item, 0) >= TRAY_LIMIT

# Без свободного процесса энергию не тратит
func get_power_demand() -> float:
	return get_power_use() if has_job() and not is_waiting_process else 0.0

func get_progress_ratio() -> float:
	return progress / print_time

# Почему не печатает ("" — печатает)
func get_problem() -> String:
	if print_item == "":
		return "Pick an item"
	var signal_network: DataNetwork = get_signal_network()
	if signal_network == null:
		return "Network offline"
	if signal_network.get_amount(print_item) <= 0:
		return "No %s in network" % print_item
	if is_output_full():
		return "Tray full"
	if get_power_ratio() <= 0.0:
		return "No power"
	if is_waiting_process:
		return "No free process"
	return ""

# Полный лоток — обычное дело (рука берёт по мере нужды), предмет не выбран — тоже. Тревога — когда
# печать встала из-за сети или энергии
func get_alert() -> String:
	var problem: String = get_problem()
	return "" if problem in ["", "Pick an item", "Tray full"] else problem

func get_status_text() -> String:
	var problem: String = get_problem()
	var lines: PackedStringArray = ["Printing %s" % print_item if problem == "" else problem]
	lines.append(_get_power_text())
	for item in output:
		lines.append("Tray: %d %s" % [output[item], item])
	return "\n".join(lines)

func get_badge() -> Dictionary:
	if print_item == "":
		return {}
	var count: int = 0
	for item in output:
		count += output[item]
	var state: String = "full" if is_output_full() else ("waiting" if not has_job() or is_waiting_process else _get_badge_state(true))
	return {Item = print_item, Progress = get_progress_ratio(), State = state, Count = count}

func interact() -> void:
	EventBus.network_io_opened.emit(self)

func can_interact() -> bool:
	return true

func get_save_data() -> Dictionary:
	var data: Dictionary = super.get_save_data()
	data["Print_Item"] = print_item
	return data

func load_save_data(data: Dictionary) -> void:
	super.load_save_data(data)
	set_print_item(data.get("Print_Item", "") if Database.items.has(data.get("Print_Item", "")) else "")
