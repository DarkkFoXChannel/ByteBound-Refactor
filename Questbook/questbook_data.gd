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
						Rewards = [],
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
						Id = "BuildWarehouse", Title = "Построй склад",
						Description = "Выбери Warehouse во вкладке Base. Подведи к складу ленту с рудой и отведи две к печам. Открой склад и назначь руду обоим выходам. У печей поставь руки.",
						Requirements = [{Kind = "Placed", Item = "Warehouse"}],
						Rewards = [], Requires = ["FeedFurnace"], Optional = true, Column = 2, Row = 0,
					},
					{
						Id = "FeedGenerator", Title = "Замкни подачу угля",
						Description = "Протяни ленту от угольного бура к руке у генератора. Для запуска положи в генератор первый уголь сам.",
						Requirements = [{Kind = "FeedGenerator", Item = "Coal", Label = "Уголь от руки"}],
						Rewards = [], Requires = ["FirstArm"], Optional = true, Column = 1, Row = 2,
					},
				],
			},
			{
				Id = "electronics", Title = "Электроника",
				Summary = "Сколько схем можно получить из одного слитка золота?",
				Icon = "production",
				Quests = [
					{
						Id = "FirstCircuit", Title = "Собери первую схему",
						Description = "Выплавь золото. Выбери Circuit в сборщике. На одну схему хватит трёх проводов и одного золотого слитка.",
						Requirements = [{Kind = "Crafted", Item = "Circuit"}],
						Rewards = [], Requires = ["FeedFurnace"], Column = 0, Row = 1,
					},
					{
						Id = "BuildCrusher", Title = "Построй дробилку",
						Description = "Потрать схему на Crusher. Из камня получится песок для стекла, из каждой руды — две порции для плавки. Дробилке нужно 30 Вт.",
						Requirements = [{Kind = "Placed", Item = "Crusher"}],
						Rewards = [], Requires = ["FirstCircuit"], Column = 1, Row = 1,
					},
					{
						Id = "FastSmelting", Title = "Удвой выпуск слитков",
						Description = "Поставь руку от дробилки к электропечи. Печь плавит дроблёную руду за 1,2 с. При полном питании она успеет за обеими порциями с одного бура.",
						Requirements = [{Kind = "FeedDust", Item = "Electric Furnace", Label = "Дроблёная руда от руки"}],
						Rewards = [], Requires = ["BuildCrusher"], Optional = true, Column = 2, Row = 0,
					},
					{
						Id = "FirstBoards", Title = "Подготовь платы",
						Description = "Раздроби камень и переплавь песок в стекло. Выбери Blank Board в сборщике. Три провода и одно стекло дадут три платы.",
						Requirements = [{Kind = "Crafted", Item = "Blank Board", Amount = 3}],
						Rewards = [], Requires = ["BuildCrusher"], Column = 2, Row = 1,
					},
					{
						Id = "BoardCircuits", Title = "Три схемы вместо одной",
						Description = "В сборщике выбери второй способ для Circuit. Подай три платы и один слиток золота. Одну схему отложи на плавильню, две оставь для процессора.",
						Requirements = [{Kind = "Recipe", Recipe = "Board Circuit", Item = "Circuit", Label = "Схемы из плат", Amount = 3}],
						Rewards = [], Requires = ["FirstBoards"], Key = true, Column = 3, Row = 1,
					},
				],
			},
			{
				Id = "mass_production", Title = "Серийный выпуск",
				Summary = "Подготовь сталь и процессоры для станции. Ускорить выпуск можно в улучшенном сборщике.",
				Icon = "logistics",
				Quests = [
					{
						Id = "FirstSteel", Title = "Выплавь сталь",
						Description = "Собери две Heating Coil и построй Alloy Smelter. На каждый слиток стали подай два железных и один уголь. Плавильня потребляет 40 Вт.",
						Requirements = [{Kind = "Crafted", Item = "Steel Ingot", Amount = 4}],
						Rewards = [], Requires = ["BoardCircuits"], Column = 0, Row = 0,
					},
					{
						Id = "FirstProcessor", Title = "Собери процессор",
						Description = "Загрузи две схемы, два золотых слитка и стекло в обычный сборщик. Процессор откроет улучшенные сборщик и склад.",
						Requirements = [{Kind = "Crafted", Item = "Processor"}],
						Rewards = [], Requires = ["BoardCircuits"], Column = 0, Row = 2,
					},
					{
						Id = "BuildAdvancedAssembler", Title = "Улучши сборку",
						Description = "Сделай ещё три платы и два мотора. Построй Advanced Assembler. Ему нужно 60 Вт, поэтому одного генератора мало.",
						Requirements = [{Kind = "Placed", Item = "Advanced Assembler"}],
						Rewards = [], Requires = ["FirstSteel", "FirstProcessor"], Optional = true, Column = 1, Row = 1,
					},
					{
						Id = "BatchCircuits", Title = "Выпусти 12 схем",
						Description = "Выбери Circuit в улучшенном сборщике. За те же три платы и слиток золота получишь шесть схем. Запусти две партии.",
						Requirements = [{Kind = "Recipe", Recipe = "Batch Circuit", Item = "Circuit", Label = "Серийные схемы", Amount = 12}],
						Rewards = [], Requires = ["BuildAdvancedAssembler"], Optional = true, Column = 2, Row = 1,
					},
					{
						Id = "SupplyBoards", Title = "Наладь подачу плат",
						Description = "Подавай платы рукой из обычного сборщика, золото подведи с другой стороны. Одна рука на выходе успеет забрать все шесть схем за семь секунд.",
						Requirements = [{Kind = "FeedBoards", Item = "Blank Board", Label = "Платы от руки"}],
						Rewards = [], Requires = ["BuildAdvancedAssembler"], Optional = true, Column = 2, Row = 0,
					},
					{
						Id = "BuildAdvancedWarehouse", Title = "Расширь склад",
						Description = "В улучшенном сборщике процессоры и моторы выходят парами. Используй их вместе с платами, схемами и сталью для склада на 12 800 предметов.",
						Requirements = [{Kind = "Placed", Item = "Advanced Warehouse"}],
						Rewards = [], Requires = ["BatchCircuits"], Optional = true, Column = 3, Row = 1,
					},
				],
			},
			{
				Id = "orbit", Title = "Орбита", TitleEN = "Orbit", Icon = "logistics",
				Summary = "Дострой терминал и наладь регулярные рейсы.", SummaryEN = "Expand the terminal and automate round trips.",
				Quests = [
					{
						Id = "Dock", Title = "Грузовой док", TitleEN = "Cargo dock",
						Description = "Ты прибыл с действующей станции. Открой терминал у места высадки. Выбери док и сдавай детали частями. Моторы выгоднее собирать парами.",
						DescriptionEN = "You arrived from a working station. Open the landing site terminal. Select the dock and deliver parts in batches. Advanced assemblers make motors in pairs.",
						Requirements = [{Kind = "Bay", Bay = 0, Item = "Motor", Label = "%", Amount = 100}],
						Rewards = [], Requires = ["FirstSteel", "FirstProcessor"], Column = 0, Row = 0,
					},
					{
						Id = "Guidance", Title = "Навигация", TitleEN = "Guidance",
						Description = "Выбери навигацию в терминале. Шесть партий схем из улучшенного сборщика покроют спрос. Прогресс дока сохранится.",
						DescriptionEN = "Choose guidance in the terminal. Six advanced circuit batches meet the demand. Dock progress is kept.",
						Requirements = [{Kind = "Bay", Bay = 1, Item = "Circuit", Label = "%", Amount = 100}],
						Rewards = [], Requires = ["FirstSteel", "FirstProcessor"], Column = 0, Row = 2,
					},
					{
						Id = "AutoDelivery", Title = "Подача со склада", TitleEN = "Supply line",
						Description = "Поставь склад под терминалом. Направь руку или ленту вверх. Для ленты выбери товар на выходе склада. Входы принимают только нужные детали.",
						DescriptionEN = "Place a warehouse south of the terminal. Point an arm or belt north. Filter the warehouse exit for a belt. Only required parts are accepted.",
						Requirements = [{Kind = "AutoDelivery", Item = "Warehouse", Label = "Поставка", LabelEN = "Delivered", Amount = 12}],
						Rewards = [], Requires = ["FirstSteel", "FirstProcessor"], Optional = true, Column = 0, Row = 1,
					},
					{
						Id = "FirstFlight", Title = "Первый рейс", TitleEN = "First flight",
						Description = "Выбери «Орбита». Отправь четыре платы, четыре схемы и два золотых слитка. Станция вернёт восемь процессоров через 24 секунды. Выгружай их рукой для новых рейсов.",
						DescriptionEN = "Select Orbit. Send four boards, four circuits and two gold ingots. The station returns eight processors in 24 seconds. Unload with an arm to repeat.",
						Requirements = [{Kind = "Flights", Item = "Processor", Label = "Рейсы", LabelEN = "Trips"}],
						Rewards = [], Requires = ["Dock", "Guidance"], Column = 1, Row = 1,
					},
					{
						Id = "AutoFlights", Title = "Регулярные рейсы", TitleEN = "Scheduled flights",
						Description = "Подведи к терминалу платы, схемы и золото. Выведи процессоры рукой на склад или ленту. Пусть линия сама загрузит и разгрузит два рейса подряд. Ручная передача в терминале прерывает серию.",
						DescriptionEN = "Feed boards, circuits and gold to the terminal. Route processors out with an arm. Automate loading and unloading for two trips in a row. A manual transfer at the terminal breaks the streak.",
						Requirements = [{Kind = "AutoFlights", Item = "Processor", Label = "Лучшая серия", LabelEN = "Best streak", Amount = 2}],
						Rewards = [], Requires = ["FirstFlight"], Key = true, Column = 2, Row = 1,
					},
				],
			},
		],
	},
]

static func translated(entry: Dictionary, key: String, fallback := "") -> String:
	var original := String(entry.get(key, fallback))
	return GameManager.settings.menu_text(original, entry.get(key + "EN", original))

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
