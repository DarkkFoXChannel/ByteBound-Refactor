extends Building

# Деревья посажены со сдвигом на одну рубку. Для всех пяти достаточно
# сохранять одни часы. При полном складе время не накапливается.
const INTERVAL := 12.0
const CAPACITY := 20
const ROOTS := [Vector2(14, 14), Vector2(40, 11), Vector2(66, 14), Vector2(21, 33), Vector2(59, 33)]
const ORDER := [1, 0, 3, 4, 2]
const CYCLE := INTERVAL * 5.0
const PINE := preload("res://Tiny Factory/Assets/Tileset & Environment/Tree.png")
const TREES := preload("res://Tiny Factory/Assets/Tileset & Environment/Trees.png")
const YOUNG := preload("res://Entities/Buildings/Sapling/Sapling.png")
const CRATE := preload("res://Tiny Factory/Assets/Automation Components/Crate.png")
const GROUND := preload("res://Tiny Factory/Assets/Tileset & Environment/Environment_Tileset.png")
const ITEMS := preload("res://Tiny Factory/Assets/Item Icons/Items.png")
const GANTRY := preload("res://Entities/Buildings/Forestry/gantry.png")

var elapsed := 0.0
var wood := 0

func _physics_process(delta: float) -> void:
	if wood >= CAPACITY:
		return
	var before := int(elapsed / INTERVAL)
	var frame := int(elapsed * 10.0)
	elapsed += delta
	var cuts := int(elapsed / INTERVAL) - before
	if cuts >= CAPACITY - wood:
		elapsed = (before + CAPACITY - wood) * INTERVAL
	if cuts > 0:
		EventBus.factory_flow.emit("Wood", mini(cuts, CAPACITY - wood), 0.0, self)
	wood = mini(wood + cuts, CAPACITY)
	if int(elapsed * 10.0) != frame:
		queue_redraw()
	elapsed = fmod(elapsed, CYCLE)

func can_interact() -> bool:
	return wood > 0

func interact() -> void:
	if wood == 0:
		return
	var taken := extract_item("Wood", GameManager.player.inventory.get_free_space("Wood"))
	if taken == 0:
		GameManager.show_text("Inventory full", global_position, GameManager.TEXT_BAD)
		return
	EventBus.add_item_to_inventory.emit("Wood", taken)
	GameManager.show_text("+%d Wood" % taken, global_position)

func get_contents() -> Dictionary:
	return {"Wood": wood} if wood > 0 else {}

func get_takeable_items() -> Array[String]:
	var items: Array[String] = []
	if wood > 0:
		items.append("Wood")
	return items

func get_stock(item: String) -> int:
	return get_extractable(item)

func get_extractable(item: String) -> int:
	return wood if item == "Wood" else 0

func extract_item(item: String, amount: int) -> int:
	var taken := clampi(amount, 0, get_extractable(item))
	wood -= taken
	if taken > 0:
		queue_redraw()
	return taken

func get_info() -> String:
	return "%s\nWood: %d / %d" % [item_name, wood, CAPACITY]

func get_save_data() -> Dictionary:
	return {Elapsed = elapsed, Wood = wood}

func load_save_data(data: Dictionary) -> void:
	elapsed = fposmod(float(data.get("Elapsed", 0.0)), CYCLE)
	wood = clampi(int(data.get("Wood", 0)), 0, CAPACITY)

# Корни и ограда в пределах 80×48, кроны нависают над верхним краем.
func _draw() -> void:
	draw_set_transform(Vector2(-40, -24))
	for p: Vector2 in ROOTS:
		draw_texture_rect_region(GROUND, Rect2(p - Vector2(8, 6), Vector2(16, 12)), Rect2(136, 10, 16, 12))
	for tuft: Vector2 in [Vector2(7, 23), Vector2(28, 16), Vector2(65, 27), Vector2(9, 34)]:
		draw_texture_rect_region(GROUND, Rect2(tuft, Vector2(9, 8)), Rect2(179, 6, 9, 8))
	for x: int in [2, 76]:
		draw_rect(Rect2(x - 1, 0, 3, 43), Color("653322"))
		draw_rect(Rect2(x - 1, 0, 1, 42), Color("dd8749"))
		for y: int in [16, 29]:
			_post(x, y)
	_rail(2, 76, 4)
	var cut := int(elapsed / INTERVAL)
	var phase := fmod(elapsed, INTERVAL)
	for i in ROOTS.size():
		var age := (cut - ORDER.find(i) - 1 + ORDER.size()) % ORDER.size()
		_tree(i, age, phase)
	_rail(2, 19, 46)
	_rail(59, 76, 46)
	draw_texture(CRATE, Vector2(23, 31))
	# Шесть брёвен в три ряда, первое появляется сразу после первой рубки.
	for i in ceili(6.0 * wood / CAPACITY):
		var row := 0 if i < 3 else (1 if i < 5 else 2)
		var x: int = [36, 44, 52, 40, 48, 44][i]
		draw_texture_rect_region(ITEMS, Rect2(x, 32 - row * 6, 16, 16), Rect2(0, 16, 16, 16))
	_gantry(cut, phase)

func _tree(i: int, age: int, phase: float) -> void:
	var p: Vector2 = ROOTS[i]
	draw_rect(Rect2(p - Vector2(9, 2), Vector2(18, 3)), Color("233a2670"))
	draw_rect(Rect2(p - Vector2(6, 3), Vector2(12, 5)), Color("233a2640"))
	if age == 0 and phase < 4.0:
		draw_texture_rect_region(PINE, Rect2(p - Vector2(8, 5), Vector2(16, 6)), Rect2(8, 40, 16, 6))
		draw_rect(Rect2(p - Vector2(5, 6), Vector2(10, 2)), Color("f6bb71"))
	elif age < 2:
		var frame := 0 if age == 0 else (1 if phase < 5.0 else 2)
		draw_texture_rect_region(YOUNG, Rect2(p - Vector2(16, 23), Vector2(32, 32)), Rect2(frame * 32, 0, 32, 32))
	else:
		var tree := TREES if i == 2 else PINE
		var u := 32 if i == 2 else 0
		# У молодой ели пока нет нижнего яруса веток.
		if age == 2:
			draw_texture_rect_region(tree, Rect2(p - Vector2(16, 9), Vector2(32, 9)), Rect2(u, 35, 32, 9))
			draw_texture_rect_region(tree, Rect2(p - Vector2(16, 35), Vector2(32, 26)), Rect2(u, 0, 32, 26))
		else:
			if age == 4 and phase > INTERVAL - 2.0 and int(phase * 10.0) % 4 == 2:
				var side := 1 if p.x < 32 else -1
				p.x -= side
				for chip: Vector2 in [Vector2(7, -9), Vector2(9, -6), Vector2(5, -12)]:
					draw_rect(Rect2(p + chip * Vector2(side, 1), Vector2(2, 2)), Color("ffce7e"))
			draw_texture_rect_region(tree, Rect2(p - Vector2(16, 44), Vector2(32, 48)), Rect2(u, 0, 32, 48))

func _gantry(cut: int, phase: float) -> void:
	# Поперечина едет вдоль боковых рельсов, каретка — к стволу.
	var prev: Vector2 = ROOTS[ORDER[cut - 1]]
	var target: Vector2 = ROOTS[ORDER[cut]]
	var pos := prev.lerp(target, smoothstep(1.0, INTERVAL - 4.0, phase)).round()
	var beam := pos.y - 17
	for x: int in [0, 75]:
		draw_rect(Rect2(x, -10, 5, 34), Color.BLACK)
		draw_rect(Rect2(x + 1, -9, 3, 32), Color("314258"))
		draw_rect(Rect2(x + 1, -9, 1, 32), Color("a9b1c7"))
		for y: int in [-10, 21]:
			draw_texture_rect_region(GANTRY, Rect2(x, y, 5, 8), Rect2(24, 0, 5, 8))
	draw_rect(Rect2(3, beam - 2, 74, 5), Color.BLACK)
	draw_rect(Rect2(3, beam - 1, 74, 3), Color("314258"))
	draw_rect(Rect2(3, beam - 1, 74, 1), Color("a9b1c7"))
	for x in range(8, 74, 8):
		draw_rect(Rect2(x, beam, 2, 1), Color("56677d"))
	for x: int in [0, 73]:
		draw_texture_rect_region(GANTRY, Rect2(x, beam - 4, 7, 9), Rect2(17, 0, 7, 9))

	# Захват поднимается после рубки. При заполнении склада остаётся поднятым.
	var active := wood < CAPACITY
	var reach := maxf(1.0 - smoothstep(0.0, 1.0, phase), smoothstep(INTERVAL - 4.0, INTERVAL - 2.0, phase)) if active else 0.0
	var cutting := active and phase >= INTERVAL - 2.0
	var stroke := int(phase * 10.0) % 4
	var jaw := beam + 5 + roundi(reach * 6.0)
	var gap := 2 if cutting and stroke >= 2 else 4
	draw_texture_rect_region(GANTRY, Rect2(pos.x - 3, beam, 6, 12), Rect2(0, 12, 6, 12))
	draw_rect(Rect2(pos.x - gap, jaw, gap * 2, 3), Color.BLACK)
	draw_rect(Rect2(pos.x - gap, jaw + 1, gap * 2, 1), Color("56677d"))
	draw_texture_rect_region(GANTRY, Rect2(pos.x - gap - 4, jaw, 5, 7), Rect2(6, 12, 5, 7))
	draw_texture_rect_region(GANTRY, Rect2(pos.x + gap - 1, jaw, 5, 7), Rect2(11, 12, 5, 7))
	draw_texture_rect_region(GANTRY, Rect2(pos.x - 8, beam - 7, 16, 12), Rect2(0, 0, 16, 12))
	if active:
		draw_rect(Rect2(pos.x - 5, beam - 3, 3, 2), Color("ff6100") if cutting else Color("58f3df"))

func _post(x: int, y: int) -> void:
	draw_rect(Rect2(x - 2, y - 10, 5, 11), Color("43241e"))
	draw_rect(Rect2(x - 1, y - 9, 3, 9), Color("a4542e"))
	draw_rect(Rect2(x - 1, y - 9, 3, 2), Color("f5b768"))

func _rail(a: int, b: int, y: int) -> void:
	for offset: int in [3, 7]:
		draw_rect(Rect2(a, y - offset, b - a, 3), Color("653322"))
		draw_rect(Rect2(a, y - offset, b - a, 1), Color("dd8749"))
	for x in range(a, b - 8, 18):
		_post(x, y)
	_post(b, y)
