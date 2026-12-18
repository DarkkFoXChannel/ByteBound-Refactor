extends RefCounted

# Один образец в игровую секунду. Вектор хранит производство и потребление отдельно.
# История принадлежит миру и не обнуляется при перестройке энергосети.
const LIMIT := 300
var samples: Array[Dictionary] = []
var current: Dictionary = {}
var elapsed := 0.0

func _init() -> void:
	reset()

func reset() -> void:
	samples.clear()
	_next()

func _next() -> void:
	elapsed = 0.0
	current = {items = {}, sources = {}, devices = {}, power = {}, grid = Vector2.ZERO, peak = 0.0, duration = 0.0}

func record(item: String, made: float, spent: float, source: Building = null) -> void:
	if item.is_empty() or source is RobotArm or source is Storage:
		return
	var pair := Vector2(made, spent)
	current.items[item] = current.items.get(item, Vector2.ZERO) + pair
	if source:
		_attribute(current.sources, item, source, pair)

func _attribute(bucket: Dictionary, item: String, source: Building, pair: Vector2) -> void:
	var machines: Dictionary = bucket.get_or_add(item, {})
	var id := source.get_instance_id()
	if not machines.has(id):
		machines[id] = {name = source.item_name, cell = source.cell, rate = Vector2.ZERO}
	machines[id].rate += pair

func record_recipe(recipe: String, source: Building) -> void:
	var ingredients: Dictionary = Database.craftings[recipe].Ingredients
	for part: String in ingredients:
		record(part, 0, ingredients[part], source)
	record(Database.get_recipe_result(recipe), Database.get_recipe_amount(recipe), 0, source)

# Храним снимки без ссылок на удалённые узлы. Замена на той же клетке получает свой id.
func machine_rates(item: String, period: int, energy := false) -> Dictionary:
	var totals := {}
	var duration := 0.0
	for i in range(maxi(0, samples.size() - period), samples.size()):
		var sample := samples[i]
		duration += sample.duration
		var machines: Dictionary = sample["devices" if energy else "sources"].get(item, {})
		for id: int in machines:
			if totals.has(id):
				totals[id].rate += machines[id].rate
			else:
				totals[id] = machines[id].duplicate()
	for row: Dictionary in totals.values():
		row.rate *= (1.0 if energy else 60.0) / duration
	return totals

func power(item: String, supply: float, demand: float, delta: float, source: Building = null) -> void:
	var pair := Vector2(supply, demand) * delta
	# Сеть отдаёт энергию и рукам. В список машин логистику не включаем.
	current.grid += pair
	if source is RobotArm or source is Storage:
		return
	current.power[item] = current.power.get(item, Vector2.ZERO) + pair
	if source:
		_attribute(current.devices, item, source, pair)

func advance(delta: float) -> void:
	elapsed += delta
	if elapsed < 0.99999:
		return
	current.duration = elapsed
	samples.append(current)
	if samples.size() > LIMIT:
		samples.pop_front()
	_next()

func report(mode: String, period: int) -> Dictionary:
	var totals := {}
	var duration := 0.0
	var peak := 0.0
	var grid := Vector2.ZERO
	for i in range(maxi(0, samples.size() - period), samples.size()):
		var sample := samples[i]
		duration += sample.duration
		grid += sample.grid
		peak = maxf(peak, sample.peak)
		for item: String in sample[mode]:
			totals[item] = totals.get(item, Vector2.ZERO) + sample[mode][item]
	if duration > 0.0:
		grid /= duration
		for item: String in totals:
			totals[item] *= (60.0 if mode == "items" else 1.0) / duration
	return {rates = totals, seconds = roundi(duration), peak = peak, grid = grid}

# Суммы по интервалам сглаживают отдельные партии на графике.
func series(item: String, period: int, columns: int, mode: String = "items") -> Array[Vector2]:
	var points: Array[Vector2] = []
	if item.is_empty() and mode == "items":
		return points
	var step := maxi(1, ceili(float(period) / columns))
	var start := maxi(0, samples.size() - period)
	for i in range(start, samples.size(), step):
		var value := Vector2.ZERO
		var duration := 0.0
		for j in range(i, mini(i + step, samples.size())):
			var sample := samples[j]
			value += sample.grid if item == "" else sample[mode].get(item, Vector2.ZERO)
			duration += sample.duration
		points.append(value * (60.0 if mode == "items" else 1.0) / duration)
	return points
