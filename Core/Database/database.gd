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
		Drop_Amount = [1, 30],
		Bonus_Drop = "Sapling",
		Bonus_Amount = [0, 2],
		Atlas_Coords = [Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(5, 0)],
	},
	"Rock" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Stone",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(0, 0), Vector2i(1, 0)],
		Old_Atlas_Coords = [Vector2i(2, 0)],
	},
	"Coal Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Coal",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(3, 4)],
		Old_Atlas_Coords = [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
	},
	"Copper Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Raw Copper",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(2, 4)],
		Old_Atlas_Coords = [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)],
	},
	"Tin Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Raw Tin",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(1, 4)],
	},
	"Iron Ore" = {
		Icon_Path = null,
		Health = 9,
		Drop = "Raw Iron",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(4, 4)],
		Old_Atlas_Coords = [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)],
	},
	"Gold Ore" = {
		Icon_Path = null,
		Health = 11,
		Drop = "Raw Gold",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(0, 4)],
	},
}

# Залежи на земле, как в Factorio (слой World/Deposits): бур на них добывает Drop, пока на клетке
# не кончится Amount; руками не добываются. Boulder — глыба той же руды: генератор кладёт её поверх
# части залежи, а в старых сохранениях под каждой такой глыбой появляется залежь. Atlas — левая
# верхняя плитка набора 3x3 в World/Deposits/Art/TF_Deposits.png (tools/tf_deposits.gd)
var deposits: Dictionary = {
	"Stone Deposit" = {Drop = "Stone", Amount = 1000, Boulder = "Rock", Atlas = Vector2i(0, 0)},
	"Coal Deposit" = {Drop = "Coal", Amount = 1000, Boulder = "Coal Ore", Atlas = Vector2i(3, 0)},
	"Iron Deposit" = {Drop = "Raw Iron", Amount = 1000, Boulder = "Iron Ore", Atlas = Vector2i(6, 0)},
	"Copper Deposit" = {Drop = "Raw Copper", Amount = 1000, Boulder = "Copper Ore", Atlas = Vector2i(9, 0)},
	"Tin Deposit" = {Drop = "Raw Tin", Amount = 1000, Boulder = "Tin Ore", Atlas = Vector2i(12, 0)},
	"Gold Deposit" = {Drop = "Raw Gold", Amount = 1000, Boulder = "Gold Ore", Atlas = Vector2i(15, 0)},
}

# Залежь, глыбы которой — этот объект, или ""
func get_boulder_deposit(object: String) -> String:
	for deposit in deposits:
		if deposits[deposit]["Boulder"] == object:
			return deposit
	return ""

# Type: Material, Component, Equipment, Building
# Building: Scene — сцена постройки, Place_On = "Deposit" — ставится только на залежь (Database.deposits),
# Walkable — не мешает ходить (провода), Cable — провод, число — уровень (протяжкой провод
# заменяет только провод уровнем ниже), Pipe — труба для жидкостей, Place_On = "Shore" — только на берегу
var items: Dictionary = {
	"Wood" = {
		Icon_Path = ITEMS_PATH + "Wood/Wood.png",
		Is_Fuel = true,
		Stacksize = 100,
		Type = "Material",
		Description = "Fuel for generators. Grows on trees.",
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
		Stacksize = 100,
		Type = "Material",
		Description = "Burns long and hot. Needed for smelting.",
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
		Description = "Smelted copper. Drawn into wire for circuits, coils and data cables.",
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
		Description = "For solar panels, screens and fiber cables.",
	},
	"Steel Ingot" = {
		Icon_Path = ITEMS_PATH + "Ingots/Steel Ingot.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
		Description = "Iron hardened with coal. Frames for advanced machines.",
	},
	"Processor" = {
		Icon_Path = ITEMS_PATH + "Components/Processor.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Logic core for data network devices.",
	},
	"Blank Pattern" = {
		Icon_Path = ITEMS_PATH + "Components/Blank Pattern.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Encode a recipe into it (Encode in a crafting menu linked to the network) for autocrafting.",
	},
	# Диски сети: склад — это они, накопитель только держит 4 штуки. Disk_Types и Disk_Items — лимиты,
	# Disk_Color — наклейка в слоте накопителя. Диск с содержимым — отдельный предмет (disk_manager.gd)
	"Data Disk 1K" = {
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
		Icon_Path = ITEMS_PATH + "Components/Motor.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Upgrade for crushers, drills and assemblers: +50% speed and +50% power per motor, up to 2.",
	},
	"Heating Coil" = {
		Icon_Path = ITEMS_PATH + "Components/Heating Coil.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Electric furnace upgrade: +50% speed and +50% power per coil, up to 2.",
	},
	"Bellows" = {
		Icon_Path = ITEMS_PATH + "Components/Bellows.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Component",
		Description = "Stone furnace upgrade: blows air into the fire, +50% speed per bellows, up to 2.",
	},
	"Conveyor Belt" = {
		Icon_Path = BUILDINGS_PATH + "Conveyor/Conveyor Belt Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Conveyor/conveyor.tscn",
		Walkable = true,
		Conveyor = true,
		Directional = true,
		Description = "Carries items. R - turn, hold LMB to lay a line: it turns by itself. A belt pointing into a crate fills it. Machines don't use belts - robot arms load and unload them; only a drill drops ore onto the belt under its chute.",
	},
	"Robot Arm" = {
		Icon_Path = BUILDINGS_PATH + "RobotArm/Robot Arm Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "RobotArm/robot_arm.tscn",
		Directional = true,
		Description = "Takes an item from behind and puts it in front - only what the target can use. Unloads crates, feeds machines from any side. R - turn, F - keep amount. 5 W while moving.",
	},
	"Pipe" = {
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
		Stats = {
			Add_Slots = 4,
		},
		Description = "Equips instantly. +4 item types in the inventory.",
	},
	"Network Link" = {
		Icon_Path = ITEMS_PATH + "Equipment/Network Link/Network Link.png",
		Is_Fuel = false,
		Stacksize = 1,
		Type = "Equipment",
		Slot = "Wrist",
		Description = "Wrist terminal. Near a Wireless Access Point crafting takes items from the network, T opens network storage.",
	},
	"Beacon" = {
		Icon_Path = BUILDINGS_PATH + "Beacon/Beacon Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Beacon/beacon.tscn",
		Description = "Marker: arrow at the screen edge and an icon on the map (M). F - pick icon and color.",
	},
	"Storage Crate" = {
		Icon_Path = BUILDINGS_PATH + "StorageCrate/Storage Crate.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "StorageCrate/storage_crate.tscn",
		Description = "Holds 8 item types, up to 800 items. Store and take by clicking.",
	},
	"Stone Furnace" = {
		Icon_Path = BUILDINGS_PATH + "StoneFurnace/Stone Furnace Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "StoneFurnace/stone_furnace.tscn",
		Description = "Smelts ores and alloys. Needs coal, no power.",
	},
	"Burner Generator" = {
		Icon_Path = BUILDINGS_PATH + "BurnerGenerator/Burner Generator Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "BurnerGenerator/burner_generator.tscn",
		Description = "Burns wood or coal. Gives up to 40 W to the power grid: every machine gets it, no wires needed.",
	},
	"Crusher" = {
		Icon_Path = BUILDINGS_PATH + "Crusher/Crusher Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Crusher/crusher.tscn",
		Description = "Crushes raw ore into dust: double ingots. Uses 30 W.",
	},
	"Electric Drill" = {
		Icon_Path = BUILDINGS_PATH + "ElectricDrill/Electric Drill Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "ElectricDrill/electric_drill.tscn",
		Place_On = "Deposit",
		Mirror = true,
		Chute = true,
		Description = "Place on a rock or ore. Mines it forever and drops the ore onto a belt under its chute. R - mirror. Uses 20 W.",
	},
	"Sapling" = {
		Icon_Path = ITEMS_PATH + "Sapling/Sapling.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Sapling/sapling.tscn",
		Walkable = true,
		Description = "Plant it on grass. Grows into a tree in about a minute and a half.",
	},
	"Electric Furnace" = {
		Icon_Path = BUILDINGS_PATH + "ElectricFurnace/Electric Furnace Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "ElectricFurnace/electric_furnace.tscn",
		Description = "Smelts without coal and twice as fast. Makes steel. Uses 40 W.",
	},
	"Battery" = {
		Icon_Path = BUILDINGS_PATH + "Battery/Battery Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Battery/battery.tscn",
		Description = "Stores 6 kJ of spare power and gives it back when generators fall short.",
	},
	"Solar Panel" = {
		Icon_Path = BUILDINGS_PATH + "SolarPanel/Solar Panel Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "SolarPanel/solar_panel.tscn",
		Description = "Free 10 W forever. No fuel needed.",
	},
	"Data Cable" = {
		Icon_Path = BUILDINGS_PATH + "DataCable/Data Cable Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "DataCable/data_cable.tscn",
		Walkable = true,
		Cable = 2,
		Description = "Fiber cable: carries data. Lay it under machines and storage to link them into a network.",
	},
	"Network Core" = {
		Icon_Path = BUILDINGS_PATH + "NetworkCore/Network Core Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "NetworkCore/network_core.tscn",
		Description = "Brain of the data network. Needs 10 W, without it the network is offline.",
	},
	"Storage Drive" = {
		Icon_Path = BUILDINGS_PATH + "StorageDrive/Storage Drive.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "StorageDrive/storage_drive.tscn",
		Description = "Holds 4 storage disks: the disks are the network storage. F - insert and take out disks.",
	},
	"Disk Workbench" = {
		Icon_Path = BUILDINGS_PATH + "DiskWorkbench/Disk Workbench.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "DiskWorkbench/disk_workbench.tscn",
		Description = "Set a disk filter: the disk then takes only those items. Sees the items of its network. F - open.",
	},
	"Pattern Provider" = {
		Icon_Path = BUILDINGS_PATH + "PatternProvider/Pattern Provider.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "PatternProvider/pattern_provider.tscn",
		Description = "Holds 9 encoded patterns for the network. F - list and remove patterns.",
	},
	"Crafting CPU" = {
		Icon_Path = BUILDINGS_PATH + "CraftingCpu/Crafting CPU Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "CraftingCpu/crafting_cpu.tscn",
		Description = "Runs one autocraft order at a time: plans the chain and hands jobs to machines. 10 W.",
	},
	"Assembler" = {
		Icon_Path = BUILDINGS_PATH + "Assembler/Assembler Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "Assembler/assembler.tscn",
		Description = "Powered workbench: makes hand recipes (gears, wire, circuits) for autocrafting. 20 W.",
	},
	"Wireless Access Point" = {
		Icon_Path = BUILDINGS_PATH + "WirelessAccessPoint/Wireless Access Point Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "WirelessAccessPoint/wireless_access_point.tscn",
		Range = 32,
		Description = "Antenna for the Network Link. Covers 32 cells around it. Needs a data cable under it.",
	},
	"Network Terminal" = {
		Icon_Path = BUILDINGS_PATH + "NetworkTerminal/Network Terminal Icon.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Building",
		Scene = BUILDINGS_PATH + "NetworkTerminal/network_terminal.tscn",
		Description = "Take and store items in the whole network from one place.",
	},
}

# Ключ — уникальное название рецепта. Station: "Hand" — ручной крафт (C), иначе имя машины.
# Name — как показывать (по умолчанию = ключ), Result (по умолчанию = ключ, "" — ничего),
# Amount (1), Time в секундах (0 — мгновенно), Power — сколько Вт даёт топливо в генераторе
var craftings: Dictionary = {
	"Backpack" = {
		Station = "Hand",
		Ingredients = {"Wood": 12},
	},
	"Stone Furnace" = {
		Station = "Hand",
		Ingredients = {"Stone": 12},
	},
	"Beacon" = {
		Station = "Hand",
		Ingredients = {"Wood": 4, "Stone": 4},
	},
	"Storage Crate" = {
		Station = "Hand",
		Ingredients = {"Wood": 20},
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
	"Burner Generator" = {
		Station = "Hand",
		Ingredients = {"Stone Furnace": 1, "Iron Gear": 2, "Copper Wire": 4},
	},
	"Crusher" = {
		Station = "Hand",
		Ingredients = {"Stone": 10, "Bronze Ingot": 4, "Iron Gear": 2, "Circuit": 1},
	},
	"Electric Drill" = {
		Station = "Hand",
		Ingredients = {"Bronze Ingot": 4, "Iron Gear": 3, "Circuit": 1},
	},
	"Electric Furnace" = {
		Station = "Hand",
		Ingredients = {"Stone Furnace": 1, "Bronze Ingot": 4, "Copper Wire": 6, "Circuit": 2},
	},
	"Battery" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 3, "Copper Wire": 4, "Coal": 5, "Circuit": 1},
	},
	"Solar Panel" = {
		Station = "Hand",
		Ingredients = {"Glass": 3, "Iron Ingot": 2, "Copper Wire": 4, "Circuit": 1},
	},
	"Processor" = {
		Station = "Hand",
		Ingredients = {"Circuit": 2, "Gold Ingot": 2, "Glass": 1},
	},
	"Data Cable" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 2, "Glass": 1},
		Amount = 4,
	},
	"Network Core" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 4, "Processor": 2, "Glass": 2},
	},
	"Storage Drive" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 4, "Processor": 1, "Iron Gear": 2},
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
	"Disk Workbench" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 3, "Processor": 1, "Glass": 2, "Iron Gear": 2},
	},
	"Network Terminal" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 2, "Processor": 1, "Glass": 3},
	},
	"Wireless Access Point" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 2, "Processor": 1, "Copper Wire": 4, "Glass": 1},
	},
	"Blank Pattern" = {
		Station = "Hand",
		Ingredients = {"Glass": 1, "Copper Wire": 2},
	},
	"Motor" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 4, "Iron Ingot": 2, "Iron Gear": 1},
	},
	"Heating Coil" = {
		Station = "Hand",
		Ingredients = {"Copper Wire": 4, "Iron Ingot": 1, "Stone": 2},
	},
	"Bellows" = {
		Station = "Hand",
		Ingredients = {"Wood": 6, "Iron Ingot": 1},
	},
	"Conveyor Belt" = {
		Station = "Hand",
		Ingredients = {"Iron Ingot": 1, "Iron Gear": 1},
		Amount = 4,
	},
	"Robot Arm" = {
		Station = "Hand",
		Ingredients = {"Iron Ingot": 1, "Iron Gear": 2, "Copper Wire": 2},
	},
	"Pipe" = {
		Station = "Hand",
		Ingredients = {"Iron Ingot": 1},
		Amount = 2,
	},
	"Water Pump" = {
		Station = "Hand",
		Ingredients = {"Pipe": 2, "Iron Gear": 2, "Stone": 6},
	},
	"Boiler" = {
		Station = "Hand",
		Ingredients = {"Stone Furnace": 1, "Bronze Ingot": 4, "Pipe": 2},
	},
	"Steam Turbine" = {
		Station = "Hand",
		Ingredients = {"Iron Gear": 4, "Bronze Ingot": 4, "Copper Wire": 8, "Pipe": 2},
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
	"Pattern Provider" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 2, "Processor": 1, "Glass": 2},
	},
	"Crafting CPU" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 4, "Processor": 2, "Circuit": 2},
	},
	"Assembler" = {
		Station = "Hand",
		Ingredients = {"Steel Ingot": 3, "Processor": 1, "Iron Gear": 4, "Circuit": 1},
	},
	"Network Link" = {
		Station = "Hand",
		Ingredients = {"Processor": 2, "Glass": 2, "Steel Ingot": 1},
	},

	"Copper Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Copper": 2, "Coal": 1},
		Amount = 2,
		Time = 4.0,
	},
	"Tin Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Tin": 2, "Coal": 1},
		Amount = 2,
		Time = 4.0,
	},
	"Iron Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Iron": 2, "Coal": 1},
		Amount = 2,
		Time = 5.0,
	},
	"Gold Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Raw Gold": 2, "Coal": 1},
		Amount = 2,
		Time = 5.0,
	},
	"Bronze Ingot" = {
		Station = "Stone Furnace",
		Ingredients = {"Copper Ingot": 3, "Tin Ingot": 1},
		Amount = 4,
		Time = 6.0,
	},
	"Copper Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Copper": 2, "Coal": 1},
		Result = "Copper Ingot",
		Amount = 2,
		Time = 3.0,
	},
	"Tin Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Tin": 2, "Coal": 1},
		Result = "Tin Ingot",
		Amount = 2,
		Time = 3.0,
	},
	"Iron Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Iron": 2, "Coal": 1},
		Result = "Iron Ingot",
		Amount = 2,
		Time = 4.0,
	},
	"Gold Ingot (Dust)" = {
		Station = "Stone Furnace",
		Ingredients = {"Crushed Gold": 2, "Coal": 1},
		Result = "Gold Ingot",
		Amount = 2,
		Time = 4.0,
	},
	"Glass" = {
		Station = "Stone Furnace",
		Ingredients = {"Sand": 2, "Coal": 1},
		Amount = 2,
		Time = 4.0,
	},

	"Electric Copper Ingot" = {
		Name = "Copper Ingot",
		Station = "Electric Furnace",
		Ingredients = {"Raw Copper": 1},
		Result = "Copper Ingot",
		Time = 2.0,
	},
	"Electric Tin Ingot" = {
		Name = "Tin Ingot",
		Station = "Electric Furnace",
		Ingredients = {"Raw Tin": 1},
		Result = "Tin Ingot",
		Time = 2.0,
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
		Time = 1.5,
	},
	"Electric Tin Dust" = {
		Name = "Tin Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Tin": 1},
		Result = "Tin Ingot",
		Time = 1.5,
	},
	"Electric Iron Dust" = {
		Name = "Iron Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Iron": 1},
		Result = "Iron Ingot",
		Time = 2.0,
	},
	"Electric Gold Dust" = {
		Name = "Gold Ingot (Dust)",
		Station = "Electric Furnace",
		Ingredients = {"Crushed Gold": 1},
		Result = "Gold Ingot",
		Time = 2.0,
	},
	"Electric Glass" = {
		Name = "Glass",
		Station = "Electric Furnace",
		Ingredients = {"Sand": 1},
		Result = "Glass",
		Time = 2.0,
	},
	"Steel Ingot" = {
		Station = "Electric Furnace",
		Ingredients = {"Iron Ingot": 2, "Coal": 1},
		Time = 6.0,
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
		Time = 3.0,
	},
	"Crushed Gold" = {
		Station = "Crusher",
		Ingredients = {"Raw Gold": 1},
		Amount = 2,
		Time = 3.0,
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
		Machines = ["Crusher", "Electric Drill", "Assembler"],
		Max = 2,
		Speed = 0.5,
		Power = 0.5,
	},
	"Heating Coil" = {
		Machines = ["Electric Furnace"],
		Max = 2,
		Speed = 0.5,
		Power = 0.5,
	},
	"Bellows" = {
		Machines = ["Stone Furnace"],
		Max = 2,
		Speed = 0.5,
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
	for item in saved:
		if items.has(item):
			result[item] = saved[item]
	return result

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
