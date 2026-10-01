extends Control

# Всплывающие надписи над точкой мира: "+12 Wood", "Inventory full"
const LIFETIME: float = 1.2
const RISE_SPEED: float = 28.0
const STACK_STEP: float = 22.0
const LABEL_SETTINGS: LabelSettings = preload("res://UI/Crafting/label_settings_White_24.tres")

var texts: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.floating_text_requested.connect(_on_floating_text_requested)

func _on_floating_text_requested(text: String, world_pos: Vector2, color: Color) -> void:
	# Надписи, появившиеся в одном месте почти одновременно, встают стопкой
	var stack: int = 0
	for other in texts:
		if other["World_Pos"].distance_to(world_pos) < 16.0 and other["Time"] < 0.5:
			stack = maxi(stack, other["Stack"] + 1)

	var label: Label = Label.new()
	label.text = text
	label.label_settings = LABEL_SETTINGS
	label.modulate = color
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	add_child(label)
	texts.append({Label = label, World_Pos = world_pos, Time = 0.0, Stack = stack})

func _process(delta: float) -> void:
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	for text in texts.duplicate():
		var label: Label = text["Label"]
		text["Time"] += delta
		if text["Time"] >= LIFETIME:
			texts.erase(text)
			label.queue_free()
			continue
		var rise: float = 40.0 + text["Stack"] * STACK_STEP + text["Time"] * RISE_SPEED
		var screen_pos: Vector2 = canvas_transform * text["World_Pos"]
		label.position = (screen_pos - Vector2(label.size.x / 2.0, rise)).round()
		label.modulate.a = clampf((LIFETIME - text["Time"]) / 0.4, 0.0, 1.0)
		label.visible = true
