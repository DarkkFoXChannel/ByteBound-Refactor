extends SceneTree

# Диски: в склад сети — только пустые, окно накопителя с гнёздами, кнопки верстака с подсказками
var main: Node
var view := SubViewport.new()
var gm
var b
var bus
var failures: int = 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://test_disks.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.settings.apply_on_start = false
	main = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	view.size = Vector2i(1280, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.add_child(main)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func put(item: String, cell: Vector2i):
	bus.add_item_to_inventory.emit(item, 1)
	b.place(item, cell)
	return b.get_building(cell)

func run() -> void:
	await frames(5)
	b = gm.buildings
	bus = root.get_node("EventBus")
	gm.player.global_position = Vector2(19, 13) * 32.0 + Vector2(16, 16)
	for x in range(28, 50):
		for y in range(18, 36):
			gm.world.gather_layer.set_cell(Vector2i(x, y), -1)
	# Клетка 16: машины 2x2 в ряд; сеть общая, проводов нет
	var gen = put("Burner Generator", Vector2i(30, 26))
	put("Network Core", Vector2i(32, 26))
	var drive = put("Storage Drive", Vector2i(34, 26))
	var bench = put("Disk Workbench", Vector2i(36, 26))
	var terminal = put("Network Terminal", Vector2i(38, 26))
	var crate = put("Storage Crate", Vector2i(40, 26))
	gen.put_input("Wood", 5)
	gen.enqueue("Burn Wood", 5)
	drive.add("Data Disk 4K", 1)
	await ticks(5)
	var net = drive.data_network
	check(net.is_online, "сеть онлайн")

	print("== В склад сети — только пустые диски")
	var full_disk: String = gm.disks.make_unique("Data Disk 1K")
	gm.disks.get_cell(full_disk).add("Iron Ingot", 10)
	var filtered_disk: String = gm.disks.make_unique("Data Disk 1K")
	gm.disks.get_cell(filtered_disk).filter.append("Coal")
	check(net.get_free_space(full_disk) == 0 and net.put(full_disk, 1) == 0, "сеть не берёт диск с предметами")
	check(drive.insert_item(full_disk, 1) == 0, "Servo не кладёт диск с предметами на диски накопителя")
	check(net.put("Data Disk 1K", 2) == 2, "пустой обычный диск сеть берёт")
	check(net.put(filtered_disk, 1) == 1, "пустой диск с фильтром сеть берёт")
	check(crate.get_free_space(full_disk) > 0, "в ящик напрямую диск с предметами положить можно")
	bus.add_item_to_inventory.emit(full_disk, 1)
	await frames(2)
	terminal.interact()
	await frames(3)
	check(gm.storage_panel.deposit(full_disk) == 0 and gm.player.inventory.get_amount(full_disk) == 1, "через терминал диск с предметами не кладётся, остался в инвентаре")
	gm.storage_panel.close()

	print("== Окно накопителя: гнёзда и заполнение")
	drive.add("Data Tape 16K", 1)
	gm.disks.get_cell(drive.disks[1]).add("Stone", 8192)
	drive.interact()
	await frames(5)
	var grid: GridContainer = gm.storage_panel.slots_grid
	var disk_slots: Array = grid.get_children().filter(func(n): return "item" in n)
	check(grid.get_child_count() == 4 and disk_slots.size() == 2, "4 гнезда, из них 2 с дисками: %d / %d" % [grid.get_child_count(), disk_slots.size()])
	check(disk_slots[1].amount_label.text == "50%", "у ленты 16K вместо числа процент: %s" % disk_slots[1].amount_label.text)
	gm.disks.get_cell(drive.disks[1]).add("Stone", 4096)
	await create_timer(0.4).timeout
	check(disk_slots[1].amount_label.text == "75%", "процент обновляется сам: %s" % disk_slots[1].amount_label.text)
	check(gm.storage_panel.deposit(full_disk) == 1 and drive.disks.has(full_disk), "диск с предметами в гнездо накопителя вставляется")
	await frames(3)
	check(grid.get_children().filter(func(n): return "item" in n).size() == 3, "после вставки — 3 диска в гнёздах")
	gm.storage_panel.close()

	print("== Верстак: кнопки с подсказками")
	bus.add_item_to_inventory.emit("Data Disk 1K", 1)
	bench.insert("Data Disk 1K")
	bench.interact()
	await frames(5)
	var panel = gm.disk_workbench_panel
	check(panel.button_hints.size() == 5, "5 кнопок с подсказками")
	var unload: Control = panel.button_hints[0][0]
	var at := unload.get_global_rect().get_center()
	gm.is_mouse_in_window = true
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	view.push_input(move, true)
	await frames(5)
	var hovered: Dictionary = panel.get_hovered()
	check(hovered.get("Title", "") == gm.settings.menu_text("Выгрузить в сеть", "Unload to network") and hovered.has("Hint"), "наведение на кнопку: подсказка %s" % hovered)
	check(main.get_node("UI/Tooltip").text.begins_with(gm.settings.menu_text("Выгрузить в сеть", "Unload to network")), "подсказка у курсора про кнопку")
	panel._act(bench.clear_filter)
	check(bench.get_info().contains(bench.disk), "в подсказке верстака — имя диска")
	bench.take_out()
	check(bench.get_info().split("\n")[1] == "Empty", "пустой верстак — Empty, а не красное No disk")

	print("FAILURES: ", failures)
	quit(failures)
