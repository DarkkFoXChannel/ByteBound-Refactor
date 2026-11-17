extends Node2D

# Отклик мира на стройку, как в рогаликах: поставленная постройка «приземляется» — спрайт сплющивается
# и отпружинивает, у основания разлетается пыль; разобранная — хлопает облачком. Модуль: только слушает
# EventBus (building_placed, building_removed), без него постройки работают как раньше

const DUST: Color = Color(0.86, 0.8, 0.68, 0.9)
const PUFF: Color = Color(0.92, 0.92, 0.96, 0.9)
const SQUASH: Vector2 = Vector2(1.14, 0.82)
const SQUASH_TIME: float = 0.22
# Пыль тормозит: доля скорости, которая остаётся за секунду
const DRAG: float = 0.02

# Пылинки: {Pos, Vel, Life, Max, Color, Size}
var particles: Array[Dictionary] = []

func _ready() -> void:
	z_index = 20
	EventBus.building_placed.connect(_on_placed)
	EventBus.building_removed.connect(_on_removed)

func _process(delta: float) -> void:
	if particles.is_empty():
		return
	var drag: float = pow(DRAG, delta)
	for particle in particles:
		particle["Pos"] += particle["Vel"] * delta
		particle["Vel"] *= drag
		particle["Life"] -= delta
	particles = particles.filter(func(particle: Dictionary) -> bool: return particle["Life"] > 0.0)
	queue_redraw()

func _draw() -> void:
	for particle in particles:
		var color: Color = particle["Color"]
		color.a *= particle["Life"] / particle["Max"]
		var side: float = particle["Size"]
		draw_rect(Rect2((particle["Pos"] - Vector2.ONE * side / 2.0).round(), Vector2.ONE * side), color)

# Спрайт сплющивается и отпружинивает; у построек без спрайта (ленты, трубы) — только пыль
func _on_placed(building: Node) -> void:
	var body: Node2D = building as Node2D
	if body == null or not "size" in building:
		return
	var sprite: Node2D = building.get_node_or_null("Sprite2D") as Node2D
	if sprite:
		sprite.scale = SQUASH
		sprite.create_tween().tween_property(sprite, "scale", Vector2.ONE, SQUASH_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var half: Vector2 = Vector2(building.size) * 8.0
	for n in 10:
		var side_sign: float = -1.0 if n % 2 == 0 else 1.0
		var start: Vector2 = body.global_position + Vector2(side_sign * randf_range(0.3, 1.0) * half.x, half.y - 2.0)
		_add(start, Vector2(side_sign * randf_range(20.0, 45.0), randf_range(-18.0, -4.0)), DUST, randf_range(0.3, 0.45), 2.0)

func _on_removed(_item: String, world_pos: Vector2, footprint: Vector2i) -> void:
	var radius: float = maxf(footprint.x, footprint.y) * 6.0
	for n in 14:
		var direction: Vector2 = Vector2.from_angle(TAU * n / 14.0 + randf_range(-0.2, 0.2))
		_add(world_pos + direction * radius * 0.4, direction * randf_range(30.0, 60.0), PUFF if n % 3 else DUST, randf_range(0.3, 0.5), 3.0 if n % 4 == 0 else 2.0)

func _add(at: Vector2, velocity: Vector2, color: Color, life: float, side: float) -> void:
	particles.append({Pos = at, Vel = velocity, Life = life, Max = life, Color = color, Size = side})
