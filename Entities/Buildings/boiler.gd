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
	_transfer_ports(delta)
	_exchange_fluids()
	is_working = false
	steam_rate = 0.0
	if paused or not has_job():
		return
	var recipe: String = get_current_recipe()
	var full_steam: float = Database.craftings[recipe].get("Power", 0.0) * delta / FluidNetwork.STEAM_ENERGY
	var made: float = minf(full_steam, minf(water, tank_capacity - steam))
	if made <= 0.0:
		return
	water -= made
	EventBus.factory_flow.emit("Water", 0.0, made, self)
	EventBus.factory_flow.emit("Steam", made, 0.0, self)
	steam += made
	steam_rate = made / delta
	is_working = true
	_advance(recipe, delta * made / full_steam)

func _exchange_fluids() -> void:
	if fluid_network == null:
		return
	water += fluid_network.take("Water", tank_capacity - water)
	steam -= fluid_network.put("Steam", steam)

# Топливо есть, а воды нет — жёлтый индикатор
func get_led_color() -> Color:
	if not has_job() or paused:
		return LED_OFF
	return LED_WORKING if is_working else LED_LOW_POWER

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if paused:
		lines.append("Paused")
	elif not has_job():
		lines.append("No fuel")
	else:
		var recipe: String = get_current_recipe()
		var fuel: String = Database.craftings[recipe]["Ingredients"].keys()[0]
		lines.append("%s  (%d %s)" % [Database.get_recipe_name(recipe), get_stock(fuel), fuel])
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
		lines.append("Recipe: %s%s" % [Database.get_recipe_name(auto_recipe), _get_auto_source_note()])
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
