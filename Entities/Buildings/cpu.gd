class_name Cpu
extends Machine

# Процессор сети: даёт ей ядра (Database: Cores), в каждом DataNetwork.PROCESSES_PER_CORE процессов.
# Процесс занимают принтер и сканер, пока работают. Без энергии ядер нет

func _physics_process(_delta: float) -> void:
	is_working = is_powered()

func has_job() -> bool:
	return true

func is_powered() -> bool:
	return get_power_ratio() > 0.0

func get_cores() -> int:
	return Database.items[item_name].get("Cores", 0) if is_powered() else 0

func shows_processes() -> bool:
	return true

func get_status_text() -> String:
	var cores: int = Database.items[item_name].get("Cores", 0)
	var lines: PackedStringArray = ["%d cores: %d processes" % [cores, cores * DataNetwork.PROCESSES_PER_CORE], _get_power_text()]
	if not is_data_online():
		lines.append("Network offline")
	return "\n".join(lines)
