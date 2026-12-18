extends SceneTree

# Вручную с графикой: Godot -s tests/smelter_shots.gd
# Слева направо — печь, плавильня в покое, плавка стали, установка, котёл.
const SMELTER := "Alloy Smelter"
const SHOTS := "res://tests/logs/shots/"
var gm
var db
var b
var failures := 0

func _initialize() -> void:
	gm = root.get_node("GameManager")
	db = root.get_node("Database")
	gm.settings.apply_on_start = false
	gm.settings.settings_path = "user://test_settings.cfg"
	gm.save_manager.is_autosave_enabled = false
	gm.save_manager.save_path = "user://test_smelter_shots.sav"
	var main: Node = load("res://main.tscn").instantiate()
	main.get_node("Game/World").use_generated_map = false
	root.add_child(main)
	main.get_node("UI").hide()
	run.call_deferred()
	create_timer(35.0, true, false, true).timeout.connect(func() -> void: quit(1))

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("  OK   " if ok else "  FAIL ", message)

func build(item: String, x: int, y: int = 26) -> Node:
	root.get_node("EventBus").add_item_to_inventory.emit(item, 1)
	b.place(item, Vector2i(x, y))
	return b.get_building(Vector2i(x, y))

func run() -> void:
	for i in 6:
		await process_frame
	b = gm.buildings
	gm.world.deposits.clear_deposits()
	for x in range(23, 50):
		for y in range(20, 35):
			gm.world.gather_layer.erase_cell(Vector2i(x, y))
	build("Stone Furnace", 26)
	var idle := build(SMELTER, 29)
	var active := build(SMELTER, 33)
	build("Boiler", 41)
	var generator := build("Burner Generator", 33, 35)
	generator.select_recipe("Burn Coal")
	generator.put_input("Coal", 2)
	active.select_recipe("Steel Ingot")
	active.put_input("Coal", 2)
	active.put_input("Iron Ingot", 4)
	active.network.update(0.0)

	var icon: Texture2D = db.get_item_icon(SMELTER)
	b.set_process(false)
	b.set_build_item(SMELTER)
	b.ghost.global_position = b.get_center(Vector2i(37, 26), idle.size)
	b.ghost.modulate = b.GHOST_OK
	check(idle.size == Vector2i(3, 2) and icon.get_size() == Vector2(48, 48), "3×2 и свес 16")
	check(icon == idle.sprite.texture and icon == b.ghost.texture, "Общая текстура")
	check(b.ghost.offset == idle.sprite.offset and idle.sprite.offset == Vector2(0, -8), "Совпадение основания")
	gm.camera.set_process(false)
	gm.camera.set_physics_process(false)
	gm.camera.zoom = Vector2(4, 4)
	gm.camera.global_position = Vector2(35.5, 27.5) * 16
	gm.camera.reset_physics_interpolation()
	await physics_frame
	var player: CharacterBody2D = gm.player
	player.global_position = idle.global_position + Vector2(-30, -23)
	check(player.move_and_collide(Vector2(60, 0), true) == null, "За свесом свободно")
	player.global_position = idle.global_position + Vector2(0, -23)
	check(player.move_and_collide(Vector2(0, 40), true) != null, "Фасад блокирует")
	player.global_position += Vector2(-14, 0)
	player.reset_physics_interpolation()

	var items := ["Glass", "Blank Board", "Circuit", "Processor"]
	var textures := {}
	var controls := Control.new()
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	overlay.add_child(controls)
	var style = load("res://UI/Theme/ui_style.gd")
	var bar := [SMELTER, "Glass", "Blank Board", "Circuit", "Processor"]
	for i in bar.size():
		var slot: Panel = style.make_slot(controls, Rect2(532 + 44 * i, 592, 40, 40))
		style.make_icon(slot, bar[i], Rect2(4, 4, 32, 32))
	for i in items.size():
		var tile := Sprite2D.new()
		tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tile.texture = db.get_item_icon(items[i])
		tile.position = gm.camera.position + Vector2((i - 1.5) * 30, 36)
		root.add_child(tile)
		textures[hash(tile.texture.get_image().get_data())] = true
	check(textures.size() == items.size(), "Разные иконки стекла, заготовки, схемы и процессора")

	await create_timer(0.65).timeout
	check(active.is_working and active.sprite.region_enabled and active.sprite.texture == active.work_sheet, "Плавка включает анимацию")
	var frames := {}
	for i in active.work_frames:
		var frame: Image = active.work_sheet.get_image().get_region(Rect2i(i * 48, 0, 48, 48))
		frames[hash(frame.get_data())] = true
	check(frames.size() == 4, "Четыре разных кадра плавки")
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
		await RenderingServer.frame_post_draw
		var screenshot: Image = root.get_texture().get_image()
		check(screenshot.save_png(SHOTS + "smelter.png") == OK, "Снимок")
	active.stop()
	await physics_frame
	await process_frame
	await process_frame
	check(active.sprite.texture == icon and not active.sprite.region_enabled, "После остановки возвращается общий спрайт")
	print("FAILURES: ", failures)
	quit(1 if failures else 0)
