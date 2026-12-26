extends Node

const PLACEHOLDER_ICON: String = "res://icon.svg"
const ITEMS_PATH: String = "res://Entities/Objects/Resources/Items/"
const BUILDINGS_PATH: String = "res://Entities/Buildings/"

# Объекты на карте (плитки GatherableLayer). Atlas_Coords — виды объекта в атласе, руда на земле — камень
# с вкраплениями. Old_Atlas_Coords — прежние виды: в старых сохранениях заменяются нынешними
var objects: Dictionary = {
	"Tree" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Wood",
		Drop_Amount = [1, 4],
		Atlas_Coords = [Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(5, 0)],
	},
	"Rock" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Stone",
		Drop_Amount = [1, 4],
		Atlas_Coords = [Vector2i(0, 0), Vector2i(1, 0)],
		Old_Atlas_Coords = [Vector2i(2, 0)],
	},
	"Coal Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Coal",
		Drop_Amount = [1, 4],
		Atlas_Coords = [Vector2i(3, 4)],
		Old_Atlas_Coords = [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
	},
	"Copper Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Raw Copper",
		Drop_Amount = [1, 4],
		Atlas_Coords = [Vector2i(2, 4)],
		Old_Atlas_Coords = [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)],
	},
	"Tin Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Raw Tin",
		Drop_Amount = [1, 4],
		Atlas_Coords = [Vector2i(1, 4)],
	},
	"Iron Ore" = {
		Icon_Path = null,
		Health = 9,
		Drop = "Raw Iron",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(4, 4)],
		Old_Atlas_Coords = [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)],
	},
	"Gold Ore" = {
		Icon_Path = null,
		Health = 11,
		Drop = "Raw Gold",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(0, 4)],
	},
}

# Бесконечные источники для кирки и бура. Boulder нужен для чтения старых карт.
# Atlas — левая верхняя плитка набора 3x3 в World/Deposits/Art/TF_Deposits.png.
# SingleAtlas — варианты для одиночной клетки без соседей той же породы.
const DEPOSIT_HEALTH: int = 1
var deposits: Dictionary = {
	"Stone Deposit" = {Yield = 3, Drop = "Stone", Boulder = "Rock", Atlas = Vector2i(0, 0), SingleAtlas = _single_tiles(19)},
	"Coal Deposit" = {Yield = 2, Drop = "Coal", Boulder = "Coal Ore", Atlas = Vector2i(3, 0), SingleAtlas = _single_tiles(18)},
	"Iron Deposit" = {Yield = 2, Drop = "Raw Iron", Boulder = "Iron Ore", Atlas = Vector2i(6, 0), SingleAtlas = _single_tiles(20)},
	"Copper Deposit" = {Yield = 2, Drop = "Raw Copper", Boulder = "Copper Ore", Atlas = Vector2i(9, 0), SingleAtlas = _single_tiles(21)},
	"Tin Deposit" = {Yield = 2, Drop = "Raw Tin", Boulder = "Tin Ore", Atlas = Vector2i(12, 0), SingleAtlas = _single_tiles(22)},
	"Gold Deposit" = {Yield = 2, Drop = "Raw Gold", Boulder = "Gold Ore", Atlas = Vector2i(15, 0), SingleAtlas = _single_tiles(23)},
}

func _single_tiles(column: int) -> Array[Vector2i]:
	return [Vector2i(column, 0), Vector2i(column, 1), Vector2i(column, 2)]

# Залежь, глыбы которой — этот объект, или ""
func get_boulder_deposit(object: String) -> String:
	for deposit in deposits:
		if deposits[deposit]["Boulder"] == object:
			return deposit
	return ""

# Type: Material, Component, Equipment, Building
# Building: Scene — сцена постройки, Place_On = "Deposit" — ставится только на залежь (Database.deposits),
# Walkable — не мешает ходить (лента, труба, саженец), Pipe — труба для жидкостей, Place_On = "Shore" — только на берегу.
# Category — вкладка меню построек (build_categories): постройка покупается материалами, а не крафтится;
# Build_Cost — её цена материалами (рецептов у построек нет: ассемблер и верстак делают только детали)
var items: Dictionary = {
	"Wood" = {
		Icon_Path = ITEMS_PATH + "Wood/Wood.png",
		Is_Fuel = true,
		Fuel_Time = 5.0,
		Stacksize = 100,
		Type = "Material",
		Description = "Fuel for furnaces and generators. Grows on trees.",
	},
	"Stone" = {
		Icon_Path = ITEMS_PATH + "Stone/Stone.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Basic building material.",
	},
	"Coal" = {
		Icon_Path = ITEMS_PATH + "Ores/Coal.png",
		Is_Fuel = true,
		Fuel_Time = 20.0,
		Stacksize = 100,
		Type = "Material",
		Description = "Burns long and hot. Fuel for furnaces and generators.",
	},
	"Raw Copper" = {
		Icon_Path = ITEMS_PATH + "Ores/Raw/Raw Copper.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Smelt it in a furnace or crush it first for double yield.",
	},
	"Raw Tin" = {
		Icon_Path = ITEMS_PATH + "Ores/Raw/Raw Tin.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Smelt it in a furnace or crush it first for double yield.",
	},
	"Raw Iron" = {
		Icon_Path = ITEMS_PATH + "Ores/Raw/Raw Iron.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Smelt it in a furnace or crush it first for double yield.",
	},
	"Raw Gold" = {
		Icon_Path = ITEMS_PATH + "Ores/Raw/Raw Gold.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Smelt it in a furnace or crush it first for double yield.",
	},
	"Crushed Copper" = {
		Icon_Path = ITEMS_PATH + "Ores/Crushed/Crushed Copper.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Clean ore dust. Smelts into twice as many ingots.",
	},
	"Crushed Tin" = {
		Icon_Path = ITEMS_PATH + "Ores/Crushed/Crushed Tin.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Clean ore dust. Smelts into twice as many ingots.",
	},
	"Crushed Iron" = {
		Icon_Path = ITEMS_PATH + "Ores/Crushed/Crushed Iron.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Clean ore dust. Smelts into twice as many ingots.",
	},
	"Crushed Gold" = {
		Icon_Path = ITEMS_PATH + "Ores/Crushed/Crushed Gold.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Clean ore dust. Smelts into twice as many ingots.",
	},
	"Copper Ingot" = {
		Icon_Path = ITEMS_PATH + "Ingots/Copper Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Drawn into wire for circuits, coils and motors.",
	},
	"Tin Ingot" = {
		Icon_Path = ITEMS_PATH + "Ingots/Tin Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Soft metal. Alloy it with copper.",
	},
	"Iron Ingot" = {
		Icon_Path = ITEMS_PATH + "Ingots/Iron Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Strong metal for moving parts.",
	},
	"Gold Ingot" = {
		Icon_Path = ITEMS_PATH + "Ingots/Gold Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Perfect contacts for circuits.",
	},
	"Bronze Ingot" = {
		Stage = "industrial",
		Icon_Path = ITEMS_PATH + "Ingots/Bronze Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Tough alloy of copper and tin. Machine casings.",
	},
	"Copper Wire" = {
		Icon_Path = ITEMS_PATH + "Components/Copper Wire.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Thin copper wire on a spool.",
	},
	"Iron Gear" = {
		Icon_Path = ITEMS_PATH + "Components/Iron Gear.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Every machine needs some.",
	},
	"Blank Board" = {
		Stage = "industrial",
		Icon_Path = ITEMS_PATH + "Components/blank_board.tres",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Copper traces on glass. Used in circuits, processors and warehouse controls.",
	},
	"Circuit" = {
		Icon_Path = ITEMS_PATH + "Components/Circuit.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Simple logic board for electric machines.",
	},
	"Sand" = {
		Icon_Path = ITEMS_PATH + "Sand/Sand.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Crushed stone. Melts into glass.",
	},
	"Glass" = {
		Icon_Path = ITEMS_PATH + "Glass/Glass.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "For blank boards, processors and solar panels.",
	},
	"Steel Ingot" = {
		Icon_Path = ITEMS_PATH + "Ingots/Steel Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Iron hardened with coal. Frames for advanced machines.",
	},
	"Processor" = {
		Stage = "industrial",
		Icon_Path = ITEMS_PATH + "Components/Processor.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Controls advanced assemblers and warehouses.",
	},
	# Legacy_Network скрывает ветку из прогресса. Оставляем данные, рецепты начатых партий
	# и работающий браслет для старых миров (Legacy у рюкзака ещё и запрещает экипировку).
	# Диски сети: склад — это они, накопитель только держит 4 штуки. Disk_Types и Disk_Items — лимиты,
	# Disk_Color — наклейка в слоте накопителя. Диск с содержимым — отдельный предмет (disk_manager.gd)
	"Data Disk 1K" = {
		Legacy_Network = true,
		Icon_Path = ITEMS_PATH + "Disks/Data Disk 1K.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Disk",
		Disk_Types = 8,
		Disk_Items = 1024,
		Disk_Color = Color("5f8fd9"),
		Description = "Network storage: 8 item types, up to 1024 items. Put it into a Storage Drive. Carries its items when taken out.",
	},
	"Data Disk 4K" = {
		Legacy_Network = true,
		Icon_Path = ITEMS_PATH + "Disks/Data Disk 4K.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Disk",
		Disk_Types = 8,
		Disk_Items = 4096,
		Disk_Color = Color("b07ae0"),
		Description = "Network storage: 8 item types, up to 4096 items. Put it into a Storage Drive. Carries its items when taken out.",
	},
	"Data Tape 16K" = {
		Legacy_Network = true,
		Icon_Path = ITEMS_PATH + "Disks/Data Tape 16K.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Disk",
		Disk_Types = 4,
		Disk_Items = 16384,
		Disk_Color = Color("c98a4a"),
		Description = "Bulk storage: only 4 item types, but up to 16384 items. Set a filter on a Disk Workbench to keep ores on it.",
	},
	"Motor" = {
		Stage = "industrial",
		Icon_Path = ITEMS_PATH + "Components/Motor.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Upgrade for crushers, drills and assemblers: +50% speed and +50% power per motor, up to 2.",
	},
	"Heating Coil" = {
		Stage = "industrial",
		Icon_Path = ITEMS_PATH + "Components/Heating Coil.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "For electric furnaces and alloy smelters. Each coil adds 50% speed and power use, up to 2.",
	},
	"Conveyor Belt" = {
		Stage = "manual",
		Category = "Logistics",
		Build_Cost = {"Iron Ingot": 1},
		Icon_Path = BUILDINGS_PATH + "Conveyor/Conveyor Belt Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Conveyor/conveyor.tscn",
		Walkable = true,
		Conveyor = true,
		Directional = true,
		Description = "Point into storage to fill it. Run a belt out of a warehouse and pick its cargo there. Use arms at machines, except under the drill chute.",
	},
	"Underground Belt" = {
		Stage = "industrial",
		Category = "Logistics",
		Build_Cost = {"Iron Ingot": 4, "Iron Gear": 1},
		Icon_Path = BUILDINGS_PATH + "Conveyor/underground_icon.tres",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Conveyor/underground_belt.tscn",
		Walkable = true,
		Conveyor = true,
		Directional = true,
		Description = "R to turn. Pick entry, then exit. Belts only.",
	},
	"Robot Arm" = {
		Stage = "industrial",
		Category = "Logistics",
		Build_Cost = {"Iron Ingot": 1, "Iron Gear": 2, "Copper Wire": 2},
		Icon_Path = BUILDINGS_PATH + "RobotArm/Robot Arm Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "RobotArm/robot_arm.tscn",
		Directional = true,
		Description = "Takes an item from behind and puts it in front - only what the target can use. Unloads crates, feeds machines from any side. R - turn, F - keep amount. 5 W while moving.",
	},
	"Pipe" = {
		Stage = "steam",
		Category = "Logistics",
		Build_Cost = {"Iron Ingot": 1},
		Icon_Path = BUILDINGS_PATH + "Pipe/Pipe Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Pipe/pipe.tscn",
		Walkable = true,
		Pipe = true,
		Description = "Carries water and steam. Lay it under pumps, boilers and turbines; it can share a cell with a cable.",
	},
	"Water Pump" = {
		Stage = "steam",
		Category = "Mining",
		Build_Cost = {"Iron Ingot": 2, "Iron Gear": 2, "Stone": 6},
		Icon_Path = BUILDINGS_PATH + "WaterPump/Water Pump Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "WaterPump/water_pump.tscn",
		Size = Vector2i(2, 1),
		Place_On = "Shore",
		Description = "Build it on the shore: pumps 30 water per second into the pipe under it. Needs no power.",
	},
	"Boiler" = {
		Stage = "steam",
		Category = "Power",
		Build_Cost = {"Stone": 12, "Bronze Ingot": 4, "Iron Ingot": 2},
		Icon_Path = BUILDINGS_PATH + "Boiler/Boiler Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Boiler/boiler.tscn",
		Size = Vector2i(4, 2),
		Mirror = true,
		Description = "Burns wood or coal and boils water from its pipe into steam. Twice the energy from coal of a burner generator.",
	},
	"Steam Turbine" = {
		Stage = "steam",
		Category = "Power",
		Build_Cost = {"Iron Gear": 4, "Bronze Ingot": 4, "Copper Wire": 8, "Iron Ingot": 2},
		Icon_Path = BUILDINGS_PATH + "SteamTurbine/Steam Turbine Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "SteamTurbine/steam_turbine.tscn",
		Size = Vector2i(6, 4),
		Description = "Turns steam from its pipe into up to 120 W for the power grid. One boiler feeds one turbine.",
	},
	"Backpack" = {
		Icon_Path = ITEMS_PATH + "Equipment/Backpack/Backpack.png",
		Is_Fuel = false,
		Stacksize = 1,
		Type = "Equipment",
		Slot = "Back",
		Legacy = true,
		Description = "Legacy item. Inventory capacity is fixed.",
	},
	"Network Link" = {
		Legacy_Network = true,
		Icon_Path = ITEMS_PATH + "Equipment/Network Link/Network Link.png",
		Is_Fuel = false,
		Stacksize = 1,
		Type = "Equipment",
		Slot = "Wrist",
		Description = "Wrist terminal: T opens network storage from anywhere. Needs a Network Terminal somewhere on the base.",
	},
	"Beacon" = {
		Stage = "manual",
		Category = "Base",
		Build_Cost = {"Wood": 4, "Stone": 4},
		Icon_Path = BUILDINGS_PATH + "Beacon/Beacon Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Beacon/beacon.tscn",
		Description = "Marker: arrow at the screen edge and an icon on the map (M). F - pick icon and color.",
	},
	"Storage Crate" = {
		Stage = "manual",
		Category = "Base",
		Build_Cost = {"Wood": 10},
		Icon_Path = BUILDINGS_PATH + "StorageCrate/Storage Crate.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "StorageCrate/storage_crate.tscn",
		Description = "800 items, 8 types. Unload with arms.",
	},
	"Planetary Terminal" = {
		Type = "Building", Size = Vector2i(4, 3), Fixed = true,
		Icon_Path = BUILDINGS_PATH + "NetworkTerminal/Network Terminal Icon.png",
		Scene = BUILDINGS_PATH + "Planet/terminal.tscn",
	},
	"Warehouse" = {
		Stage = "industrial",
		Category = "Base",
		Build_Cost = {"Wood": 20, "Iron Ingot": 4, "Iron Gear": 2, "Copper Wire": 2},
		Icon_Path = BUILDINGS_PATH + "Warehouse/warehouse.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(3, 3),
		Scene = BUILDINGS_PATH + "Warehouse/warehouse.tscn",
		Description = "3200 items. Choose cargo per exit.",
	},
	"Forestry" = {
		Stage = "industrial",
		Category = "Base",
		Build_Cost = {"Stone": 12, "Iron Ingot": 4, "Iron Gear": 1},
		Icon_Path = BUILDINGS_PATH + "Forestry/forestry.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(5, 3),
		Scene = BUILDINGS_PATH + "Forestry/forestry.tscn",
		Description = "Grows and cuts trees. Collect Wood with F or a robot arm.",
	},
	"Advanced Warehouse" = {
		Stage = "advanced",
		Category = "Base",
		Build_Cost = {"Steel Ingot": 8, "Motor": 2, "Blank Board": 3, "Circuit": 2, "Processor": 1},
		Icon_Path = BUILDINGS_PATH + "Warehouse/advanced_warehouse.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(3, 3),
		Scene = BUILDINGS_PATH + "Warehouse/advanced_warehouse.tscn",
		Description = "12800 items. Choose cargo per exit.",
	},
	"Stone Furnace" = {
		Stage = "manual",
		Category = "Production",
		Build_Cost = {"Stone": 12},
		Icon_Path = BUILDINGS_PATH + "StoneFurnace/Stone Furnace Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "StoneFurnace/stone_furnace.tscn",
		Description = "Smelts ore or dust. Burns wood or coal.",
	},
	"Workbench" = {
		Legacy = true, # Оставляем постройки и содержимое старых миров.
		Category = "Production",
		Build_Cost = {"Wood": 10, "Stone": 4},
		Icon_Path = BUILDINGS_PATH + "Workbench/Workbench Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Workbench/workbench.tscn",
		Size = Vector2i(2, 1),
		Description = "Basic parts and gear by hand, slowly. No power.",
		# Ручная станция: рецепты загружает игрок в очередь, руки и сеть её не кормят
		Manual = true,
	},
	"Burner Generator" = {
		Stage = "manual",
		Category = "Power",
		Build_Cost = {"Stone": 6, "Copper Ingot": 2},
		Icon_Path = BUILDINGS_PATH + "BurnerGenerator/Burner Generator Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "BurnerGenerator/burner_generator.tscn",
		Description = "Burns wood or coal. Gives up to 40 W to the power grid: every machine gets it, no wires needed.",
	},
	"Crusher" = {
		Stage = "industrial",
		Category = "Production",
		Build_Cost = {"Stone": 10, "Iron Ingot": 4, "Iron Gear": 2, "Circuit": 1},
		Icon_Path = BUILDINGS_PATH + "Crusher/Crusher Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Crusher/crusher.tscn",
		Description = "2× ore yield. Stone to sand. 30 W.",
	},
	"Electric Drill" = {
		Stage = "manual",
		Category = "Mining",
		Build_Cost = {"Iron Ingot": 2, "Copper Ingot": 1},
		Icon_Path = BUILDINGS_PATH + "ElectricDrill/Electric Drill Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "ElectricDrill/electric_drill.tscn",
		Place_On = "Deposit",
		Mirror = true,
		Chute = true,
		Description = "Place over a deposit. Drops ore onto a belt below the chute. R - mirror. Uses 20 W.",
	},
	"Sapling" = {
		Stage = "manual",
		Icon_Path = ITEMS_PATH + "Sapling/Sapling.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Sapling/sapling.tscn",
		Walkable = true,
		Description = "Plant it on grass. Grows into a tree in about five minutes.",
	},
	"Electric Furnace" = {
		Stage = "industrial",
		Category = "Production",
		Build_Cost = {"Stone": 12, "Iron Ingot": 4, "Copper Wire": 6, "Circuit": 2},
		Icon_Path = BUILDINGS_PATH + "ElectricFurnace/Electric Furnace Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "ElectricFurnace/electric_furnace.tscn",
		Description = "Ore 2.5 s, crushed ore 1.2 s. 40 W.",
	},
	"Alloy Smelter" = {
		Stage = "industrial",
		Category = "Production",
		Build_Cost = {"Stone": 12, "Iron Ingot": 4, "Heating Coil": 2, "Circuit": 1},
		Icon_Path = BUILDINGS_PATH + "AlloySmelter/smelter.res",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(3, 2),
		Scene = BUILDINGS_PATH + "AlloySmelter/alloy_smelter.tscn",
		Description = "Makes steel and bronze. 40 W.",
	},
	"Battery" = {
		Stage = "industrial",
		Category = "Power",
		Build_Cost = {"Steel Ingot": 3, "Copper Wire": 4, "Coal": 5, "Circuit": 1},
		Icon_Path = BUILDINGS_PATH + "Battery/Battery Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Battery/battery.tscn",
		Description = "Stores 6 kJ of spare power and gives it back when generators fall short.",
	},
	"Solar Panel" = {
		Stage = "industrial",
		Category = "Power",
		Build_Cost = {"Glass": 3, "Iron Ingot": 2, "Copper Wire": 4, "Circuit": 1},
		Icon_Path = BUILDINGS_PATH + "SolarPanel/Solar Panel Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "SolarPanel/solar_panel.tscn",
		Description = "Free 10 W forever. No fuel needed.",
	},
	# Сеть данных одна на весь мир, как энергия: провода не нужны. Работает, пока у ядра есть энергия
	"Network Core" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 4, "Processor": 2, "Glass": 2},
		Icon_Path = BUILDINGS_PATH + "NetworkCore/Network Core Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "NetworkCore/network_core.tscn",
		Description = "Heart of the data network: while it has power, the network works everywhere. 10 W.",
	},
	"Storage Drive" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 4, "Processor": 1, "Iron Gear": 2},
		Icon_Path = BUILDINGS_PATH + "StorageDrive/Storage Drive.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "StorageDrive/storage_drive.tscn",
		Description = "Holds 4 storage disks: the disks are the network storage. F - insert and take out disks.",
	},
	"Disk Workbench" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 3, "Processor": 1, "Glass": 2, "Iron Gear": 2},
		Icon_Path = BUILDINGS_PATH + "DiskWorkbench/Disk Workbench.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "DiskWorkbench/disk_workbench.tscn",
		Description = "Set a disk filter: the disk then takes only those items. Sees the network items. F - open.",
	},
	# Cores — ядра; в каждом DataNetwork.PROCESSES_PER_CORE (4) процесса. Процесс занимают принтер и сканер,
	# пока работают. Процессоры мощнее — новые постройки с Cores 4, 8, 16 (позже — сервер со слотами под процессоры)
	"CPU" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 4, "Processor": 2, "Circuit": 2},
		Icon_Path = BUILDINGS_PATH + "CraftingCpu/Crafting CPU Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "CraftingCpu/crafting_cpu.tscn",
		Cores = 2,
		Description = "Dual-core: gives the network 2 cores of 4 processes. A printer or scanner uses one process while it works. 10 W.",
	},
	"Assembler" = {
		Stage = "manual",
		Category = "Production",
		Build_Cost = {"Iron Ingot": 2, "Copper Ingot": 1},
		Icon_Path = BUILDINGS_PATH + "Assembler/Assembler Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Assembler/assembler.tscn",
		Description = "Makes parts from ingots. Load it by hand or with robot arms. 20 W.",
	},
	"Advanced Assembler" = {
		Stage = "advanced",
		Category = "Production",
		Build_Cost = {"Steel Ingot": 4, "Motor": 2, "Blank Board": 3, "Processor": 1},
		Icon_Path = "res://Tiny Factory/Assets/Structures & Machines/Assembler_Machine_3.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(3, 2),
		Scene = BUILDINGS_PATH + "Assembler/advanced_assembler.tscn",
		Description = "6 circuits per gold ingot. 60 W.",
	},
	"Network Terminal" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 2, "Processor": 1, "Glass": 3},
		Icon_Path = BUILDINGS_PATH + "NetworkTerminal/Network Terminal Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "NetworkTerminal/network_terminal.tscn",
		Description = "Take and store items in the whole network from one place.",
	},
	# Ворота склада сети: только через них предметы уходят из сети (принтер) и попадают в неё (сканер).
	# Машины и ящики сами с сетью не связаны. Пока работают, занимают процесс CPU
	"Printer" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 2, "Circuit": 2, "Copper Wire": 4},
		Icon_Path = BUILDINGS_PATH + "Printer/Printer Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(2, 1),
		Scene = BUILDINGS_PATH + "Printer/printer.tscn",
		Description = "Prints the chosen item from network storage for arms to take. Uses a CPU process and 15 W while printing.",
	},
	"Scanner" = {
		Legacy_Network = true,
		Build_Cost = {"Steel Ingot": 2, "Circuit": 2, "Copper Wire": 4},
		Icon_Path = BUILDINGS_PATH + "Scanner/Scanner Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Size = Vector2i(2, 1),
		Scene = BUILDINGS_PATH + "Scanner/scanner.tscn",
		Description = "Digitizes items that arms bring into network storage. Uses a CPU process and 15 W while scanning.",
	},
}

# Ключ — уникальное название рецепта. Постройкам рецептов нет — они покупаются в меню построек (Build_Cost).
# Station — где делается: имя машины; "Hand" — ассемблер (исторически «руками»,
# ручного крафта больше нет), "Workbench" — верстак: базовые детали и снаряжение, медленно, без энергии.
# Name — как показывать (по умолчанию = ключ), Result (по умолчанию = ключ, "" — ничего),
# Amount (1), Time в секундах (0 — мгновенно), Power — сколько Вт даёт топливо в генераторе
var craftings: Dictionary = {
	# Старый верстак остаётся рабочим только в сохранениях.
	"Workbench Iron Gear" = {
		Station = "Workbench",
		Name = "Iron Gear",
		Result = "Iron Gear",
		Ingredients = {"Iron Ingot": 2},
		Time = 2.0,
	},
	"Workbench Copper Wire" = {
		Station = "Workbench",
		Name = "Copper Wire",
		Result = "Copper Wire",
		Ingredients = {"Copper Ingot": 1},
		Amount = 2,
		Time = 2.0,
	},
	"Workbench Circuit" = {
		Station = "Workbench",
		Name = "Circuit",
		Result = "Circuit",
		Ingredients = {"Copper Wire": 3, "Gold Ingot": 1},
		Time = 4.0,
	},
	"Copper Wire" = {
		Station = "Hand",
		Ingredients = {"Copper Ingot": 1},
		Amount = 2,
	},
	"Iron Gear" = {
		Station = "Hand",
		Ingredients = {"Iron Ingot": 2},
	},
	"Circuit" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 3, "Gold Ingot": 1},
	},
	"Blank Board" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 3, "Glass": 1},
		Amount = 3,
		Time = 4.0,
	},
	"Board Circuit" = {
		Name = "Circuit",
		Result = "Circuit",
		Station = "Hand",
		Ingredients = {"Blank Board": 3, "Gold Ingot": 1},
		Amount = 3,
		Time = 4.0,
	},
	"Batch Circuit" = {
		Name = "Circuit",
		Result = "Circuit",
		Station = "Advanced Assembler",
		Ingredients = {"Blank Board": 3, "Gold Ingot": 1},
		Amount = 6,
		Time = 7.0,
	},
	"Batch Processor" = {
		Name = "Processor",
		Result = "Processor",
		Station = "Advanced Assembler",
		Ingredients = {"Circuit": 2, "Gold Ingot": 1, "Blank Board": 1},
		Amount = 2,
		Time = 4.0,
	},
	"Batch Motor" = {
		Name = "Motor",
		Result = "Motor",
		Station = "Advanced Assembler",
		Ingredients = {"Copper Wire": 4, "Steel Ingot": 1, "Iron Gear": 1},
		Amount = 2,
		Time = 5.0,
	},
	"Processor" = {
		Station = "Hand",
		Ingredients = {"Circuit": 2, "Gold Ingot": 2, "Glass": 1},
	},
	"Data Disk 1K" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 1, "Circuit": 2, "Glass": 1},
	},
	"Data Disk 4K" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 2, "Processor": 1, "Gold Ingot": 2, "Glass": 1},
	},
	"Data Tape 16K" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 2, "Processor": 1, "Copper Wire": 8, "Iron Gear": 2},
	},
	"Motor" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 4, "Iron Ingot": 2, "Iron Gear": 1},
	},
	"Heating Coil" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 4, "Iron Ingot": 1, "Stone": 2},
	},
	# Топливо котла: Power — тепло в Вт, Time — сколько горит. Из угля вдвое больше энергии, чем в генераторе
	"Boiler Wood" = {
		Station = "Boiler",
		Name = "Burn Wood",
		Ingredients = {"Wood": 1},
		Result = "",
		Time = 4.0,
		Power = 120.0,
	},
	"Boiler Coal" = {
		Station = "Boiler",
		Name = "Burn Coal",
		Ingredients = {"Coal": 1},
		Result = "",
		Time = 20.0,
		Power = 120.0,
	},
	"Assemble Network Link" = {
		Station = "Hand",
		Name = "Network Link",
		Result = "Network Link",
		Ingredients = {"Processor": 2, "Glass": 2, "Steel Ingot": 1},
		Time = 5.0,
	},
	"Network Link" = {
		Station = "Workbench",
		Ingredients = {"Processor": 2, "Glass": 2, "Steel Ingot": 1},
		Time = 5.0,
	},

	"Copper Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Copper": 1},
		Time = 5.0,
	},
	"Tin Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Tin": 1},
		Time = 5.0,
	},
	"Iron Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Iron": 1},
		Time = 5.0,
	},
	"Gold Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Gold": 1},
		Time = 5.0,
	},
	"Bronze Ingot" = {
		Station = "Alloy Smelter",
		Ingredients = {"Copper Ingot": 3, "Tin Ingot": 1},
		Amount = 4,
		Time = 20.0,
	},
	"Copper Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Copper": 1},
		Result = "Copper Ingot",
		Amount = 1,
		Time = 5.0,
	},
	"Tin Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Tin": 1},
		Result = "Tin Ingot",
		Amount = 1,
		Time = 5.0,
	},
	"Iron Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Iron": 1},
		Result = "Iron Ingot",
		Amount = 1,
		Time = 5.0,
	},
	"Gold Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Gold": 1},
		Result = "Gold Ingot",
		Amount = 1,
		Time = 5.0,
	},
	"Glass" = {
		Station = "Stone Furnace",
		Ingredients = {"Sand": 1},
		Amount = 1,
		Time = 5.0,
	},

	"Electric Copper Ingot" = {
		Name = "Copper Ingot",
		Station = "Electric Furnace",
		Ingredients = {"Raw Copper": 1},
		Result = "Copper Ingot",
		Time = 2.5,
	},
	"Electric Tin Ingot" = {
		Name = "Tin Ingot",
		Station = "Electric Furnace",
		Ingredients = {"Raw Tin": 1},
		Result = "Tin Ingot",
		Time = 2.5,
	},
	"Electric Iron Ingot" = {
		Name = "Iron Ingot",
		Station = "Electric Furnace",
		Ingredients = {"Raw Iron": 1},
		Result = "Iron Ingot",
		Time = 2.5,
	},
	"Electric Gold Ingot" = {
		Name = "Gold Ingot",
		Station = "Electric Furnace",
		Ingredients = {"Raw Gold": 1},
		Result = "Gold Ingot",
		Time = 2.5,
	},
	"Electric Copper Dust" = {
		Name = "Copper Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Copper": 1},
		Result = "Copper Ingot",
		Time = 1.2,
	},
	"Electric Tin Dust" = {
		Name = "Tin Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Tin": 1},
		Result = "Tin Ingot",
		Time = 1.2,
	},
	"Electric Iron Dust" = {
		Name = "Iron Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Iron": 1},
		Result = "Iron Ingot",
		Time = 1.2,
	},
	"Electric Gold Dust" = {
		Name = "Gold Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Gold": 1},
		Result = "Gold Ingot",
		Time = 1.2,
	},
	"Electric Glass" = {
		Name = "Glass",
		Station = "Electric Furnace",
		Ingredients = {"Sand": 1},
		Result = "Glass",
		Time = 2.5,
	},
	"Steel Ingot" = {
		Station = "Alloy Smelter",
		Ingredients = {"Iron Ingot": 2, "Coal": 1},
		Time = 10.0,
	},

	"Crushed Copper" = {
		Station = "Crusher",
		Ingredients = {"Raw Copper": 1},
		Amount = 2,
		Time = 2.5,
	},
	"Crushed Tin" = {
		Station = "Crusher",
		Ingredients = {"Raw Tin": 1},
		Amount = 2,
		Time = 2.5,
	},
	"Crushed Iron" = {
		Station = "Crusher",
		Ingredients = {"Raw Iron": 1},
		Amount = 2,
		Time = 2.5,
	},
	"Crushed Gold" = {
		Station = "Crusher",
		Ingredients = {"Raw Gold": 1},
		Amount = 2,
		Time = 2.5,
	},
	"Sand" = {
		Station = "Crusher",
		Ingredients = {"Stone": 1},
		Time = 1.5,
	},

	"Burn Wood" = {
		Station = "Burner Generator",
		Ingredients = {"Wood": 1},
		Result = "",
		Time = 8.0,
		Power = 40.0,
	},
	"Burn Coal" = {
		Station = "Burner Generator",
		Ingredients = {"Coal": 1},
		Result = "",
		Time = 30.0,
		Power = 40.0,
	},
}

# Улучшения машин: предмет ставится в машину из её меню и возвращается при разборке.
# Machines — каким постройкам подходит, Max — сколько штук, Speed и Power — прибавка
# скорости и потребления за штуку
var upgrades: Dictionary = {
	"Motor" = {
		Machines = ["Crusher", "Electric Drill", "Assembler", "Advanced Assembler"],
		Max = 2,
		Speed = 0.5,
		Power = 0.5,
	},
	"Heating Coil" = {
		Machines = ["Electric Furnace", "Alloy Smelter"],
		Max = 2,
		Speed = 0.5,
		Power = 0.5,
	},
}

func get_upgrades_for(machine_item: String) -> Array[String]:
	var result: Array[String] = []
	for upgrade in upgrades:
		if upgrades[upgrade]["Machines"].has(machine_item):
			result.append(upgrade)
	return result

# Кеш держит ссылки на иконки: текстура, загруженная прямо в _draw(),
# освобождается раньше, чем кадр отрисуется, и рисуется белым квадратом
var icon_cache: Dictionary[String, Texture2D] = {}

# Вкладки меню построек (UI/BuildMenu): название, иконка-постройка и белый значок темы (UiIcons;
# если такого значка нет — на вкладке иконка постройки). Постройка попадает во вкладку по своему Category
var build_categories: Array = [
	["Mining", "Electric Drill", "mining"],
	["Logistics", "Conveyor Belt", "logistics"],
	["Production", "Stone Furnace", "production"],
	["Power", "Burner Generator", "energy"],
	["Base", "Storage Crate", "base"],
]

# Эры по порядку (docs/DESIGN.md, модуль Progression). Эра открыта, когда игрок хоть раз получил её
# Unlock_Item или уже поставил её постройку; без Unlock_Item — с начала игры.
# Постройка или предмет попадает в эру полем Stage; без Stage — открыт всегда
var stages: Array[Dictionary] = [
	{Id = "manual", Name = "Manual"},
	{Id = "steam", Name = "Steam", Unlock_Item = "Bronze Ingot"},
	{Id = "industrial", Name = "Industrial", Unlock_Item = "Iron Gear"},
	{Id = "advanced", Name = "Advanced Industry", Unlock_Item = "Processor"},
]

# Открыт ли предмет игроку (эры). Решает модуль Progression; без него открыто всё
func is_item_open(item: String) -> bool:
	var data: Dictionary = items.get(item, {})
	if data.get("Legacy", false) or data.get("Legacy_Network", false):
		return false
	var progression: Node = get_tree().get_first_node_in_group("progression")
	return progression == null or progression.is_item_open(item)

# У доступного продукта могут быть способы с деталями более позднего этапа.
func is_recipe_open(recipe: String) -> bool:
	if not is_item_open(get_recipe_result(recipe)):
		return false
	for ingredient in craftings[recipe]["Ingredients"]:
		if not is_item_open(ingredient):
			return false
	return true

# Цена постройки материалами (Build_Cost). Пустая — постройку не купить
# (саженец ставится только из кармана)
func get_build_cost(item: String) -> Dictionary:
	return items.get(item, {}).get("Build_Cost", {})

# Сколько клеток занимает постройка: Size (машины пака — по своей картинке: низ стоит на клетках,
# верхние 16 пикселей свисают), а без него лента, рука, провод, труба и саженец — одну клетку,
# остальные постройки — 2x2 (их картинки рисовались под клетку 32)
func get_building_size(item: String) -> Vector2i:
	var data: Dictionary = items[item]
	if data.has("Size"):
		return data["Size"]
	return Vector2i.ONE if data.get("Walkable", false) or data.get("Directional", false) else Vector2i(2, 2)

func get_item_icon(item: String) -> Texture2D:
	if not icon_cache.has(item):
		var icon_path = items.get(item, {}).get("Icon_Path")
		if icon_path and ResourceLoader.exists(icon_path):
			icon_cache[item] = load(icon_path)
		else:
			icon_cache[item] = load(PLACEHOLDER_ICON)
	return icon_cache[item]

# Предметы из сохранения без тех, которых больше нет в игре (медный провод, Servo)
func known_items(saved: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for saved_item in saved:
		var item: String = get_current_name(saved_item)
		if items.has(item):
			result[item] = saved[saved_item]
	return result

# Предметы, переименованные после выхода старых сохранений: старое имя -> нынешнее
var renamed_items: Dictionary[String, String] = {
	"Crafting CPU": "CPU",
}

func get_current_name(item: String) -> String:
	return renamed_items.get(item, item)

# Плитка объекта из старого сохранения -> нынешний вид того же объекта (Old_Atlas_Coords), иначе та же плитка
func update_object_tile(coords: Vector2i) -> Vector2i:
	for object in objects:
		if objects[object].get("Old_Atlas_Coords", []).has(coords):
			return objects[object]["Atlas_Coords"].pick_random()
	return coords

func get_recipe_result(recipe: String) -> String:
	return craftings[recipe].get("Result", recipe)

func get_recipe_amount(recipe: String) -> int:
	return craftings[recipe].get("Amount", 1)

# Иконка результата, а для топлива — иконка сжигаемого предмета
func get_recipe_icon(recipe: String) -> Texture2D:
	var result: String = get_recipe_result(recipe)
	if result == "":
		result = craftings[recipe]["Ingredients"].keys()[0]
	return get_item_icon(result)

func get_recipe_name(recipe: String) -> String:
	return craftings[recipe].get("Name", recipe)

func get_recipe_title(recipe: String) -> String:
	var amount: int = get_recipe_amount(recipe)
	return get_recipe_name(recipe) if amount == 1 else "%s x%d" % [get_recipe_name(recipe), amount]
