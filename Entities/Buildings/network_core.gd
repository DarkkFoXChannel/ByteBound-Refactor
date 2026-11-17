class_name NetworkCore
extends Machine

# Ядро сети данных: всегда потребляет энергию, без неё вся сеть офлайн. Сеть одна на весь мир,
# второе ядро нужно только про запас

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

# Ядро — центр сети: показывает и энергию, хоть само её потребляет, и склад, и процессы
func shows_energy() -> bool:
	return true

func shows_storage() -> bool:
	return true

func shows_processes() -> bool:
	return true

func get_status_text() -> String:
	return _get_power_text()
