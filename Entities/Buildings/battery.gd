class_name Battery
extends Building

# Запас в джоулях и сколько Вт можно принять или отдать
@export var capacity: float = 6000.0
@export var max_rate: float = 40.0

@onready var sprite: Sprite2D = get_node("Sprite2D")

var charge: float = 0.0
# Сколько Вт батарея сейчас принимает (+) или отдаёт (-), задаёт энергосеть
var rate: float = 0.0

func _process(_delta: float) -> void:
	# Кадры 0-4 — уровень заряда
	sprite.frame = clampi(roundi(charge / capacity * 4.0), 0, 4)

func get_charge_limit(delta: float) -> float:
	return minf(max_rate, (capacity - charge) / delta)

func get_discharge_limit(delta: float) -> float:
	return minf(max_rate, charge / delta)

func change_charge(amount: float) -> void:
	charge = clampf(charge + amount, 0.0, capacity)

# 1 Вт — это 1 Дж в секунду: отсюда и время до полной или пустой батареи
func get_info() -> String:
	var text: String = "%s\nCharge %d / %d J  (%d%%)" % [item_name, roundi(charge), roundi(capacity), roundi(charge / capacity * 100.0)]
	if rate >= 1.0:
		text += "\nCharging +%d W, full in %s" % [roundi(rate), _format_time((capacity - charge) / rate)]
	elif rate <= -1.0:
		text += "\nDischarging %d W, empty in %s" % [roundi(-rate), _format_time(charge / -rate)]
	return text

func _format_time(seconds: float) -> String:
	if seconds < 120.0:
		return "%d s" % ceili(seconds)
	return "%d min" % ceili(seconds / 60.0)

func get_save_data() -> Dictionary:
	return {Charge = charge}

func load_save_data(data: Dictionary) -> void:
	charge = data.get("Charge", 0.0)
