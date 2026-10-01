extends Control

const RECIPE_ENTRY: PackedScene = preload("res://UI/Crafting/recipe_entry.tscn")
const INGREDIENT_DETAIL: PackedScene = preload("res://UI/Crafting/ingredient_detail.tscn")
const UPGRADES_PANEL: PackedScene = preload("res://UI/Crafting/upgrades_panel.tscn")
const HAND_STATION: String = "Hand"
const AUTO_OFF_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_UI_Block.png")
const AUTO_ON_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Craft_Block.png")
# Склад сети меняют машины, поэтому при связи с сетью меню обновляется само
const NETWORK_REFRESH_TIME: float = 0.5
# Сколько секунд держится сообщение про шаблон или заказ
const ORDER_MESSAGE_TIME: float = 3.0

@onready var station_name_label: Label = get_node("%StationName")
@onready var link_label: Label = get_node("%LinkLabel")
@onready var machine_status: VBoxContainer = get_node("%MachineStatus")
@onready var status_label: Label = get_node("%StatusLabel")
@onready var progress_bar: ProgressBar = get_node("%ProgressBar")
@onready var collect_button: Button = get_node("%CollectButton")
@onready var collect_button_background: NinePatchRect = get_node("%CollectButtonBackground")
@onready var recipe_list: VBoxContainer = get_node("%CraftingItemsList")
@onready var empty_label: Label = get_node("%EmptyLabel")

@onready var recipe_container: VBoxContainer = get_node("%CraftingItemContainer")
@onready var name_label: Label = get_node("%Name")
@onready var icon: TextureRect = get_node("%Icon")
@onready var description_label: Label = get_node("%Description")
@onready var stats_label: Label = get_node("%Stats")
@onready var ingredients_list: GridContainer = get_node("%IngredientsList")
@onready var craft_hint: Label = get_node("%CraftHint")
@onready var amount_field: SpinBox = get_node("%CraftAmountField")
@onready var decrease_button: Button = get_node("%DecreaseButton")
@onready var increase_button: Button = get_node("%IncreaseButton")
@onready var craft_button: Button = get_node("%CraftButton")
@onready var craft_button_background: NinePatchRect = get_node("%CraftButtonBackground")
@onready var craft_label: Label = get_node("%CraftLabel")
@onready var auto_button: Button = get_node("%AutoButton")
@onready var auto_button_background: NinePatchRect = get_node("%AutoButtonBackground")
@onready var auto_label: Label = get_node("%AutoLabel")
@onready var order_button: Button = get_node("%OrderButton")
@onready var order_button_background: NinePatchRect = get_node("%OrderButtonBackground")
@onready var order_label: Label = get_node("%OrderLabel")

# Машина, чьё меню открыто. null — ручной крафт
var machine: Machine = null
var selected_recipe: String = ""
var entries: Dictionary[String, Control] = {}
var is_refresh_queued: bool = false
# Сеть, из которой крафт тоже берёт ингредиенты (Network Link или терминал рядом)
var network: DataNetwork = null
var network_refresh_timer: float = 0.0
var order_message: String = ""
var order_message_color: Color = Color.WHITE
var order_message_end: int = 0
# Окно улучшений справа от меню машины
var upgrades_panel: Control = null
var default_empty_text: String = ""

func _ready() -> void:
	visible = false
	GameManager.crafting_menu = self
	craft_button.pressed.connect(_on_craftbutton_pressed)
	decrease_button.pressed.connect(_on_amount_button_pressed.bind(-1))
	increase_button.pressed.connect(_on_amount_button_pressed.bind(1))
	collect_button.pressed.connect(_on_collect_button_pressed)
	auto_button.pressed.connect(_on_auto_button_pressed)
	order_button.pressed.connect(_on_order_button_pressed)
	amount_field.value_changed.connect(_on_amount_changed)
	for button in [decrease_button, increase_button, craft_button, collect_button, auto_button, order_button]:
		button.mouse_entered.connect(_on_button_hovered.bind(button, true))
		button.mouse_exited.connect(_on_button_hovered.bind(button, false))
	EventBus.inventory_changed.connect(_queue_refresh)
	EventBus.station_opened.connect(open)
	upgrades_panel = UPGRADES_PANEL.instantiate()
	add_child(upgrades_panel)
	default_empty_text = empty_label.text

	# В сцене лежат примеры для редактора, в игре список собирается из Database
	_clear_children(recipe_list)
	_clear_children(ingredients_list)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("crafting_menu"):
		if visible:
			close()
		else:
			open(null)
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	network_refresh_timer += delta
	if network_refresh_timer >= NETWORK_REFRESH_TIME:
		network_refresh_timer = 0.0
		var had_network: bool = network != null
		_update_network()
		if network or had_network:
			_refresh_after_inventory_change()
	if machine == null:
		return
	if not is_instance_valid(machine) or machine.is_queued_for_deletion() or not GameManager.is_in_reach(machine.global_position):
		close()
		return
	status_label.text = machine.get_status_text()
	progress_bar.value = machine.get_progress_ratio()
	collect_button.disabled = machine.output.is_empty()
	collect_button_background.modulate = Color(1, 1, 1, 0.4) if collect_button.disabled else Color.WHITE

func open(new_machine: Machine) -> void:
	machine = new_machine
	visible = true
	GameManager.storage_panel.close()
	GameManager.beacon_panel.close()
	GameManager.list_panel.close()
	station_name_label.text = machine.item_name if machine else "Crafting"
	machine_status.visible = machine != null
	auto_button_background.visible = machine != null
	craft_label.text = "Load" if machine else "Craft"
	# У бура рецептов нет: меню только ради состояния и улучшений
	empty_label.text = "Works on its own" if machine and machine.station == "" else default_empty_text
	_update_network()
	_build_recipe_list()
	upgrades_panel.open(machine)
	_process(0.0)

func close() -> void:
	visible = false
	machine = null
	upgrades_panel.close()

# В меню машины из сети — её собственная сеть, иначе беспроводная или терминала рядом
func _update_network() -> void:
	if machine and machine.is_data_online():
		network = machine.data_network
	else:
		network = GameManager.buildings.get_crafting_network()
	link_label.visible = network != null
	if network:
		link_label.text = "Network: %d items" % network.get_total_amount()

# Сколько предмета доступно: инвентарь плюс склад сети
func _get_available(item: String) -> int:
	var amount: int = GameManager.player.inventory.get_amount(item)
	if network:
		amount += network.get_amount(item)
	return amount

func _has_available(ingredients: Dictionary, amount: int) -> bool:
	for item in ingredients:
		if _get_available(item) < ingredients[item] * amount:
			return false
	return true

# Сначала берём из сети, остальное — из инвентаря. Возвращает долю инвентаря
func _get_inventory_part(ingredients: Dictionary, amount: int) -> Dictionary:
	var part: Dictionary = {}
	for item in ingredients:
		var need: int = ingredients[item] * amount
		var from_network: int = mini(need, network.get_amount(item)) if network else 0
		if need > from_network:
			part[item] = need - from_network
	return part

func get_station() -> String:
	return machine.station if machine else HAND_STATION

# Рецепты станции, у которых все ингредиенты уже встречались игроку
func get_visible_recipes() -> Array[String]:
	var recipes: Array[String] = []
	var discovered: Dictionary = GameManager.player.inventory.discovered_items
	for recipe in Database.craftings:
		if Database.craftings[recipe]["Station"] != get_station():
			continue
		# Экипировку делают только руками, не ассемблер
		if machine and _is_equipment_recipe(recipe):
			continue
		var is_discovered: bool = true
		for item in Database.craftings[recipe]["Ingredients"]:
			if not discovered.has(item):
				is_discovered = false
		if is_discovered:
			recipes.append(recipe)
	return recipes

func _build_recipe_list() -> void:
	_clear_children(recipe_list)
	entries.clear()
	var group: ButtonGroup = ButtonGroup.new()
	for recipe in get_visible_recipes():
		var entry: Control = RECIPE_ENTRY.instantiate()
		recipe_list.add_child(entry)
		entry.setup(recipe, group)
		entry.selected.connect(_select_recipe)
		entries[recipe] = entry
	empty_label.visible = entries.is_empty()

	if not entries.has(selected_recipe):
		selected_recipe = "" if entries.is_empty() else entries.keys()[0]
	_select_recipe(selected_recipe, false)

func _select_recipe(recipe: String, reset_amount: bool = true) -> void:
	selected_recipe = recipe
	recipe_container.visible = recipe != ""
	if recipe == "":
		return
	for entry_recipe in entries:
		entries[entry_recipe].set_selected(entry_recipe == recipe)
	if reset_amount:
		amount_field.value = 1

	var result: String = Database.get_recipe_result(recipe)
	var described_item: String = result if result != "" else Database.craftings[recipe]["Ingredients"].keys()[0]
	name_label.text = Database.get_recipe_title(recipe)
	icon.texture = Database.get_recipe_icon(recipe)
	description_label.text = Database.items[described_item].get("Description", "")
	stats_label.text = _get_stats_text(recipe)
	stats_label.visible = stats_label.text != ""
	_refresh()

func _get_stats_text(recipe: String) -> String:
	var recipe_data: Dictionary = Database.craftings[recipe]
	if recipe_data.has("Power"):
		return "%d W for %s s" % [recipe_data["Power"], String.num(recipe_data["Time"])]
	if recipe_data.get("Time", 0.0) > 0.0:
		return "Time: %s s" % String.num(recipe_data["Time"])
	return ""

func _queue_refresh() -> void:
	if visible and not is_refresh_queued:
		is_refresh_queued = true
		_refresh_after_inventory_change.call_deferred()

func _refresh_after_inventory_change() -> void:
	is_refresh_queued = false
	if not visible:
		return
	# Открылись новые рецепты — пересобрать список
	var visible_recipes: Array[String] = get_visible_recipes()
	var is_list_outdated: bool = visible_recipes.size() != entries.size()
	for recipe in visible_recipes:
		if not entries.has(recipe):
			is_list_outdated = true
	if is_list_outdated:
		_build_recipe_list()
	else:
		_refresh()

# Ингредиенты, доступность и кнопка крафта под текущее количество
func _refresh() -> void:
	var patterns: Array[String] = []
	if network:
		patterns = network.get_patterns()
	for recipe in entries:
		entries[recipe].set_craftable(_get_block_reason(recipe, 1) == "")
		entries[recipe].set_encoded(patterns.has(recipe))
	if selected_recipe == "":
		return

	var ingredients: Dictionary = Database.craftings[selected_recipe]["Ingredients"]
	var amount: int = int(amount_field.value)
	_clear_children(ingredients_list)
	for item in ingredients:
		var detail: Control = INGREDIENT_DETAIL.instantiate()
		ingredients_list.add_child(detail)
		detail.set_ingredient(item, _get_available(item), ingredients[item] * amount)

	_update_auto_button()
	_update_order_button(patterns)
	var block_reason: String = _get_block_reason(selected_recipe, amount)
	if Time.get_ticks_msec() < order_message_end:
		craft_hint.text = order_message
		craft_hint.modulate = order_message_color
	else:
		craft_hint.text = block_reason
		craft_hint.modulate = GameManager.TEXT_BAD
	craft_button.disabled = block_reason != ""
	craft_button_background.modulate = Color(1, 1, 1, 0.4) if craft_button.disabled else Color.WHITE

# Почему нельзя скрафтить amount раз ("" — можно)
func _get_block_reason(recipe: String, amount: int) -> String:
	var inventory: Node = GameManager.player.inventory
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	var result: String = Database.get_recipe_result(recipe)
	var is_equipment: bool = result != "" and Database.items[result]["Type"] == "Equipment"

	if is_equipment and GameManager.player.equipment.is_equipped(result):
		return "Already equipped"
	if is_equipment and amount > 1:
		return "Only one"
	if not _has_available(ingredients, amount):
		return "Not enough resources"
	# В машину ингредиенты просто уходят, а при ручном крафте результат должен влезть
	# в инвентарь, а если он полон — в склад сети
	if machine == null and not is_equipment:
		var result_amount: int = Database.get_recipe_amount(recipe) * amount
		if not inventory.can_exchange(_get_inventory_part(ingredients, amount), {result: result_amount}):
			if network == null or network.get_free_space(result) < result_amount:
				return "Inventory full"
	return ""

func _get_max_amount(recipe: String) -> int:
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	var max_amount: int = 999
	for item in ingredients:
		max_amount = mini(max_amount, floori(float(_get_available(item)) / ingredients[item]))
	return max_amount

func _on_craftbutton_pressed() -> void:
	var amount: int = int(amount_field.value)
	if selected_recipe == "" or _get_block_reason(selected_recipe, amount) != "":
		return

	var ingredients: Dictionary = Database.craftings[selected_recipe]["Ingredients"]
	var inventory_part: Dictionary = _get_inventory_part(ingredients, amount)
	for item in ingredients:
		var from_inventory: int = inventory_part.get(item, 0)
		var from_network: int = ingredients[item] * amount - from_inventory
		if from_network > 0:
			network.take(item, from_network)
		if from_inventory > 0:
			EventBus.remove_item_from_inventory.emit(item, from_inventory)

	var player_pos: Vector2 = GameManager.player.global_position
	if machine:
		machine.enqueue(selected_recipe, amount)
		GameManager.show_text("Loaded x%d" % amount, machine.global_position)
	else:
		var result: String = Database.get_recipe_result(selected_recipe)
		var result_amount: int = Database.get_recipe_amount(selected_recipe) * amount
		if Database.items[result]["Type"] == "Equipment":
			GameManager.player.equipment.equip(result)
			GameManager.show_text("Equipped %s" % result, player_pos, GameManager.TEXT_GOOD)
		elif GameManager.player.inventory.get_free_space(result) >= result_amount:
			EventBus.add_item_to_inventory.emit(result, result_amount)
			GameManager.show_text("+%d %s" % [result_amount, result], player_pos, GameManager.TEXT_GOOD)
		else:
			network.put(result, result_amount)
			GameManager.show_text("+%d %s to network" % [result_amount, result], player_pos, GameManager.TEXT_GOOD)
		EventBus.item_crafted.emit(result, result_amount)

	amount_field.value = 1
	_refresh()

# Shift — по 10, Ctrl — сразу максимум / минимум
func _on_amount_button_pressed(direction: int) -> void:
	if selected_recipe == "":
		return
	if Input.is_key_pressed(KEY_CTRL):
		amount_field.value = maxi(_get_max_amount(selected_recipe), 1) if direction > 0 else 1
	else:
		amount_field.value += direction * (10 if Input.is_key_pressed(KEY_SHIFT) else 1)

func _on_amount_changed(_value: float) -> void:
	_refresh()

# Авторецепт: машина в сети данных сама берёт сырьё для него из хранилищ
func _on_auto_button_pressed() -> void:
	if machine == null or selected_recipe == "":
		return
	machine.auto_recipe = "" if machine.auto_recipe == selected_recipe else selected_recipe
	_update_auto_button()

func _update_auto_button() -> void:
	if machine == null:
		return
	var is_auto: bool = machine.auto_recipe == selected_recipe
	auto_button_background.texture = AUTO_ON_TEXTURE if is_auto else AUTO_OFF_TEXTURE
	auto_label.text = "Auto ON" if is_auto else "Auto"

# ---------- автокрафт ----------

func _is_equipment_recipe(recipe: String) -> bool:
	var result: String = Database.get_recipe_result(recipe)
	return result != "" and Database.items[result]["Type"] == "Equipment"

func _can_autocraft(recipe: String) -> bool:
	return network != null and Database.get_recipe_result(recipe) != "" and not _is_equipment_recipe(recipe)

# Encode — записать рецепт в шаблон, Order — заказать сети уже закодированный
func _update_order_button(patterns: Array[String]) -> void:
	order_button_background.visible = _can_autocraft(selected_recipe)
	order_label.text = "Order" if patterns.has(selected_recipe) else "Encode"

func _on_order_button_pressed() -> void:
	if selected_recipe == "" or not _can_autocraft(selected_recipe):
		return
	if network.has_pattern(selected_recipe):
		_order(selected_recipe, int(amount_field.value))
	else:
		_encode(selected_recipe)
	_refresh()

func _encode(recipe: String) -> void:
	var inventory: Node = GameManager.player.inventory
	if network.get_amount("Blank Pattern") <= 0 and inventory.get_amount("Blank Pattern") <= 0:
		_show_order_message("Needs a Blank Pattern", GameManager.TEXT_BAD)
		return
	if not network.add_pattern(recipe):
		_show_order_message("No free slot: build a Pattern Provider", GameManager.TEXT_BAD)
		return
	if network.take("Blank Pattern", 1) == 0:
		EventBus.remove_item_from_inventory.emit("Blank Pattern", 1)
	_show_order_message("Pattern encoded", GameManager.TEXT_GOOD)

func _order(recipe: String, crafts: int) -> void:
	var plan: Dictionary = network.plan_order(recipe, crafts)
	var missing: Dictionary = plan["Missing"]
	if not missing.is_empty():
		var parts: PackedStringArray = []
		for item in missing.keys().slice(0, 2):
			parts.append("%d %s" % [missing[item], item])
		_show_order_message("Missing: " + ", ".join(parts) + (" ..." if missing.size() > 2 else ""), GameManager.TEXT_BAD)
		return
	if not plan["Missing_Stations"].is_empty():
		var station: String = plan["Missing_Stations"][0]
		_show_order_message("No %s in network" % ("Assembler" if station == HAND_STATION else station), GameManager.TEXT_BAD)
		return
	var cpu: CraftingCpu = network.get_free_cpu()
	if cpu == null:
		_show_order_message("No free Crafting CPU", GameManager.TEXT_BAD)
		return
	cpu.start_order(recipe, crafts, plan)
	_show_order_message("Ordered %d %s" % [cpu.get_order_amount(), cpu.get_order_result()], GameManager.TEXT_GOOD)

func _show_order_message(text: String, color: Color) -> void:
	order_message = text
	order_message_color = color
	order_message_end = Time.get_ticks_msec() + roundi(ORDER_MESSAGE_TIME * 1000.0)

func _on_collect_button_pressed() -> void:
	if machine:
		machine.collect_output()

func _on_button_hovered(button: Button, is_hovered: bool) -> void:
	# Подсветка пиксельной подложки кнопки
	var background: CanvasItem = button.get_parent()
	background.self_modulate = Color(1.25, 1.25, 1.25) if is_hovered and not button.disabled else Color.WHITE

func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
