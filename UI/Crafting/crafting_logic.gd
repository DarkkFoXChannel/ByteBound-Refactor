class_name CraftingLogic
extends RefCounted

# Крафт без интерфейса: что доступно, почему нельзя, сам крафт. Сырьё — из входа машины (у её панели),
# потом из кармана; склад сети крафт не трогает, из сети берёт только игрок у терминала. Им пользуются
# окно машины (UI/StationWindow) и книга рецептов (UI/RecipeBook). Сообщения для
# игрока возвращаются парой [текст, цвет], пустой массив — сообщать нечего

const HAND_STATION: String = "Hand"
const NOT_ENOUGH: String = "Not enough resources"

# Для какой станции крафт: null — руками
var machine: Machine = null

func get_station() -> String:
	return machine.station if machine else HAND_STATION

# Как показывать станцию игроку: рецепты станции "Hand" делает ассемблер
static func get_station_name(station: String) -> String:
	return "Assembler" if station == HAND_STATION else station

# Сколько предмета есть для крафта: во входе машины (если крафт в машине) и в кармане
func get_available(item: String) -> int:
	return GameManager.player.inventory.get_amount(item) + (machine.get_stock(item) if machine else 0)

func has_available(ingredients: Dictionary, amount: int) -> bool:
	for item in ingredients:
		if get_available(item) < ingredients[item] * amount:
			return false
	return true

func is_equipment_recipe(recipe: String) -> bool:
	var result: String = Database.get_recipe_result(recipe)
	return result != "" and Database.items[result]["Type"] == "Equipment"

# Почему нельзя скрафтить amount раз ("" — можно)
func get_block_reason(recipe: String, amount: int) -> String:
	# Рецепт другой машины: смотреть можно, делать здесь — нет
	var recipe_station: String = Database.craftings[recipe]["Station"]
	if recipe_station != get_station():
		return "Made in %s" % get_station_name(recipe_station)
	var inventory: Node = GameManager.player.inventory
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	var result: String = Database.get_recipe_result(recipe)
	if Database.items.get(result, {}).get("Legacy_Network", false):
		return "Unavailable"
	var is_equipment: bool = is_equipment_recipe(recipe)

	if is_equipment and GameManager.player.equipment.is_equipped(result):
		return "Already equipped"
	if is_equipment and amount > 1:
		return "Only one"
	if not has_available(ingredients, amount):
		return NOT_ENOUGH
	# В машину ингредиенты просто уходят, а при ручном крафте результат должен влезть в карман
	if machine == null and not is_equipment:
		var needed: Dictionary = {}
		for item in ingredients:
			needed[item] = ingredients[item] * amount
		if not inventory.can_exchange(needed, {result: Database.get_recipe_amount(recipe) * amount}):
			return "Inventory full"
	return ""

func get_max_amount(recipe: String) -> int:
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	var max_amount: int = 999
	for item in ingredients:
		max_amount = mini(max_amount, floori(float(get_available(item)) / ingredients[item]))
	return max_amount

func is_craftable(recipe: String) -> bool:
	return get_block_reason(recipe, 1) == ""

# Скрафтить amount раз: руками — сразу, результат в карман. В машине — заказ на amount крафтов: чего
# не хватает во входе, докладывается туда из кармана, и сырьё лежит во входе, пока каждый крафт не закончится
func craft(recipe: String, amount: int) -> Array:
	if get_block_reason(recipe, amount) != "":
		return []
	var ingredients: Dictionary = Database.craftings[recipe]["Ingredients"]
	var player_pos: Vector2 = GameManager.player.global_position
	if machine:
		for item in ingredients:
			var missing: int = ingredients[item] * amount - machine.get_stock(item)
			if missing > 0:
				EventBus.remove_item_from_inventory.emit(item, machine.put_input(item, missing))
		machine.enqueue(recipe, amount)
		GameManager.show_text("Loaded x%d" % amount, machine.global_position)
		return []
	for item in ingredients:
		EventBus.remove_item_from_inventory.emit(item, ingredients[item] * amount)
	var result: String = Database.get_recipe_result(recipe)
	var result_amount: int = Database.get_recipe_amount(recipe) * amount
	if Database.items[result]["Type"] == "Equipment":
		GameManager.player.equipment.equip(result)
		GameManager.show_text("Equipped %s" % result, player_pos, GameManager.TEXT_GOOD)
	else:
		EventBus.add_item_to_inventory.emit(result, result_amount)
		GameManager.show_text("+%d %s" % [result_amount, result], player_pos, GameManager.TEXT_GOOD)
	EventBus.item_crafted.emit(result, result_amount)
	return []
