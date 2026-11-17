class_name Scanner
extends Machine

# Сканер сети: руки кладут в него предметы, он по одному переводит их в цифровой вид — на склад сети.
# Фильтр — какой предмет он принимает ("" — любой). Принимает, только пока сеть онлайн и на складе есть
# место: иначе рука ждёт с предметом. Пока сканирует — занимает процесс CPU и тратит энергию

const BUFFER_LIMIT: int = 10

@export var scan_time: float = 0.25

var filter_item: String = ""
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
	if progress >= scan_time:
		progress = 0.0
		var item: String = input.keys()[0]
		_remove_input(item, get_signal_network().put(item, 1))

func set_filter_item(item: String) -> void:
	if item == "" or Database.items.has(item):
		filter_item = item

func has_job() -> bool:
	if input.is_empty() or get_signal_network() == null:
		return false
	return get_signal_network().get_free_space(input.keys()[0]) > 0

func get_progress_ratio() -> float:
	return progress / scan_time

# Без свободного процесса энергию не тратит
func get_power_demand() -> float:
	return get_power_use() if has_job() and not is_waiting_process else 0.0

# Take в панели сканера забирает и то, что ещё не оцифровано
func get_collectable() -> Dictionary:
	var result: Dictionary = output.duplicate()
	for item in input:
		result[item] = result.get(item, 0) + input[item]
	return result

func collect_output(only_item: String = "") -> void:
	for item in input.keys():
		if only_item == "" or item == only_item:
			output[item] = output.get(item, 0) + input[item]
			input.erase(item)
	super(only_item)

func _get_buffered() -> int:
	var count: int = 0
	for item in input:
		count += input[item]
	return count

# Руки кладут с любой стороны; ленты в сканер не сыплют (как и в машины)
func accepts_items_from(_direction: Vector2i) -> bool:
	return true

func get_insert_space(item: String) -> int:
	var signal_network: DataNetwork = get_signal_network()
	if signal_network == null or (filter_item != "" and item != filter_item) or signal_network.get_free_space(item) <= 0:
		return 0
	return maxi(BUFFER_LIMIT - _get_buffered(), 0)

func insert_item(item: String, amount: int) -> int:
	var accepted: int = mini(amount, get_insert_space(item))
	if accepted > 0:
		input[item] = input.get(item, 0) + accepted
	return accepted

# Почему не принимает ("" — работает или ждёт предметов)
func get_problem() -> String:
	var signal_network: DataNetwork = get_signal_network()
	if signal_network == null:
		return "Network offline"
	if not input.is_empty() and signal_network.get_free_space(input.keys()[0]) <= 0:
		return "Network storage full"
	if not input.is_empty() and get_power_ratio() <= 0.0:
		return "No power"
	if is_waiting_process:
		return "No free process"
	return ""

func get_alert() -> String:
	return get_problem()

func get_status_text() -> String:
	var problem: String = get_problem()
	var lines: PackedStringArray = [problem if problem != "" else ("Scanning" if not input.is_empty() else "Waiting for items")]
	lines.append("Takes: %s" % (filter_item if filter_item != "" else "any item"))
	lines.append(_get_power_text())
	return "\n".join(lines)

func get_badge() -> Dictionary:
	if input.is_empty():
		return {}
	var state: String = _get_badge_state(true) if has_job() and not is_waiting_process else "waiting"
	return {Item = input.keys()[0], Progress = get_progress_ratio(), State = state, Count = _get_buffered()}

func interact() -> void:
	EventBus.network_io_opened.emit(self)

func can_interact() -> bool:
	return true

func get_save_data() -> Dictionary:
	var data: Dictionary = super.get_save_data()
	data["Filter"] = filter_item
	return data

func load_save_data(data: Dictionary) -> void:
	super.load_save_data(data)
	set_filter_item(data.get("Filter", "") if Database.items.has(data.get("Filter", "")) else "")
