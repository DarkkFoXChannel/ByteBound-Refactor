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

# Месторождения: 10-20 жил (тайлов) на одно месторождение
const DEPOSITS: Dictionary = {
	"Iron Deposit": {
		"count": 9,
		"patch_size": [10, 20],
	},
	"Copper Deposit": {
		"count": 8,
		"patch_size": [10, 20],
	},
	"Coal Deposit": {
		"count": 7,
		"patch_size": [10, 20],
	},
	"Stone Deposit": {
		"count": 6,
		"patch_size": [10, 20],
	},
	"Tin Deposit": {
		"count": 4,
		"patch_size": [10, 18],
	},
	"Gold Deposit": {
		"count": 3,
		"patch_size": [10, 16],
	},
}
