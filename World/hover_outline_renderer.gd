class_name HoverOutlineRenderer
extends Node2D

var outline_texture: Texture2D
var draw_offset: Vector2 = Vector2.ZERO

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func show_outline(texture: Texture2D, target_position: Vector2, target_draw_offset: Vector2) -> void:
	if texture == null:
		clear_outline()
		return
	var changed: bool = outline_texture != texture or position != target_position or draw_offset != target_draw_offset or not visible
	if not changed:
		return
	outline_texture = texture
	position = target_position
	draw_offset = target_draw_offset
	visible = true
	queue_redraw()

func clear_outline() -> void:
	if not visible and outline_texture == null:
		return
	visible = false
	outline_texture = null
	queue_redraw()

func _draw() -> void:
	if outline_texture != null:
		draw_texture(outline_texture, draw_offset)
