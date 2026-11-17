class_name QuestbookData
extends RefCounted

# Данные квестбука: эпохи, главы и задания. Интерфейс ничего не знает о конкретных
# заданиях — он берёт главы отсюда. Новая эпоха или глава добавляется сюда, без
# правок UI/Questbook.
#
# Поля главы: Id, Title, Summary, Icon (значок UiIcons), Quests.
# Поля задания: Id, Title, Description, Requirements, Rewards, Requires, Optional, Key, Column, Row.
# Requirements используют те же Kind, что Tutorial:
#   Inventory    — сколько предмета лежит в инвентаре игрока
#   AnyInventory — хватает любого предмета из Items
#   Crafted      — сколько предмета скрафчено
#   Placed       — сколько таких построек стоит в мире
# Column/Row — место узла на карте главы; Requires — задания-предшественники.
#
# Необязательные задания — боковые ветки и не входят в обязательный прогресс главы.

const GROUPS: Array = [
	{
		Id = "preindustrial",
		Title = "Доиндустриальная эпоха",
		Chapters = [
			{
				Id = "start",
				Title = "Начало",
				Summary = "Первые материалы, мастерская и подготовка к плавке.",
				Icon = "mining",
				Quests = [
					{
						Id = "FirstWood",
						Title = "Собери древесину",
						Description = "Собери 10 дерева для первой мастерской.",
						Requirements = [{Kind = "Inventory", Item = "Wood", Amount = 10}],
						Rewards = [{Item = "Sapling", Amount = 4}],
						Requires = [],
						Column = 0,
						Row = 0,
					},
					{
						Id = "FirstStone",
						Title = "Собери камень",
						Description = "Собери 16 камня: он понадобится для мастерской и печи.",
						Requirements = [{Kind = "Inventory", Item = "Stone", Amount = 16}],
						Rewards = [],
						Requires = [],
						Column = 0,
						Row = 2,
					},
					{
						Id = "BuildWorkbench",
						Title = "Построй верстак",
						Description = "Соедини первые запасы дерева и камня в рабочее место.",
						Requirements = [{Kind = "Placed", Item = "Workbench", Amount = 1}],
						Rewards = [{Item = "Wood", Amount = 8}],
						Requires = ["FirstWood", "FirstStone"],
						Key = true,
						Column = 1,
						Row = 1,
					},
					{
						Id = "FirstOre",
						Title = "Найди первую руду",
						Description = "Разведай остров и принеси 2 единицы любой руды: медной, оловянной или железной.",
						Requirements = [{Kind = "AnyInventory", Label = "Любая сырая руда", Items = ["Raw Copper", "Raw Tin", "Raw Iron"], Amount = 2}],
						Rewards = [],
						Requires = ["BuildWorkbench"],
						Column = 2,
						Row = 0,
					},
					{
						Id = "FirstCoal",
						Title = "Подготовь топливо",
						Description = "Собери уголь для первой плавки.",
						Requirements = [{Kind = "Inventory", Item = "Coal", Amount = 1}],
						Rewards = [{Item = "Coal", Amount = 8}],
						Requires = ["BuildWorkbench"],
						Column = 2,
						Row = 2,
					},
					{
						Id = "BuildFurnace",
						Title = "Построй каменную печь",
						Description = "Подготовь место для переработки руды. Сама печь ещё не завершает путь: для плавки нужны сырьё и топливо.",
						Requirements = [{Kind = "Placed", Item = "Stone Furnace", Amount = 1}],
						Rewards = [{Item = "Coal", Amount = 8}],
						Requires = ["FirstOre", "FirstCoal"],
						Key = true,
						Column = 3,
						Row = 1,
					},
					{
						Id = "OptionalStorage",
						Title = "Поставь ящик для запасов",
						Description = "Ящик поможет освободить карманы. Это полезная, но необязательная остановка.",
						Requirements = [{Kind = "Placed", Item = "Storage Crate", Amount = 1}],
						Rewards = [{Item = "Wood", Amount = 8}],
						Requires = ["BuildWorkbench"],
						Optional = true,
						Column = 1,
						Row = 3,
					},
				],
			},
			{
				Id = "metallurgy",
				Title = "Металлургия",
				Summary = "Первая плавка и освоение металлов.",
				Icon = "production",
				Quests = [
					{
						Id = "FirstIngot",
						Title = "Выплавь первый слиток",
						Description = "Подай в каменную печь руду и уголь. Это начало металлургии.",
						Requirements = [{Kind = "AnyInventory", Items = ["Copper Ingot", "Tin Ingot", "Iron Ingot", "Bronze Ingot"], Amount = 1}],
						Rewards = [],
						Requires = ["BuildFurnace"],
						Key = true,
						Column = 0,
						Row = 0,
					},
				],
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
