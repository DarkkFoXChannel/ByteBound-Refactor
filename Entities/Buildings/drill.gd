class_name Drill
extends Machine

@export var mine_time: float = 2.5
@export var output_limit: int = 50

func _physics_process(delta: float) -> void:
	_transfer_ports(delta)
	is_working = false
	if not has_job():
		return
	var rate: float = get_power_ratio() * get_speed()
	if rate <= 0.0:
		return
	is_working = true
	progress += delta * rate
	if progress + 0.00001 >= mine_time:
		progress = maxf(0.0, progress - mine_time)
		var ore: String = get_ore()
		output[ore] = output.get(ore, 0) + 1
		EventBus.factory_flow.emit(ore, 1.0, 0.0, self)
		GameManager.discover(ore)

# Руда выпадает только из жёлоба — снизу справа, у отражённого бура снизу слева — на ленту под ним,
# если она не смотрит в бур. С других сторон бур с лентами не связан
func get_chute_cell() -> Vector2i:
	return cell + Vector2i(0 if mirrored else size.x - 1, size.y)

func get_output_belt() -> Conveyor:
	var belt: Conveyor = GameManager.buildings.get_building(get_chute_cell()) as Conveyor
	return belt if belt and belt.direction != Vector2i.UP else null

# Модуль залежей может отсутствовать — тогда бур просто ничего не добывает
func _get_deposits() -> Deposits:
	return GameManager.world.deposits if GameManager.world else null

# Достаточно одной клетки под основанием. Две залежи не удваивают скорость.
func get_ore() -> String:
	var deposits: Deposits = _get_deposits()
	if deposits:
		for area_cell in get_cells():
			var drop: String = deposits.get_drop(area_cell)
			if drop != "":
				return drop
	return ""

func has_job() -> bool:
	var ore: String = get_ore()
	return ore != "" and output.get(ore, 0) < output_limit

func get_progress_ratio() -> float:
	return progress / mine_time

# Значок в мире: руда залежи и прогресс добычи; выход полон — «full»
func get_badge() -> Dictionary:
	var ore: String = get_ore()
	var count: int = 0
	for item in output:
		count += output[item]
	if ore == "" and count == 0:
		return {}
	var state: String = "full" if ore != "" and not has_job() else _get_badge_state(ore != "")
	return {Item = ore if ore != "" else output.keys()[0], Progress = get_progress_ratio(), State = state, Count = count}

func get_alert() -> String:
	var ore: String = get_ore()
	if ore == "":
		return "No deposit"
	if output.get(ore, 0) >= output_limit:
		return "Output full"
	return super()

func get_status_text() -> String:
	var ore: String = get_ore()
	var lines: PackedStringArray = []
	if ore == "":
		lines.append("No deposit")
	else:
		lines.append("Mining %s" % ore if has_job() else "Storage full")
	lines.append(_get_power_text())
	var waiting: int = output.get(ore, 0)
	if ore == "":
		for item in output:
			waiting += output[item]
	lines.append("Ready: %d / %d" % [waiting, output_limit])
	if get_speed() != speed:
		lines.append("Speed %d%%" % roundi(get_speed() / speed * 100.0))
	if get_output_belt() != null:
		lines.append("Drops ore onto the belt under its chute")
	return "\n".join(lines)

func load_save_data(data: Dictionary) -> void:
	super(data)
	# Сохранения до залежей: бур стоял на глыбах и забирал их под себя — теперь под ним их залежь
	var old_deposit: String = Database.get_boulder_deposit(data.get("Deposit", ""))
	var deposits: Deposits = _get_deposits()
	if old_deposit == "" or deposits == null:
		return
	for offset in data.get("Deposit_Tiles", {}):
		if deposits.get_deposit(cell + offset) == "":
			deposits.set_deposit(cell + offset, old_deposit)
