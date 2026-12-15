extends RefCounted

const ID: StringName = &"lucky_dice"
const TITLE := "幸运骰子"
const MOVE_BONUS := 0.09
const MOVE_DURATION := 3.0
const ENERGY_FRACTION := 0.04
const GOLD_MULTIPLIER := 1.05
const MAGIC_RECOVERY := 2
const DESCRIPTIONS := [
	"无事发生", "恢复 2 点魔力", "移速 +9%，持续 3 秒",
	"大招能量 +4%", "本次金币收益 +5%", "同时获得 2～5 的全部效果"
]

static func description() -> String:
	return "客人接受一道菜后掷骰。\n1：无事发生\n2：恢复 2 点魔力\n3：移速 +9%，持续 3 秒\n4：大招能量 +4%\n5：本次金币收益 +5%\n6：同时获得 2～5 的效果，不翻倍。"

static func effects(face: int) -> Dictionary:
	return {"magic": face in [2, 6], "move": face in [3, 6], "energy": face in [4, 6], "gold": face in [5, 6]}
