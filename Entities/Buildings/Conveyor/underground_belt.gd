class_name UndergroundBelt
extends Building

const ITEM := "Underground Belt"
const MAX_DISTANCE := 6 # Между концами от одной до пяти скрытых клеток.
const SHEET := preload("res://Tiny Factory/Assets/Automation Components/Underground_Belt_A.png")
static var textures: Dictionary = {}

# В мире одна постройка на двух клетках. Скрытые ленты не входят в сетку мира,
# поэтому ни соседний тоннель, ни линия на поверхности не могут перехватить груз.
class Segment extends Conveyor:
	var following: Conveyor

	func _init() -> void:
		var layer := Node2D.new()
		layer.name = "Items"
		layer.show_behind_parent = true
		add_child(layer)
		collision_layer = 0
		collision_mask = 0

	func _get_next_belt() -> Conveyor:
		if following:
			return following
		var target := GameManager.buildings.get_building(cell + direction) as Conveyor
		return target if target and target.direction != -direction else null

	func _hand_over() -> void:
		pass # На выходе тоннеля груз может продолжить путь только по ленте.

	func accepts_items_from(from: Vector2i) -> bool:
		return following != null and from == -direction

	func _process(_delta: float) -> void:
		if drew_items or not items.is_empty():
			items_layer.queue_redraw()
		drew_items = not items.is_empty()

	func _draw() -> void:
		pass

var direction: Vector2i
var outlet: Vector2i
var segments: Array[Segment] = []

func setup(forward: Vector2i, distance: int) -> void:
	direction = forward
	outlet = cell + direction * distance
	for index in distance + 1:
		var belt := Segment.new()
		belt.direction = direction
		belt.cell = cell + direction * index
		belt.position = Vector2(belt.cell - cell) * Conveyor.TILE
		if index > 0:
			segments.back().following = belt
			belt.hide()
			belt.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			belt.show_behind_parent = true
		segments.append(belt)
		add_child(belt)

func get_cells() -> Array[Vector2i]:
	return [cell, outlet]

func get_contents() -> Dictionary:
	var contents: Dictionary = {}
	for belt in segments:
		for entry in belt.items:
			var item: String = entry["Item"]
			contents[item] = contents.get(item, 0) + 1
	return contents

func get_info() -> String:
	var count: int = 0
	for belt in segments:
		count += belt.items.size()
	return "%s\nCargo %d/%d" % [item_name, count, segments.size()]

func get_save_data() -> Dictionary:
	var slots: Array = []
	for belt in segments:
		slots.append(belt.get_save_data())
	return {Direction = direction, Slots = slots}

func load_save_data(data: Dictionary) -> void:
	var slots: Array = data["Slots"]
	setup(data["Direction"], slots.size() - 1)
	for index in slots.size():
		segments[index].load_save_data(slots[index])

static func texture(forward: Vector2i, exit_end: bool) -> AtlasTexture:
	var side := forward if exit_end else -forward
	var key := Vector4i(forward.x, forward.y, side.x, side.y)
	if not textures.has(key):
		var frame := AtlasTexture.new()
		frame.atlas = SHEET
		if forward.y == 0:
			frame.region = Rect2(16 if side.x > 0 else 48, 41 if forward.x > 0 else 9, 16, 23)
		else:
			frame.region = Rect2(78 if forward.y < 0 else 110, 13 if side.y > 0 else 48, 20, 19 if side.y > 0 else 16)
		textures[key] = frame
	return textures[key]

func _draw() -> void:
	for index in 2:
		var frame := texture(direction, index == 1)
		var center := Vector2(outlet - cell) * Conveyor.TILE * index
		draw_texture(frame, center + Vector2(-frame.get_width() * 0.5, 8 - frame.get_height()))
		# Подсветка заводской стрелки на крышке в цветах входа и выхода.
		var side := direction if index == 1 else -direction
		var arrow := Vector2(side.x * 2, -6) if side.x else Vector2(0, -5 if side.y > 0 else -3)
		draw_set_transform(center + arrow, Vector2(direction).angle())
		var color := Color("4aa8ff") if index == 0 else Color("ff9a3c")
		for column in 4:
			draw_rect(Rect2(column - 2, column - 4, 1, 8 - column * 2), color)
		draw_set_transform(Vector2.ZERO)
