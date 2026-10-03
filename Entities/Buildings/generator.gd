class_name Generator
extends Machine

# Рецепты генератора — топливо: Time — время горения, Power — мощность

func get_power_supply() -> float:
	if queue.is_empty():
		return 0.0
	return Database.craftings[queue[0]["Recipe"]].get("Power", 0.0)

func get_power_demand() -> float:
	return 0.0

# Топливо сгорает пропорционально нагрузке: без потребителей не тратится
func get_power_ratio() -> float:
	return network.usage if network else 0.0

func get_led_color() -> Color:
	if queue.is_empty():
		var has_demand: bool = network != null and network.demand > 0.0
		return LED_NO_POWER if has_demand and Time.get_ticks_msec() % 800 < 400 else LED_OFF
	return LED_WORKING if is_working else LED_OFF

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if queue.is_empty():
		lines.append("No fuel")
	else:
		var supply: float = get_power_supply()
		var recipe: String = queue[0]["Recipe"]
		lines.append("%s  (%d left)" % [Database.get_recipe_name(recipe), _get_jobs_left()])
		lines.append("Output %d / %d W" % [roundi(supply * get_power_ratio()), roundi(supply)])
		# Топливо горит по нагрузке: чем меньше нужно сети, тем дольше
		if get_power_ratio() > 0.0:
			var seconds_per_fuel: float = Database.craftings[recipe].get("Time", 1.0) / get_power_ratio()
			lines.append("1 %s per %d s" % [Database.craftings[recipe]["Ingredients"].keys()[0], roundi(seconds_per_fuel)])
	if auto_recipe != "":
		lines.append("Auto: %s%s" % [Database.get_recipe_name(auto_recipe), "" if is_data_online() else "  (no network)"])
	return "\n".join(lines)
