class_name WorldConfig
extends RefCounted

const SIZE_SMALL := Vector2i(256, 256)
const SIZE_MEDIUM := Vector2i(384, 384)
const SIZE_DEFAULT := Vector2i(384, 384)
const SIZE_LARGE := Vector2i(512, 512)

const SIZES: Dictionary = {
	"small": SIZE_SMALL,
	"medium": SIZE_MEDIUM,
	"large": SIZE_LARGE,
}

const BORDER: int = 8
const SEA_MARGIN: int = 40
const SPAWN_CLEAR_RADIUS: int = 12

const RESERVE_LOW: int = 4000
const RESERVE_NORMAL: int = 7000
const RESERVE_HIGH: int = 12000
const RESERVE_INFINITE: int = -1

const DENSITY_MULTIPLIERS: Dictionary = {
	"low": 0.7,
	"normal": 1.0,
	"high": 1.3,
}

const SIZE_MULTIPLIERS: Dictionary = {
	"small": 0.7,
	"normal": 1.0,
	"high": 1.3,
}

const FOREST_MULTIPLIERS: Dictionary = {
	"low": 0.5,
	"normal": 1.0,
	"high": 1.5,
}

const DEPOSITS: Dictionary = {
	"Iron Deposit": {
		"count": 9,
		"patch_size": [10, 20],
		"color": Color("708090"),
	},
	"Copper Deposit": {
		"count": 8,
		"patch_size": [10, 20],
		"color": Color("d2691e"),
	},
	"Coal Deposit": {
		"count": 7,
		"patch_size": [10, 20],
		"color": Color("333333"),
	},
	"Stone Deposit": {
		"count": 6,
		"patch_size": [10, 20],
		"color": Color("a9a9a9"),
	},
	"Tin Deposit": {
		"count": 4,
		"patch_size": [10, 18],
		"color": Color("b0c4de"),
	},
	"Gold Deposit": {
		"count": 3,
		"patch_size": [10, 16],
		"color": Color("ffd700"),
	},
}
