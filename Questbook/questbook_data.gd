class_name QuestbookData
extends RefCounted

# Данные квестбука: эпохи, главы и задания. Интерфейс ничего не знает о конкретных
# заданиях — он берёт главы отсюда. Новая эпоха или глава добавляется сюда, без
# правок UI/Questbook.
#
# Поля главы: Id, Title, Summary, Icon (значок UiIcons), Quests.
# Поля задания: Id, Title, Description, Requirements, Rewards, Requires, Optional, Key, Column, Row.
# Requirements используют те же Kind, что Tutorial:
# Gathered учитывает уже потраченный сбор, Placed — здания. Для первой линии
# считаем фактические передачи, в том числе сделанные до открытия задания.

const GROUPS: Array = [
	{
		Id = "preindustrial",
		Title = "Первые шаги",
		Chapters = [
			{
				Id = "start",
				Title = "Начало",
				Summary = "Выбери место для печи между железом и медью.",
				Icon = "mining",
				Quests = [
					{
						Id = "FirstWood", Title = "Собери древесину",
						Description = "Из 10 дерева получится ящик. Дрова также можно сжигать в печи.",
						Requirements = [{Kind = "Gathered", Item = "Wood", Amount = 10}],
						Rewards = [{Item = "Sapling", Amount = 4}],
						Requires = [], Optional = true, Column = 0, Row = 0,
					},
					{
						Id = "FirstStone", Title = "Собери камень",
						Description = "Для печи нужно 12 камня. Залежь даёт по три камня и не иссякает.",
						Requirements = [{Kind = "Gathered", Item = "Stone", Amount = 12}],
						Rewards = [], Requires = [], Column = 0, Row = 2,
					},
					{
						Id = "BuildFurnace", Title = "Построй каменную печь",
						Description = "Поставь печь из раздела Production. Оставь место по бокам для подачи руды.",
						Requirements = [{Kind = "Placed", Item = "Stone Furnace"}],
						Rewards = [], Requires = ["FirstStone"], Key = true, Column = 1, Row = 2,
					},
					{
						Id = "FirstOre", Title = "Найди железо или медь",
						Description = "Железо понадобится для ленты, медь — для генератора. Можно начать с любого из этих металлов.",
						Requirements = [{Kind = "AnyInventory", Label = "Железо или медь", Items = ["Raw Iron", "Raw Copper"], Amount = 2}],
						Rewards = [], Requires = ["FirstStone"], Column = 1, Row = 3,
					},
					{
						Id = "OptionalStorage", Title = "Поставь ящик",
						Description = "Поставь ящик там, где хочешь забирать руду. Позже к нему можно подвести ленту.",
						Requirements = [{Kind = "Placed", Item = "Storage Crate"}],
						Rewards = [], Requires = ["FirstWood"], Optional = true, Column = 1, Row = 0,
					},
				],
			},
			{
				Id = "metallurgy", Title = "Металлургия",
				Summary = "Пока плавится первый металл, поищи второй.",
				Icon = "production",
				Quests = [
					{
						Id = "FirstIngot", Title = "Забери первый слиток",
						Description = "Положи руду и дерево или уголь в печь. Одного угля хватит на четыре слитка. Забери готовый металл.",
						Requirements = [{Kind = "AnyInventory", Label = "Железо или медь", Items = ["Iron Ingot", "Copper Ingot"]}],
						Rewards = [], Requires = ["BuildFurnace", "FirstOre"], Key = true, Column = 0, Row = 0,
					},
					{
						Id = "BuildGenerator", Title = "Построй генератор",
						Description = "Собери 6 камня и выплавь 2 медных слитка. Загрузи уголь или дрова. Энергия доступна на всём острове.",
						Requirements = [{Kind = "Placed", Item = "Burner Generator"}],
						Rewards = [], Requires = ["FirstIngot"], Column = 1, Row = 0,
					},
				],
			},
		],
	},
	{
		Id = "industrial", Title = "Первые машины",
		Chapters = [
			{
				Id = "electricity", Title = "Добыча и сборка",
				Summary = "Один генератор питает бур и сборщик. С чего начнёшь?",
				Icon = "energy",
				Quests = [
					{
						Id = "BuildDrill", Title = "Поставь бур на залежь",
						Description = "На бур нужно 2 железных слитка и 1 медный. Достаточно накрыть одну клетку залежи. Оставь место под жёлобом.",
						Requirements = [{Kind = "Placed", Item = "Electric Drill"}],
						Rewards = [], Requires = ["BuildGenerator"], Column = 0, Row = 0,
					},
					{
						Id = "FirstDelivery", Title = "Доставь добычу в ящик",
						Description = "Начни ленту под жёлобом бура. Направь её конец в ящик и дождись первой доставки. Подойдёт любая залежь.",
						Requirements = [{Kind = "DrillDelivery", Item = "Storage Crate", Label = "Из бура по ленте"}],
						Rewards = [], Requires = ["BuildDrill"], Key = true, Column = 1, Row = 0,
					},
					{
						Id = "BuildAssembler", Title = "Поставь сборщик",
						Description = "На сборщик нужно 2 железных слитка и 1 медный. Первые детали можно загрузить вручную.",
						Requirements = [{Kind = "Placed", Item = "Assembler"}],
						Rewards = [], Requires = ["BuildGenerator"], Column = 0, Row = 2,
					},
					{
						Id = "FirstParts", Title = "Собери детали для руки",
						Description = "Сделай две шестерни из четырёх железных слитков и два провода из медного. Для самой руки оставь ещё слиток железа.",
						Requirements = [{Kind = "Crafted", Item = "Iron Gear", Amount = 2}, {Kind = "Crafted", Item = "Copper Wire", Amount = 2}],
						Rewards = [], Requires = ["BuildAssembler"], Column = 1, Row = 2,
					},
				],
			},
			{
				Id = "automation", Title = "Автоматизация",
				Summary = "Сними с себя загрузку печи и снабжение генератора.",
				Icon = "logistics",
				Quests = [
					{
						Id = "FirstArm", Title = "Поставь руку",
						Description = "Рука переносит вещи с синей стороны на оранжевую. Поставь её между лентой или ящиком и печью.",
						Requirements = [{Kind = "Placed", Item = "Robot Arm"}],
						Rewards = [], Requires = ["FirstDelivery", "FirstParts"], Column = 0, Row = 1,
					},
					{
						Id = "FeedFurnace", Title = "Подай руду в печь",
						Description = "Настрой печь на нужную руду и подведи её к руке. На полную добычу одного бура хватит двух каменных печей.",
						Requirements = [{Kind = "FeedFurnace", Item = "Stone Furnace", Label = "Руда от руки"}],
						Rewards = [], Requires = ["FirstArm"], Key = true, Column = 1, Row = 0,
					},
					{
						Id = "FeedGenerator", Title = "Замкни подачу угля",
						Description = "Протяни ленту от угольного бура к руке у генератора. Для запуска положи в генератор первый уголь сам.",
						Requirements = [{Kind = "FeedGenerator", Item = "Coal", Label = "Уголь от руки"}],
						Rewards = [], Requires = ["FirstArm"], Optional = true, Column = 1, Row = 2,
					},
				],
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
