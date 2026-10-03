class_name WaterPump
extends Machine

# Стоит на берегу и качает воду в трубу под собой. Энергии не просит

@export var pump_rate: float = 30.0

var pumped_rate: float = 0.0

func _physics_process(delta: float) -> void:
	is_working = false
	pumped_rate = 0.0
	if fluid_network == null:
		return
	pumped_rate = fluid_network.put("Water", pump_rate * delta) / delta
	is_working = pumped_rate > 0.0

func has_job() -> bool:
	return is_working

func get_status_text() -> String:
	if fluid_network == null:
		return "No pipe under it"
	if not is_working:
		return "Pipes are full of water"
	return "Water +%d/s  (up to %d/s)" % [roundi(pumped_rate), roundi(pump_rate)]
