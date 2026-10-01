class_name NetworkCore
extends Machine

# Ядро сети данных: всегда потребляет энергию, без неё вся сеть офлайн

func _physics_process(_delta: float) -> void:
	is_working = is_powered()

func has_job() -> bool:
	return true

func is_powered() -> bool:
	return get_power_ratio() > 0.0

func interact() -> void:
	pass

func get_status_text() -> String:
	var lines: PackedStringArray = [_get_power_text()]
	lines.append(data_network.get_summary() if data_network else "Data: not connected")
	return "\n".join(lines)
