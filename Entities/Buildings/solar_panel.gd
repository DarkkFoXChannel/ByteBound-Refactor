class_name SolarPanel
extends Building

@export var power_output: float = 10.0

func get_power_supply() -> float:
	return power_output

func get_info() -> String:
	var used: float = power_output * network.usage if network else 0.0
	var text: String = "%s\nOutput %d / %d W" % [item_name, roundi(used), roundi(power_output)]
	if network:
		text += "\n" + network.get_summary()
	return text
