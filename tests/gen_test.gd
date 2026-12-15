extends SceneTree

var main: Node
var gm
var failures: int = 0

const SAVE_PATH := "user://test_gen.sav"

func _initialize() -> void:
	var save_manager = root.get_node("GameManager").save_manager
	save_manager.save_path = SAVE_PATH
	save_manager.is_autosave_enabled = false
	root.get_node("GameManager").settings.settings_path = "user://test_settings.cfg"
	root.get_node("GameManager").settings.apply_on_start = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	spawn_main()
	run.call_deferred()

func spawn_main() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main

func frames(n: int) -> void:
	for i in n:
		await process_frame

func check(cond: bool, what: String) -> void:
	print("  OK   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1

func player_cell() -> Vector2i:
	return gm.world.terrain.local_to_map(gm.player.global_position)

func run() -> void:
	await frames(5)
	gm = root.get_node("GameManager")
	var world = gm.world
	print("== Новый мир")
	check(world.map_seed != 0, "сид мира: %d" % world.map_seed)
	check(world.is_land(player_cell()), "игрок на суше")
	check(world.water_body.get_child_count() > 20, "у воды есть коллизия")

	print("== Нельзя уйти в воду")
	for action in ["move_left", "move_up", "move_right", "move_down"]:
		Input.action_press(action)
		Engine.time_scale = 4.0
		await create_timer(12.0).timeout
		Engine.time_scale = 1.0
		Input.action_release(action)
		check(world.is_land(player_cell()), "после %s игрок на суше, клетка %s" % [action, player_cell()])

	# У самого берега: суша, слева вода, рядом нет объектов
	var coast: Vector2i = Vector2i(-1, -1)
	for cell in world.terrain.get_used_cells():
		if world.is_land(cell) and not world.is_land(cell + Vector2i.LEFT) and world.get_object_at(cell) == "" and world.get_object_at(cell + Vector2i.RIGHT) == "":
			coast = cell
			break
	gm.player.global_position = world.terrain.map_to_local(coast + Vector2i.RIGHT)
	await frames(2)
	Input.action_press("move_left")
	Engine.time_scale = 4.0
	await create_timer(8.0).timeout
	Engine.time_scale = 1.0
	Input.action_release("move_left")
	check(world.is_land(player_cell()), "у берега %s игрок не зашёл в воду: %s" % [coast, player_cell()])

	print("== Сохранение мира")
	var terrain_data: PackedByteArray = world.terrain.tile_map_data
	var objects_data: PackedByteArray = world.gather_layer.tile_map_data
	var map_seed: int = world.map_seed
	var position: Vector2 = gm.player.global_position
	root.get_node("GameManager").save_manager.save_game()
	main.queue_free()
	await frames(2)
	spawn_main()
	await frames(5)
	world = gm.world
	check(world.map_seed == map_seed, "сид сохранился")
	check(world.terrain.tile_map_data == terrain_data, "остров тот же")
	check(world.gather_layer.tile_map_data == objects_data, "ресурсы те же")
	check(gm.player.global_position.distance_to(position) < 1.0, "игрок там же")

	print("== Новый мир из меню")
	gm.save_manager.save_directory = "user://gen_test/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(gm.save_manager.save_directory))
	gm.save_manager.prepare_new("Test", map_seed ^ 1)
	reload_current_scene()
	await frames(8)
	world = gm.world
	check(FileAccess.file_exists(SAVE_PATH), "старое сохранение осталось на месте")
	check(FileAccess.file_exists(gm.save_manager.save_path), "новый мир записан отдельно")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gm.save_manager.save_path))
	check(world.map_seed != map_seed and world.terrain.tile_map_data != terrain_data, "сгенерирован другой остров")

	print("\nFAILURES: ", failures)
	quit(1 if failures > 0 else 0)
