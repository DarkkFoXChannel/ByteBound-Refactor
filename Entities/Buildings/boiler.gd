class_name Boiler
extends Machine

# Котёл: жжёт топливо (рецепты станции Boiler: Power — тепло в Вт, Time — время горения)
# и кипятит воду из трубы в пар, который уходит обратно в трубу. Топливо горит, только пока
# есть вода и пару есть куда уйти

@export var tank_capacity: float = 100.0

var water: float = 0.0
var steam: float = 0.0
var steam_rate: float = 0.0

func _physics_process(delta: float) -> void:
	_exchange_with_network()
	_transfer_ports(delta)
	_enqueue_from_input()
	_exchange_fluids()
	is_working = false
	steam_rate = 0.0
	if queue.is_empty():
		return
	var recipe: String = queue[0]["Recipe"]
	var full_steam: float = Database.craftings[recipe].get("Power", 0.0) * delta / FluidNetwork.STEAM_ENERGY
	var made: float = minf(full_steam, minf(water, tank_capacity - steam))
	if made <= 0.0:
		return
	water -= made
	steam += made
	steam_rate = made / delta
	is_working = true
	progress += delta * made / full_steam
	if progress >= Database.craftings[recipe].get("Time", 1.0):
		progress = 0.0
		_finish_job(recipe)

func _exchange_fluids() -> void:
	if fluid_network == null:
		return
	water += fluid_network.take("Water", tank_capacity - water)
	steam -= fluid_network.put("Steam", steam)

# Топливо есть, а воды нет — жёлтый индикатор
func get_led_color() -> Color:
	if queue.is_empty():
		return LED_OFF
	return LED_WORKING if is_working else LED_LOW_POWER

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if queue.is_empty():
		lines.append("No fuel")
	else:
		var recipe: String = queue[0]["Recipe"]
		lines.append("%s  (%d left)" % [Database.get_recipe_name(recipe), _get_jobs_left()])
		if is_working:
			lines.append("Water -%d/s   Steam +%d/s" % [roundi(steam_rate), roundi(steam_rate)])
			# Топливо горит медленнее, если пар некуда девать или воды мало
			var full_rate: float = Database.craftings[recipe].get("Power", 0.0) / FluidNetwork.STEAM_ENERGY
			var seconds_per_fuel: float = Database.craftings[recipe].get("Time", 1.0) * full_rate / maxf(steam_rate, 0.01)
			lines.append("1 %s per %d s" % [Database.craftings[recipe]["Ingredients"].keys()[0], roundi(seconds_per_fuel)])
		elif water < 1.0:
			lines.append("No water")
		else:
			lines.append("Steam has nowhere to go")
	# Свой бак котла. Пар сразу уходит в трубу, копится он, только когда ему некуда деться
	var steam_text: String = "   Steam %d / %d" % [roundi(steam), roundi(tank_capacity)] if steam >= 1.0 else ""
	lines.append("Tank: Water %d / %d%s" % [roundi(water), roundi(tank_capacity), steam_text])
	if auto_recipe != "":
		lines.append("Auto: %s%s" % [Database.get_recipe_name(auto_recipe), _get_auto_source_note()])
	return "\n".join(lines)

func get_save_data() -> Dictionary:
	var data: Dictionary = super()
	data["Water"] = water
	data["Steam"] = steam
	return data

func load_save_data(data: Dictionary) -> void:
	super(data)
	water = data.get("Water", 0.0)
	steam = data.get("Steam", 0.0)
