extends Control

const RECIPE_ENTRY: PackedScene = preload("res://UI/Crafting/recipe_entry.tscn")
const INGREDIENT_DETAIL: PackedScene = preload("res://UI/Crafting/ingredient_detail.tscn")
const UPGRADES_PANEL: PackedScene = preload("res://UI/Crafting/upgrades_panel.tscn")
const NAV_BUTTON_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Increase&Decrease_Block.png")
const NAV_LABEL_SETTINGS: LabelSettings = preload("res://UI/Theme/text.tres")
const HAND_STATION: String = "Hand"
const AUTO_OFF_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_UI_Block.png")
const AUTO_ON_TEXTURE: Texture2D = preload("res://UI/Crafting/UI_Craftmenu_Craft_Block.png")

@onready var station_name_label: Label = get_node("%StationName")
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

# Машина, чьё меню открыто. null — ручной крафт
var machine: Machine = null
var selected_recipe: String = ""
var entries: Dictionary[String, Control] = {}
var is_refresh_queued: bool = false
# Сырьё — только из кармана: окно крафта склада сети не касается
var logic: CraftingLogic = CraftingLogic.new()
# Окно улучшений справа от меню машины
var upgrades_panel: Control = null
var default_empty_text: String = ""
# Проваливание по ингредиентам: откуда пришли ({Recipe, Item, Info}), какой предмет смотрим,
# его рецепты-варианты и страница предмета без рецепта (сырьё или «???»)
var history: Array[Dictionary] = []
var current_item: String = ""
var variant_recipes: Array[String] = []
var variant_index: int = 0
var info_item: String = ""
var nav_bar: HBoxContainer = null
var nav_back: Control = null
var nav_path: Label = null
var variant_box: HBoxContainer = null
var variant_label: Label = null

func _ready() -> void:
	visible = false
	GameManager.crafting_menu = self
	craft_button.pressed.connect(_on_craftbutton_pressed)
	decrease_button.pressed.connect(_on_amount_button_pressed.bind(-1))
	increase_button.pressed.connect(_on_amount_button_pressed.bind(1))
	collect_button.pressed.connect(_on_collect_button_pressed)
	auto_button.pressed.connect(_on_auto_button_pressed)
	amount_field.value_changed.connect(_on_amount_changed)
	for button in [decrease_button, increase_button, craft_button, collect_button, auto_button]:
		button.mouse_entered.connect(_on_button_hovered.bind(button, true))
		button.mouse_exited.connect(_on_button_hovered.bind(button, false))
	EventBus.inventory_changed.connect(_queue_refresh)
	# Строка сети и кнопка Encode / Order остались в сцене со времён автокрафта
	get_node("%LinkLabel").visible = false
	get_node("%OrderButtonBackground").visible = false
	upgrades_panel = UPGRADES_PANEL.instantiate()
	add_child(upgrades_panel)
	default_empty_text = empty_label.text
	_build_nav_bar()

	# В сцене лежат примеры для редактора, в игре список собирается из Database
	_clear_children(recipe_list)
	_clear_children(ingredients_list)

# C открывает книгу рецептов (UI/RecipeBook), это окно — для машин по F
func _input(event: InputEvent) -> void:
	if GameManager.is_typing():
		return
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if not visible or machine == null:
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
	GameManager.network_panel.close()
	GameManager.robot_arm_panel.close()
	GameManager.disk_workbench_panel.close()
	station_name_label.text = machine.item_name if machine else "Crafting"
	machine_status.visible = machine != null
	auto_button_background.visible = machine != null
	craft_label.text = "Load" if machine else "Craft"
	# У бура рецептов нет: меню только ради состояния и улучшений
	empty_label.text = "Works on its own" if machine and machine.station == "" else default_empty_text
	_reset_navigation()
	logic.machine = machine
	_build_recipe_list()
	upgrades_panel.open(machine)
	_process(0.0)

func close() -> void:
	visible = false
	machine = null
	upgrades_panel.close()

# Сам крафт и доступность — CraftingLogic (им же пользуется книга рецептов)
func _get_available(item: String) -> int:
	return logic.get_available(item)

func get_station() -> String:
	return machine.station if machine else HAND_STATION

# Рецепты станции, у которых все ингредиенты уже встречались игроку
func get_visible_recipes() -> Array[String]:
	var recipes: Array[String] = []
	var discovered: Dictionary = GameManager.player.inventory.discovered_items
	for recipe in Database.craftings:
		if Database.craftings[recipe]["Station"] != get_station():
			continue
		# Постройки с вкладкой в меню построек покупаются там, руками их не крафтят
		if machine == null and Database.items.get(Database.get_recipe_result(recipe), {}).has("Category"):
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
		entry.selected.connect(_on_entry_selected)
		entries[recipe] = entry
	empty_label.visible = entries.is_empty()

	if not entries.has(selected_recipe):
		_reset_navigation()
		selected_recipe = "" if entries.is_empty() else entries.keys()[0]
	_select_recipe(selected_recipe, false)

# Рецепт выбран в списке — путь проваливания начинается заново
func _on_entry_selected(recipe: String) -> void:
	_reset_navigation()
	_select_recipe(recipe)

func _select_recipe(recipe: String, reset_amount: bool = true) -> void:
	selected_recipe = recipe
	info_item = ""
	recipe_container.visible = recipe != ""
	if recipe == "":
		return
	_set_recipe_sections_visible(true)
	icon.self_modulate = Color.WHITE
	_update_nav()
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
	for recipe in entries:
		entries[recipe].set_craftable(logic.is_craftable(recipe))
	if selected_recipe == "":
		return

	var ingredients: Dictionary = Database.craftings[selected_recipe]["Ingredients"]
	var amount: int = int(amount_field.value)
	_clear_children(ingredients_list)
	for item in ingredients:
		var detail: Control = INGREDIENT_DETAIL.instantiate()
		ingredients_list.add_child(detail)
		detail.set_ingredient(item, _get_available(item), ingredients[item] * amount, _is_known(item))
		detail.pressed.connect(_open_ingredient)

	_update_auto_button()
	var block_reason: String = _get_block_reason(selected_recipe, amount)
	craft_hint.text = block_reason
	craft_hint.modulate = GameManager.TEXT_BAD
	craft_button.disabled = block_reason != ""
	craft_button_background.modulate = Color(1, 1, 1, 0.4) if craft_button.disabled else Color.WHITE

# Почему нельзя скрафтить amount раз ("" — можно)
func _get_block_reason(recipe: String, amount: int) -> String:
	return logic.get_block_reason(recipe, amount)

func _on_craftbutton_pressed() -> void:
	var amount: int = int(amount_field.value)
	if selected_recipe == "" or _get_block_reason(selected_recipe, amount) != "":
		return
	logic.craft(selected_recipe, amount)
	amount_field.value = 1
	_refresh()

# Shift — по 10, Ctrl — сразу максимум / минимум
func _on_amount_button_pressed(direction: int) -> void:
	if selected_recipe == "":
		return
	if Input.is_key_pressed(KEY_CTRL):
		amount_field.value = maxi(logic.get_max_amount(selected_recipe), 1) if direction > 0 else 1
	else:
		amount_field.value += direction * (10 if Input.is_key_pressed(KEY_SHIFT) else 1)

func _on_amount_changed(_value: float) -> void:
	_refresh()

# Авторецепт: машина держит рецепт и делает его из сырья, которое приносят руки
func _on_auto_button_pressed() -> void:
	if machine == null or selected_recipe == "":
		return
	machine.auto_recipe = "" if machine.auto_recipe == selected_recipe else selected_recipe
	_update_auto_button()

func _update_auto_button() -> void:
	# Авторецепт — только из рецептов этой машины
	auto_button_background.visible = machine != null and Database.craftings[selected_recipe]["Station"] == get_station()
	if machine == null:
		return
	var is_auto: bool = machine.auto_recipe == selected_recipe
	auto_button_background.texture = AUTO_ON_TEXTURE if is_auto else AUTO_OFF_TEXTURE
	auto_label.text = "Auto ON" if is_auto else "Auto"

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

# ---------- проваливание по ингредиентам ----------

func _build_nav_bar() -> void:
	nav_bar = HBoxContainer.new()
	nav_bar.add_theme_constant_override("separation", 6)
	recipe_container.add_child(nav_bar)
	recipe_container.move_child(nav_bar, 0)
	nav_back = _make_nav_button("< Back", Vector2(72, 24), _go_back)
	nav_bar.add_child(nav_back)
	nav_path = Label.new()
	nav_path.label_settings = NAV_LABEL_SETTINGS
	nav_path.modulate = Color(0.75, 0.75, 0.8)
	nav_path.clip_text = true
	nav_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_path.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nav_bar.add_child(nav_path)
	variant_box = HBoxContainer.new()
	variant_box.add_theme_constant_override("separation", 4)
	variant_box.add_child(_make_nav_button("<", Vector2(24, 24), _switch_variant.bind(-1)))
	variant_label = Label.new()
	variant_label.label_settings = NAV_LABEL_SETTINGS
	variant_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	variant_box.add_child(variant_label)
	variant_box.add_child(_make_nav_button(">", Vector2(24, 24), _switch_variant.bind(1)))
	nav_bar.add_child(variant_box)
	nav_bar.visible = false

func _make_nav_button(text: String, min_size: Vector2, action: Callable) -> NinePatchRect:
	var background: NinePatchRect = NinePatchRect.new()
	background.texture = NAV_BUTTON_TEXTURE
	background.patch_margin_left = 4
	background.patch_margin_top = 4
	background.patch_margin_right = 4
	background.patch_margin_bottom = 4
	background.custom_minimum_size = min_size
	background.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label: Label = Label.new()
	label.text = text
	label.label_settings = NAV_LABEL_SETTINGS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_top = -3
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(label)
	var button: Button = Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(action)
	button.mouse_entered.connect(_on_button_hovered.bind(button, true))
	button.mouse_exited.connect(_on_button_hovered.bind(button, false))
	background.add_child(button)
	return background

func _reset_navigation() -> void:
	history.clear()
	current_item = ""
	variant_recipes.clear()
	info_item = ""

func _is_known(item: String) -> bool:
	return GameManager.player.inventory.discovered_items.has(item)

# Щелчок по ингредиенту: запоминаем, откуда пришли, и открываем его рецепт
func _open_ingredient(item: String) -> void:
	history.append({Recipe = selected_recipe, Item = current_item, Info = info_item})
	_show_item(item)

func _show_item(item: String, recipe: String = "") -> void:
	current_item = item
	variant_recipes = _get_recipes_for(item)
	if not _is_known(item) or variant_recipes.is_empty():
		_show_item_page(item)
		return
	variant_index = maxi(variant_recipes.find(recipe), 0)
	_select_recipe(variant_recipes[variant_index])

func _go_back() -> void:
	if history.is_empty():
		return
	var view: Dictionary = history.pop_back()
	if view["Info"] != "":
		current_item = view["Item"]
		_show_item_page(view["Info"])
	elif view["Item"] != "":
		_show_item(view["Item"], view["Recipe"])
	else:
		current_item = ""
		variant_recipes.clear()
		_select_recipe(view["Recipe"])

func _switch_variant(step: int) -> void:
	if variant_recipes.size() < 2:
		return
	variant_index = wrapi(variant_index + step, 0, variant_recipes.size())
	_select_recipe(variant_recipes[variant_index])

# Рецепты предмета: сначала рецепты этой машины, потом остальные
func _get_recipes_for(item: String) -> Array[String]:
	var recipes: Array[String] = []
	for recipe in Database.craftings:
		if Database.get_recipe_result(recipe) == item:
			recipes.append(recipe)
	var rank: Callable = func(recipe: String) -> int:
		return 0 if Database.craftings[recipe]["Station"] == get_station() else 1
	recipes.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b))
	return recipes

# Предмет без рецепта (сырьё) или ещё не изученный: только описание и откуда его взять
func _show_item_page(item: String) -> void:
	selected_recipe = ""
	info_item = item
	variant_recipes.clear()
	recipe_container.visible = true
	_set_recipe_sections_visible(false)
	for entry_recipe in entries:
		entries[entry_recipe].set_selected(false)
	var is_known: bool = _is_known(item)
	name_label.text = item if is_known else "???"
	icon.texture = Database.get_item_icon(item)
	icon.self_modulate = Color.WHITE if is_known else Color(0, 0, 0, 0.85)
	description_label.text = _get_source_text(item) if is_known else "Not discovered yet"
	stats_label.visible = false
	_update_nav()

func _get_source_text(item: String) -> String:
	var sources: PackedStringArray = []
	for object in Database.objects:
		var object_data: Dictionary = Database.objects[object]
		if object_data["Drop"] == item or object_data.get("Bonus_Drop", "") == item:
			sources.append(object + (" (or a drill on its deposit)" if Database.get_boulder_deposit(object) != "" else ""))
	var text: String = Database.items[item].get("Description", "")
	if sources.is_empty():
		return text + "\nNo recipe yet"
	return text + "\nRaw material: break " + ", ".join(sources)

func _set_recipe_sections_visible(is_shown: bool) -> void:
	for section in ["HSeparator", "Ingredients", "HSeparator2", "Craft"]:
		(recipe_container.get_node(section) as Control).visible = is_shown

# Путь сверху — откуда пришли («Motor > Iron Gear»; текущее и так в заголовке),
# кнопка назад и стрелки вариантов
func _update_nav() -> void:
	nav_bar.visible = not history.is_empty() or variant_recipes.size() > 1
	nav_back.visible = not history.is_empty()
	var names: PackedStringArray = []
	for view in history:
		names.append(_get_view_name(view))
	if names.size() > 2:
		names = PackedStringArray(["..."]) + names.slice(names.size() - 2)
	nav_path.text = " > ".join(names)
	variant_box.visible = variant_recipes.size() > 1
	variant_label.text = "%d/%d" % [variant_index + 1, variant_recipes.size()]

func _get_view_name(view: Dictionary) -> String:
	if view["Info"] != "":
		return view["Info"] if _is_known(view["Info"]) else "???"
	return Database.get_recipe_name(view["Recipe"])
