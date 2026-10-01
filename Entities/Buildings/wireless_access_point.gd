class_name WirelessAccessPoint
extends NetworkTerminal

# Антенна сети данных: Network Link на игроке видит склад сети в её радиусе.
# Окно хранилища работает через неё так же, как через терминал

const CELL_SIZE: float = 32.0

func get_range() -> float:
	return Database.items[item_name]["Range"] * CELL_SIZE

func is_in_range(world_pos: Vector2) -> bool:
	return global_position.distance_to(world_pos) <= get_range()

func get_info() -> String:
	return "%s\nRange %d cells\n%s" % [item_name, Database.items[item_name]["Range"], get_limits_text()]
