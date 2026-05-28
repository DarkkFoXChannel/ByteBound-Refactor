extends Control

@onready var craft_button: Button = get_node("%CraftButton")

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	visible = false
	craft_button.pressed.connect(_on_craftbutton_pressed)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	pass

func _input(event: InputEvent) -> void:
	if event is InputEvent and Input.is_action_just_pressed("crafting_menu"):
		visible = !visible

func _on_craftbutton_pressed():
	pass


# Кнопка нажалась - предмет добавился в инвентарь
# Имя предмета берётся из Name (В правом контейнере)
# Количество предмета берётся из CraftAmountField
# Тип предмета (Equipment, Material) будет дублироваться в разделе описания предмета