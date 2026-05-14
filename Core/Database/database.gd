extends Node

var objects = {
	"Tree" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Wood",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(0, 0)],
	},
	"Rock" = {
		Icon_Path = null,
		Health = 5,
		Drop = "Stone",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(0, 2), Vector2i(0, 3)],
	},
	"Coal Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Coal",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(1, 2), Vector2i(1, 3)],
	},
	"Copper Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Copper Scrap",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(2, 2), Vector2i(2, 3)],
	},
	"Tin Ore" = {
		Icon_Path = null,
		Health = 7,
		Drop = "Tin Scrap",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(3, 2), Vector2i(3, 3)], 
	},
	"Iron Ore" = {
		Icon_Path = null,
		Health = 9,
		Drop = "Iron Scrap",
		Drop_Amount = [1, 3],
		Atlas_Coords = [null, null],#Vector2i(4, 2),
	},
	"Gold Ore" = {
		Icon_Path = null,
		Health = 11,
		Drop = "Gold Scrap",
		Drop_Amount = [1, 3],
		Atlas_Coords = [Vector2i(4, 2), Vector2i(4, 3)]#Vector2i(5, 2), 
	},
}

var items = {
	"Wood" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Wood/Wood.png",
		Is_Fuel = true,
		Stacksize = 100,
	},
	"Stone" = {
		Icon_Path = "res://Entities/Objects/Resources/Items/Stone/Stone.png",
		Is_Fuel = false,
		Stacksize = 100,
	},
	"Coal" = {
		Icon_Path = null,
		Is_Fuel = true,
		Stacksize = 100,
	},
	"Copper Scrap" = {
		Icon_Path = null,
		Is_Fuel = false,
		Stacksize = 100,
	},
	"Tin Scrap" = {
		Icon_Path = null,
		Is_Fuel = false,
		Stacksize = 100,
	},
	"Iron Scrap" = {
		Icon_Path = null,
		Is_Fuel = false,
		Stacksize = 100,
	},
	"Gold Scrap" = {
		Icon_Path = null,
		Is_Fuel = false,
		Stacksize = 100,
	},
}
