extends SceneTree

# Проверка копии сохранения со стендами: загружается, сети онлайн, склад и стенды на месте
var gm

func _initialize() -> void:
	gm = root.get_node("GameManager")
	gm.save_manager.save_path = "user://benches_dry.sav"
	gm.save_manager.is_autosave_enabled = false
	gm.settings.apply_on_start = false
	root.add_child(load("res://main.tscn").instantiate())
	run.call_deferred()

func run() -> void:
	for i in 10:
		await process_frame
	var b = gm.buildings
	var counts: Dictionary = {}
	for building in b.get_placed_buildings():
		counts[building.item_name] = counts.get(building.item_name, 0) + 1
	print("buildings: ", counts)
	print("pipes ", b.pipes.size(), " data devices ", b.data_network.endpoints.size())
	Engine.time_scale = 4.0
	await create_timer(6.0).timeout
	Engine.time_scale = 1.0
	print("data network online ", b.data_network.is_online, " items ", b.data_network.get_items().size(), " ", b.data_network.get_process_text())
	var power = b.networks[0]
	print("power supply %.0f demand %.0f satisfaction %.2f" % [power.supply, power.demand, power.satisfaction])
	var crates: int = 0
	for building in b.get_placed_buildings():
		if building.item_name == "Storage Crate" and building.get_items().size() > 0:
			crates += 1
	print("crates with items ", crates, " discovered ", gm.player.inventory.discovered_items.size())
	quit()
