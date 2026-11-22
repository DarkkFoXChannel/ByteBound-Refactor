class_name Sapling
extends Building

@export var grow_time: float = 300.0

@onready var sprite: Sprite2D = get_node("Sprite2D")

var growth: float = 0.0

func _physics_process(delta: float) -> void:
	growth += delta
	# Кадры 0-2 — стадии роста
	sprite.frame = mini(int(growth / grow_time * 3.0), 2)
	if growth >= grow_time:
		GameManager.buildings.grow_tree(self)

func get_info() -> String:
	return "%s\nGrowing: %d%%" % [item_name, mini(roundi(growth / grow_time * 100.0), 100)]

func get_save_data() -> Dictionary:
	return {Growth = growth}

func load_save_data(data: Dictionary) -> void:
	growth = data.get("Growth", 0.0)
