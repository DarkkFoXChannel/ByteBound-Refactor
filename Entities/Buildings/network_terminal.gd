class_name NetworkTerminal
extends Building

# Окно ко всему складу сети. Для окна хранилища выглядит как ящик:
# get_items, get_free_space, add, remove, get_limits_text

@onready var sprite: Sprite2D = get_node("Sprite2D")

func _process(_delta: float) -> void:
	# Кадр 0 — экран погас, 1 и 2 — мигающий курсор
	sprite.frame = 1 + int(Time.get_ticks_msec() / 500.0) % 2 if is_data_online() else 0

func interact() -> void:
	EventBus.storage_opened.emit(self)

func get_items() -> Dictionary:
	return data_network.get_items() if data_network else {}

func get_free_space(item: String) -> int:
	return data_network.get_free_space(item) if data_network else 0

func add(item: String, amount: int) -> void:
	data_network.put(item, amount)

func remove(item: String, amount: int) -> void:
	data_network.take(item, amount)

func get_limits_text() -> String:
	return data_network.get_summary() if data_network else "Data: not connected"

func get_info() -> String:
	return item_name + "\n" + get_limits_text()
