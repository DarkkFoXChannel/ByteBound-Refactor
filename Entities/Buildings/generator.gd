class_name Generator
extends Machine

# Рецепты генератора — топливо: Time — время горения, Power — мощность. Топливо лежит во входе
# и уходит из него, когда догорит

func get_power_supply() -> float:
	if paused or not has_job():
		return 0.0
	return Database.craftings[get_current_recipe()].get("Power", 0.0)

func get_power_demand() -> float:
	return 0.0

# Топливо сгорает пропорционально нагрузке: без потребителей не тратится
func get_power_ratio() -> float:
	return network.usage if network else 0.0

func get_led_color() -> Color:
	if not has_job() or paused:
		var has_demand: bool = network != null and network.demand > 0.0
		return LED_NO_POWER if has_demand and Time.get_ticks_msec() % 800 < 400 else LED_OFF
	return LED_WORKING if is_working else LED_OFF

func get_status_text() -> String:
	var lines: PackedStringArray = []
	if paused:
		lines.append("Paused")
	elif not has_job():
		lines.append("No fuel")
	else:
		var supply: float = get_power_supply()
		var recipe: String = get_current_recipe()
		var fuel: String = Database.craftings[recipe]["Ingredients"].keys()[0]
		lines.append("%s  (%d %s)" % [Database.get_recipe_name(recipe), get_stock(fuel), fuel])
		lines.append("Output %d / %d W" % [roundi(supply * get_power_ratio()), roundi(supply)])
		# Топливо горит по нагрузке: чем меньше нужно сети, тем дольше
		if get_power_ratio() > 0.0:
			var seconds_per_fuel: float = Database.craftings[recipe].get("Time", 1.0) / get_power_ratio()
			lines.append("1 %s per %d s" % [fuel, roundi(seconds_per_fuel)])
	if auto_recipe != "":
		lines.append("Recipe: %s%s" % [Database.get_recipe_name(auto_recipe), _get_auto_source_note()])
	return "\n".join(lines)
