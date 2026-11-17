class_name QuestbookData
extends RefCounted

# Данные квестбука: эпохи, главы и задания. Интерфейс ничего не знает о конкретных
# заданиях — он берёт главы отсюда. Новая эпоха или глава добавляется сюда, без
# правок UI/Questbook.
#
# Поля главы: Id, Title, Summary, Icon (значок UiIcons), Quests.
# Поля задания: Id, Title, Description, Requirements, Rewards, Requires, Column, Row.
# Requirements используют те же Kind, что Tutorial:
#   Inventory    — сколько предмета лежит в рюкзаке
#   AnyInventory — хватает любого предмета из Items
#   Crafted      — сколько предмета скрафчено
#   Placed       — сколько таких построек стоит в мире
# Column/Row — место узла на карте главы; Requires — задания-предшественники.
#
# Первая глава пока повторяет пять целей обучения. Дальше сюда добавляются
# металлургия, пар, электричество, автоматизация и цифровая эпоха.

const GROUPS: Array = [
	{
		Id = "preindustrial",
		Title = "Доиндустриальная эпоха",
		Chapters = [
			{
				Id = "start",
				Title = "Начало",
				Summary = "Дерево, камень и первая мастерская.",
				Icon = "mining",
				Quests = [
					{
						Id = "FirstWood",
						Title = "Добудь 10 дерева",
						Description = "Сруби дерево и собери первые материалы.",
						Requirements = [{Kind = "Inventory", Item = "Wood", Amount = 10}],
						Rewards = [{Item = "Sapling", Amount = 4}],
						Requires = [],
						Column = 0,
						Row = 0,
					},
					{
						Id = "FirstStone",
						Title = "Добудь 16 камня",
						Description = "Камня хватит на печь и первые постройки.",
						Requirements = [{Kind = "Inventory", Item = "Stone", Amount = 16}],
						Rewards = [{Item = "Coal", Amount = 8}],
						Requires = ["FirstWood"],
						Column = 1,
						Row = 0,
					},
					{
						Id = "BuildWorkbench",
						Title = "Построй верстак",
						Description = "Верстак открывает детали и первые механизмы.",
						Requirements = [{Kind = "Placed", Item = "Workbench", Amount = 1}],
						Rewards = [{Item = "Wood", Amount = 8}],
						Requires = ["FirstStone"],
						Column = 2,
						Row = 0,
					},
					{
						Id = "BuildFurnace",
						Title = "Построй каменную печь",
						Description = "Печь превращает руду в слитки.",
						Requirements = [{Kind = "Placed", Item = "Stone Furnace", Amount = 1}],
						Rewards = [{Item = "Coal", Amount = 8}],
						Requires = ["BuildWorkbench"],
						Column = 3,
						Row = 0,
					},
					{
						Id = "FirstIngot",
						Title = "Выплавь первый слиток",
						Description = "Первый слиток открывает металлургию.",
						Requirements = [{Kind = "AnyInventory", Items = ["Copper Ingot", "Tin Ingot", "Iron Ingot", "Bronze Ingot"], Amount = 1}],
						Rewards = [{Item = "Backpack", Amount = 1}],
						Requires = ["BuildFurnace"],
						Column = 4,
						Row = 0,
					},
				],
			},
			{
				Id = "metallurgy",
				Title = "Металлургия",
				Summary = "Слитки, сплавы и первые детали.",
				Icon = "production",
				Quests = [],
			},
		],
	},
	{
		Id = "industrial",
		Title = "Индустриальная эпоха",
		Chapters = [
			{
				Id = "steam",
				Title = "Пар",
				Summary = "Котёл, турбина и механическая тяга.",
				Icon = "energy",
				Quests = [],
			},
			{
				Id = "electricity",
				Title = "Электричество",
				Summary = "Генераторы, провода и общая сеть.",
				Icon = "energy",
				Quests = [],
			},
			{
				Id = "automation",
				Title = "Автоматизация",
				Summary = "Логистика, руки и производственные линии.",
				Icon = "logistics",
				Quests = [],
			},
		],
	},
	{
		Id = "digital",
		Title = "Цифровая эпоха",
		Chapters = [
			{
				Id = "digital_age",
				Title = "Цифровая эпоха",
				Summary = "Процессоры, диски и сеть данных.",
				Icon = "network",
				Quests = [],
			},
		],
	},
	{
		Id = "final",
		Title = "Финал",
		Chapters = [
			{
				Id = "compiler",
				Title = "Компилятор",
				Summary = "Финальная постройка всей прогрессии.",
				Icon = "processes",
				Quests = [],
			},
		],
	},
]

# Первая глава книги — с неё открывается квестбук
static func first_chapter() -> Dictionary:
	for group in GROUPS:
		for chapter in group.Chapters:
			return chapter
	return {}

static func find_chapter(chapter_id: String) -> Dictionary:
	for group in GROUPS:
		for chapter in group.Chapters:
			if String(chapter.Id) == chapter_id:
				return chapter
	return {}

# Все главы по порядку — для проверок и поиска без знания структуры групп
static func all_chapters() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for group in GROUPS:
		for chapter in group.Chapters:
			result.append(chapter)
	return result
