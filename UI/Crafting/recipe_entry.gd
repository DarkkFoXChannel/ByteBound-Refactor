extends PanelContainer

signal selected(recipe: String)

@onready var button: Button = get_node("Button")
@onready var icon: TextureRect = get_node("MarginContainer/CraftingItem/Icon")
@onready var recipe_name_label: Label = get_node("MarginContainer/CraftingItem/RecipeName")

var recipe: String = ""

func setup(new_recipe: String, group: ButtonGroup) -> void:
	recipe = new_recipe
	button.button_group = group
	icon.texture = Database.get_recipe_icon(recipe)
	recipe_name_label.text = Database.get_recipe_name(recipe)
	button.pressed.connect(func() -> void: selected.emit(recipe))

func set_selected(is_selected: bool) -> void:
	button.set_pressed_no_signal(is_selected)

# Рецепт закодирован в шаблон сети — название голубое
func set_encoded(is_encoded: bool) -> void:
	recipe_name_label.self_modulate = Color(0.55, 0.95, 1.0) if is_encoded else Color.WHITE

# Не хватает ресурсов — рецепт бледнее
func set_craftable(is_craftable: bool) -> void:
	var alpha: float = 1.0 if is_craftable else 0.45
	recipe_name_label.modulate.a = alpha
	icon.modulate.a = alpha
