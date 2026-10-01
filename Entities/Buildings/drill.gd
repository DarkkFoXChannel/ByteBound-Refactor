class_name Drill
extends Machine

@export var mine_time: float = 3.0
@export var output_limit: int = 50

# Объект под буром ("Copper Ore") и его плитка: вернётся на место при разборке
var deposit: String = ""
var deposit_atlas: Vector2i = Vector2i(-1, -1)

@onready var deposit_sprite: Sprite2D = get_node("Deposit")

func _ready() -> void:
	deposit_sprite.region_rect = Rect2(Vector2(deposit_atlas) * 32.0, Vector2(32.0, 32.0))

func _physics_process(delta: float) -> void:
	_exchange_with_network()
	_transfer_sides(delta)
	is_working = false
	if not has_job():
		return
	var rate: float = get_power_ratio() * get_speed()
	if rate <= 0.0:
		return
	is_working = true
	progress += delta * rate
	if progress >= mine_time:
		progress = 0.0
		var ore: String = get_ore()
		output[ore] = output.get(ore, 0) + 1
		GameManager.discover(ore)

func get_ore() -> String:
	return Database.objects[deposit]["Drop"]

func has_job() -> bool:
	return output.get(get_ore(), 0) < output_limit

func get_progress_ratio() -> float:
	return progress / mine_time

func get_status_text() -> String:
	var lines: PackedStringArray = []
	lines.append("Mining %s" % get_ore() if has_job() else "Storage full")
	lines.append(_get_power_text())
	lines.append("Ready: %d / %d" % [output.get(get_ore(), 0), output_limit])
	if get_speed() != speed:
		lines.append("Speed %d%%" % roundi(get_speed() / speed * 100.0))
	if has_side(SIDE_OUTPUT):
		lines.append("Sends ore to the output sides")
	elif is_data_online():
		lines.append("Sends ore to the network")
	return "\n".join(lines)

func get_save_data() -> Dictionary:
	var data: Dictionary = super()
	data["Deposit"] = deposit
	data["Deposit_Atlas"] = deposit_atlas
	return data

func load_save_data(data: Dictionary) -> void:
	super(data)
	deposit = data["Deposit"]
	deposit_atlas = data["Deposit_Atlas"]
