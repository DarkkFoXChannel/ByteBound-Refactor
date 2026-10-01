class_name PowerNetwork
extends RefCounted

# Соединённые энергоузлы. Сеть пересобирается при каждой постройке и разборке
var members: Array[Building] = []
# Сколько Вт могут дать генераторы и сколько просят работающие машины
var supply: float = 0.0
var demand: float = 0.0
# Доля спроса, которую покрывают генераторы и батареи: множитель скорости машин
var satisfaction: float = 0.0
# Доля мощности генераторов, которая реально нужна: множитель расхода топлива
var usage: float = 0.0
# Батареи сейчас заряжаются (+Вт) или отдают энергию (-Вт)
var battery_flow: float = 0.0

func update(delta: float) -> void:
	supply = 0.0
	demand = 0.0
	var batteries: Array[Battery] = []
	for building in members:
		supply += building.get_power_supply()
		demand += building.get_power_demand()
		if building is Battery:
			batteries.append(building)

	var can_charge: float = 0.0
	var can_discharge: float = 0.0
	for battery in batteries:
		can_charge += battery.get_charge_limit(delta)
		can_discharge += battery.get_discharge_limit(delta)

	# Излишек уходит в батареи, нехватку батареи покрывают
	if demand <= supply:
		battery_flow = minf(supply - demand, can_charge)
		satisfaction = 1.0 if supply + can_discharge > 0.0 else 0.0
	else:
		battery_flow = -minf(demand - supply, can_discharge)
		satisfaction = (supply - battery_flow) / demand
	usage = 0.0 if supply <= 0.0 else minf((demand + maxf(battery_flow, 0.0)) / supply, 1.0)

	for battery in batteries:
		if battery_flow > 0.0:
			battery.change_charge(battery_flow * battery.get_charge_limit(delta) / can_charge * delta)
		elif battery_flow < 0.0:
			battery.change_charge(battery_flow * battery.get_discharge_limit(delta) / can_discharge * delta)

func get_summary() -> String:
	var text: String = "Grid: %d W needed / %d W made" % [roundi(demand), roundi(supply)]
	var stored: float = 0.0
	var capacity: float = 0.0
	for building in members:
		if building is Battery:
			stored += building.charge
			capacity += building.capacity
	if capacity > 0.0:
		text += "\nBatteries: %d%%" % roundi(stored / capacity * 100.0)
	return text
