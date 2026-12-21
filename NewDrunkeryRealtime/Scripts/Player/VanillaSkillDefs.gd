extends RefCounted

const CHARACTER: StringName = &"vanilla"
const SMALL: StringName = &"vanilla_revelation"
const BIG: StringName = &"vanilla_feast"
const THRESHOLDS: Array[int] = [140, 350, 650, 850, 1050, 1250, 1500]
const STAGES: Array[String] = ["每日刷新 +1，经验 +25%", "魔力上限 +2", "总工作速度 +20%", "总移动速度 +15%", "自然魔力恢复速度 +20%", "小技能魔力消耗 −1", "大招能量获取 +50%"]
const CARDS: Array[String] = ["雷击", "御定菜单", "重新点菜", "神赐食材", "瞬间工作"]
const CARD_DETAILS: Array[String] = [
	"按住瞄准，WASD 移动落点，松开释放；400%攻击，半径1.5格。",
	"指定菜单中的一种类别；下次本人上菜匹配时，金币与经验 +20%。",
	"面向已接单的普通客人，换成另一道菜，恢复30%最大耐心。",
	"获得当前菜单需要的一份食材；做成的首道菜金币与经验 +20%。",
	"10秒内下一次读条立即完成；完成时支付10金币 + 每节省1秒5金币。"
]
const ENHANCED_DETAILS: Array[String] = [
	"700%攻击，半径2.5格；击杀额外 +6神力，本次至多18。",
	"匹配类别时金币与经验 +35%，并获得15神力。",
	"恢复50%最大耐心；25秒内为该客人上菜，获得15神力。",
	"菜品收益 +30%；35秒内制作并上菜时改为 +50%，并获得20神力。",
	"实际扣除的金币每5枚获得1神力，本次至多10。"
]

static func is_vanilla(id: StringName) -> bool:
	return String(id).begins_with("vanilla_")

static func small_definition(id: StringName = SMALL) -> Dictionary:
	var index := small_index(id)
	return {"id": id, "name": "神力乍现" if index == 0 else ("万象神权" if index == 6 else CARDS[index - 1]), "cost": 2, "cooldown": 6.0,
		"detail": "五种神力每轮各出现一次，成功释放后轮换；失败不消耗。" if index == 0 else ("保留随机，全部神力强化；达成各自条件额外获得神力。" if index == 6 else ENHANCED_DETAILS[index - 1])}

static func small_index(id: StringName) -> int:
	return clampi(String(id).trim_prefix("vanilla_small_").to_int(), 0, 6) if id != SMALL else 0

static func big_index(id: StringName) -> int:
	return clampi(String(id).trim_prefix("vanilla_big_").to_int(), 0, 6) if id != BIG else 0

static func big_definition(id: StringName = BIG) -> Dictionary:
	var index := big_index(id)
	var names := ["宴会时间", "信仰盛宴", "神力回流", "黄金宴席", "宾主尽欢", "长夜欢宴", "领悟之宴"]
	var details := ["16秒内全队上菜金币与经验 +25%；本人上菜 +8神力，队友上菜 +4。", "宴会额外神力翻倍：本人16，队友8。", "每获得8点宴会额外神力回复1魔力，本次至多6。", "16秒内仅金币收益 +80%。", "持续6秒；所有客人耐心和耐心归零后的惩罚计时停滞。", "持续40秒，收益从 +5%起，每次上菜后 +4%，至多65%。", "16秒内仅经验收益 +80%。"]
	return {"id": id, "name": names[index], "duration": 6.0 if index == 4 else (40.0 if index == 5 else 16.0), "detail": details[index]}

static func options(kind: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(1, 7):
		result.append(small_definition(StringName("vanilla_small_%d" % i)) if kind == &"small" else big_definition(StringName("vanilla_big_%d" % i)))
	return result

static func icon_path(card: int) -> String:
	return "res://ArtResource/UI/vanilla_%d.svg" % clampi(card, 0, 5)

static func serve_power(dish: StringName) -> float:
	var items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
	if items.is_boss_dish(dish): return 35.0
	var tier := clampi(items.get_dish_difficulty(dish), 1, 3) - 1
	return float([10, 15, 25][tier] if items.is_drink(dish) else [15, 25, 35][tier])

static func region_power(region: StringName) -> float:
	return float({&"near": 1, &"left": 3, &"right": 5, &"top": 5}.get(region, 1))
