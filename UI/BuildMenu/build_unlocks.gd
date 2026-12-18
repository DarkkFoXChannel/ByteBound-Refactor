extends Control

const LIMIT := 4
const PITCH := 38.0
const FADE := 0.22
const LIFETIME := 3.6
const INTERVAL := 0.38
const SLIDE := 0.14
const ACCENT := Color("62d4d0")

var pending: Array[String] = []
var delay := 0.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_LEFT)
	position = Vector2(UiStyle.HUD_CORNER.x, get_parent_control().size.y - 68)
	EventBus.stage_unlocked.connect(_enqueue)

func _enqueue(stage: String) -> void:
	for item: String in Database.items:
		var data: Dictionary = Database.items[item]
		if data.get("Stage", "") == stage and data.has("Category") and Database.is_item_open(item):
			pending.append(item)

func _process(delta: float) -> void:
	# Родитель скрывается за картой и окнами. Срок показа считаем только на экране.
	if not is_visible_in_tree() or GameManager.is_modal_ui_open():
		return
	delay -= delta
	if not pending.is_empty() and get_child_count() < LIMIT and delay <= 0:
		_make_row(pending.pop_front())
		delay = INTERVAL
	for row: Panel in get_children():
		var age: float = row.get_meta("age") + delta
		row.set_meta("age", age)
		row.modulate.a = clampf(minf(age, LIFETIME - age) / FADE, 0, 1)
		row.position.x = -12 * (1 - row.modulate.a)
		row.position.y = move_toward(row.position.y, -PITCH * (get_child_count() - row.get_index()), delta * PITCH / SLIDE)
		if age >= LIFETIME:
			row.queue_free()

func _make_row(item: String) -> void:
	var row := Panel.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.set_meta("age", -SLIDE if get_child_count() > 0 else 0.0)
	row.set_meta("item", item)
	row.position.y = -PITCH
	row.add_theme_stylebox_override("panel", UiStyle.floating_style(UiStyle.NAVY_1, 0.97, ACCENT))
	add_child(row)
	UiStyle.make_icon(row, item, Rect2(6, 5, 24, 24))
	var prefix: String = GameManager.settings.menu_text("Открыто", "Unlocked")
	var label := UiStyle.make_label(row, prefix, Vector2(37, 8), ACCENT)
	var split := 44 + label.get_minimum_size().x
	UiStyle.make_divider(row, Rect2(split, 8, 1, 18))
	var title := UiStyle.make_label(row, UiStyle.item_title(item), Vector2(split + 8, 8))
	row.size = Vector2(title.position.x + title.get_minimum_size().x + 10, 34)
