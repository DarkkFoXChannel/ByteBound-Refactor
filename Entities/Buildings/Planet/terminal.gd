extends Building

const COSTS := [
	{"Steel Ingot": 16, "Iron Gear": 24, "Motor": 8, "Circuit": 12},
	{"Glass": 12, "Blank Board": 18, "Circuit": 36, "Processor": 8},
	{"Blank Board": 4, "Circuit": 4, "Gold Ingot": 2},
]
const TRIP := 2
const DURATION := 24.0
const YIELD_COUNT := 8
const CRATE := preload("res://Entities/Buildings/StorageCrate/Storage Crate.png")
var paid: Array = [{}, {}, {}]
var selected := 0
var remaining := 0.0
var output := 0
var flights := 0
var delivered := 0
# Рейс засчитывается только после разгрузки последнего процессора.
var automatic_trip := true
var automatic_streak := 0
var best_streak := 0

func _ready() -> void:
	add_to_group("planet")
	_sync()

func interact() -> void:
	get_tree().get_first_node_in_group("planet_panel").open(self)

func can_interact() -> bool:
	return true

func title(index: int) -> String:
	return GameManager.settings.menu_text(["Грузовой док", "Навигация", "Орбита"][index], ["Cargo dock", "Guidance", "Orbit"][index])

func progress(index: int) -> int:
	var total := 0
	var count := 0
	for part in COSTS[index]:
		total += int(COSTS[index][part])
		count += int(paid[index].get(part, 0))
	return floori(count * 100.0 / total)

func complete(index: int) -> bool:
	return progress(index) == 100

func online() -> bool:
	return complete(0) and complete(1)

func choose(index: int) -> void:
	if index == TRIP and not online():
		return
	selected = index
	_sync()

func accepts_items_from(side: Vector2i) -> bool:
	return side == Vector2i.DOWN

func get_insert_space(item: String) -> int:
	if selected == TRIP and (not online() or remaining > 0 or output > 0):
		return 0
	return int(COSTS[selected].get(item, 0)) - get_stock(item)

func get_stock(item: String) -> int:
	return paid[selected].get(item, 0)

func insert_item(item: String, amount: int) -> int:
	return _accept(item, amount, true)

func deposit(item: String) -> void:
	var count := _accept(item, GameManager.player.inventory.get_amount(item), false)
	if count > 0:
		EventBus.remove_item_from_inventory.emit(item, count)

func _accept(item: String, amount: int, automatic: bool) -> int:
	var count := mini(amount, get_insert_space(item))
	if count <= 0:
		return 0
	paid[selected][item] = get_stock(item) + count
	if automatic:
		delivered += count
	elif selected == TRIP:
		automatic_trip = false
		automatic_streak = 0
	if complete(selected):
		if selected == TRIP:
			remaining = DURATION
		else:
			GameManager.show_text(title(selected) + "  100%", global_position, GameManager.TEXT_GOOD)
	_sync()
	return count

func _physics_process(delta: float) -> void:
	if remaining <= 0:
		return
	remaining = maxf(0, remaining - delta)
	if remaining == 0:
		for part: String in paid[TRIP]:
			EventBus.factory_flow.emit(part, 0.0, paid[TRIP][part], self)
		paid[TRIP].clear()
		output = YIELD_COUNT
		EventBus.factory_flow.emit("Processor", YIELD_COUNT, 0.0, self)
		flights += 1
		GameManager.discover("Processor")
		GameManager.show_text("+8 Processor", global_position, GameManager.TEXT_GOOD)
	_sync()

func get_takeable_items() -> Array[String]:
	var items: Array[String] = []
	if output > 0:
		items.append("Processor")
	return items

func get_extractable(item: String) -> int:
	return output if item == "Processor" else 0

func extract_item(item: String, amount: int) -> int:
	var n := clampi(amount, 0, get_extractable(item))
	output -= n
	if n > 0 and output == 0:
		automatic_streak = automatic_streak + 1 if automatic_trip else 0
		best_streak = maxi(best_streak, automatic_streak)
		automatic_trip = true
	_sync()
	return n

func collect() -> void:
	if output > 0 and GameManager.player.inventory.can_exchange({}, {"Processor": output}):
		automatic_trip = false
		EventBus.add_item_to_inventory.emit("Processor", extract_item("Processor", output))
	elif output > 0:
		GameManager.show_text(GameManager.settings.menu_text("Карман полон", "Inventory full"), global_position, GameManager.TEXT_BAD)

func get_info() -> String:
	if output:
		return "Processor × %d" % output
	if remaining > 0:
		return title(TRIP) + "  %d s" % ceili(remaining)
	return "%s  %d%%" % [title(selected), progress(selected)]

func _sync() -> void:
	$Sprite2D.frame = 2 if online() else 1
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-32,-19,64,43), UiStyle.SLOT_SHADOW)
	draw_rect(Rect2(-31,-18,62,40), UiStyle.NAVY_3)
	draw_rect(Rect2(-31,-18,62,2), UiStyle.LIGHT)
	for i in 2:
		var x := -30 + i * 44
		draw_rect(Rect2(x,-15,16,19), UiStyle.NAVY_0)
		if complete(i):
			if i == 0:
				draw_texture_rect(CRATE, Rect2(x,-16,16,16), false)
			else:
				draw_texture_rect(Database.get_item_icon("Processor"), Rect2(x,-16,16,16), false)
		else:
			for y in range(-13, 0, 3):
				draw_rect(Rect2(x+2,y,12,1), UiStyle.STEEL)
		draw_rect(Rect2(x,5,16,3), UiStyle.SLOT_SHADOW)
		draw_rect(Rect2(x,5,roundi(progress(i)*0.16),3), UiStyle.GREEN if complete(i) else UiStyle.ORANGE)
		if i == selected:
			draw_rect(Rect2(x,-16,16,25), UiStyle.ORANGE, false, 1)
	draw_rect(Rect2(-31,10,62,12), UiStyle.NAVY_0)
	for x in [-24,-8,8,24]:
		draw_rect(Rect2(x-6,11,12,10), UiStyle.NAVY_2)
		for y in 4:
			draw_rect(Rect2(x-y,13+y,1,3), UiStyle.ORANGE)
			draw_rect(Rect2(x+y,13+y,1,3), UiStyle.ORANGE)
	if output > 0:
		draw_texture_rect(Database.get_item_icon("Processor"), Rect2(-8,-6,16,16), false)
	elif selected == TRIP:
		var ratio := 1.0 - remaining / DURATION if remaining > 0 else progress(TRIP) * 0.01
		draw_rect(Rect2(-11,5,roundi(22*ratio),3), UiStyle.GREEN)

func get_save_data() -> Dictionary:
	return {
		Paid = paid, Selected = selected, Remaining = remaining, Output = output, Flights = flights, Delivered = delivered,
		AutomaticTrip = automatic_trip, AutomaticStreak = automatic_streak, BestStreak = best_streak,
	}

func load_save_data(data: Dictionary) -> void:
	paid = data.Paid
	selected = data.Selected
	remaining = data.Remaining
	output = data.Output
	flights = data.Flights
	delivered = data.Delivered
	# Об участии игрока в уже начатом рейсе старого мира данных нет.
	automatic_trip = data.get("AutomaticTrip", paid[TRIP].is_empty() and remaining <= 0 and output == 0)
	automatic_streak = data.get("AutomaticStreak", 0)
	best_streak = data.get("BestStreak", 0)
