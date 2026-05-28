extends Node

var objects: Dictionary = {
	"Tree" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Wood",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(0, 0), Vector2i(0, 1)],
	},
	"Rock" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Stone",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(0, 2), Vector2i(0, 3)],
	},
	"Coal Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Coal",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(1, 2), Vector2i(1, 3)],
	},
	"Copper Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Raw Copper",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(2, 2), Vector2i(2, 3)],
	},
	"Tin Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Raw Tin",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(3, 2), Vector2i(3, 3)], 
	},
	"Iron Ore" = {
		Icon_Path = null,
		Health = 9,
		Drop = "Raw Iron",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(4, 2), Vector2i(4, 3)],
	},
	"Gold Ore" = {
		Icon_Path = null,
		Health = 11,
		Drop = "Raw Gold",
		Drop_Amount = [1, 30],
		Atlas_Coords = [Vector2i(5, 2), Vector2i(5, 3)],
	},
}

var items: Dictionary = {
	"Wood" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Wood/Wood.png",
		Is_Fuel = true,
		Stacksize = 100,
		Type = "Material",
	},
	"Stone" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Stone/Stone.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
	},
	"Coal" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Ores/Coal.png",
		Is_Fuel = true,
		Stacksize = 100,
		Type = "Material",
	},
	"Raw Copper" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Ores/Raw/Raw Copper.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
	},
	"Raw Tin" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Ores/Raw/Raw Tin.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
	},
	"Raw Iron" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Ores/Raw/Raw Iron.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
	},
	"Raw Gold" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Ores/Raw/Raw Gold.png",
		Is_Fuel = false,
		Stacksize = 100,
		Type = "Material",
	},
}

var craftings: Dictionary = {
	"Backpack" = {
		Recipe = {
			Ingredient_1 = {
				Item = items["Wood"],
				Amount = 12,
			}
		},
		Type = "Equipment",
		Stats = {
			Add_Slots = 4,
		},
	}
}