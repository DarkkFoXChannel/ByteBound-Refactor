class_name SteamTurbine
extends Machine

# Паровая турбина: берёт пар из трубы под собой и отдаёт энергию в провод под собой.
# Пар тратится по нагрузке сети, как топливо генератора

@export var max_output: float = 120.0
@export var tank_capacity: float = 100.0

var steam: float = 0.0
var steam_use_rate: float = 0.0

func _physics_process(delta: float) -> void:
	if fluid_network:
		steam += fluid_network.take("Steam", tank_capacity - steam)
	var used: float = minf(get_power_supply() * get_power_ratio() * delta / FluidNetwork.STEAM_ENERGY, steam)
	steam -= used
	if used > 0.0:
		EventBus.factory_flow.emit("Steam", 0.0, used, self)
	steam_use_rate = used / delta
	is_working = used > 0.0

# Полная мощность, пока пара в баке хватает хотя бы на один тик
func get_power_supply() -> float:
	var ticks_per_second: float = Engine.physics_ticks_per_second
	return minf(max_output, steam * FluidNetwork.STEAM_ENERGY * ticks_per_second)

func get_power_demand() -> float:
	return 0.0

func get_power_ratio() -> float:
	return network.usage if network else 0.0

func has_job() -> bool:
	return steam > 0.0

func get_led_color() -> Color:
	if steam <= 0.0:
		return LED_OFF
	return LED_WORKING if is_working else LED_LOW_POWER

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if steam <= 0.0:
		lines.append("No steam")
	else:
		lines.append("Output %d / %d W   Steam -%d/s" % [roundi(get_power_supply() * get_power_ratio()), roundi(max_output), roundi(steam_use_rate)])
	lines.append("Tank: Steam %d / %d" % [roundi(steam), roundi(tank_capacity)])
	return "\n".join(lines)

func get_save_data() -> Dictionary:
	var data: Dictionary = super()
	data["Steam"] = steam
	return data

func load_save_data(data: Dictionary) -> void:
	super(data)
	steam = data.get("Steam", 0.0)
