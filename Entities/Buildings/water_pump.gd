class_name WaterPump
extends Machine

# Стоит на берегу и качает воду в трубу под собой. Энергии не просит

@export var pump_rate: float = 30.0

var pumped_rate: float = 0.0

# Труба забора у спрайта пака слева и висит над соседней клеткой. Если вода только справа —
# насос отражается, чтобы труба смотрела в воду
func _ready() -> void:
	var water_left: bool = false
	var water_right: bool = false
	for y in size.y:
		water_left = water_left or not GameManager.world.is_land(cell + Vector2i(-1, y))
		water_right = water_right or not GameManager.world.is_land(cell + Vector2i(size.x, y))
	water_right = water_right and not water_left
	sprite.flip_h = water_right
	sprite.offset.x = 8.0 if water_right else -8.0

func _physics_process(delta: float) -> void:
	is_working = false
	pumped_rate = 0.0
	if fluid_network == null:
		return
	pumped_rate = fluid_network.put("Water", pump_rate * delta) / delta
	is_working = pumped_rate > 0.0
	if is_working:
		EventBus.factory_flow.emit("Water", pumped_rate * delta, 0.0, self)

func has_job() -> bool:
	return is_working

func get_status_text() -> String:
	if fluid_network == null:
		return "No pipe under it"
	if not is_working:
		return "Pipes are full of water"
	return "Water +%d/s  (up to %d/s)" % [roundi(pumped_rate), roundi(pump_rate)]
