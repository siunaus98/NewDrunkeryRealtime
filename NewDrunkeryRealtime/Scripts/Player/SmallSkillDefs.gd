extends RefCounted

const BASE: StringName = &"rush_order"
const KITCHEN: StringName = &"kitchen_rush"
const RANDOM: StringName = &"lucky_rush"
const WORK: StringName = &"working_rush"
const FIELD: StringName = &"kitchen_field"
const DIRECTION: StringName = &"planned_rush"
const TRAIL: StringName = &"lasting_trail"

const OPTIONS: Array[Dictionary] = [
	{"id": BASE, "name": "抢灶步", "cooldown": 6.0, "cost": 3, "bonus": 0.6, "duration": 4.0,
		"detail": "移速 +60%，持续 4 秒。", "note": "稳定的通用加速。"},
	{"id": KITCHEN, "name": "灶间疾步", "cooldown": 8.0, "cost": 4, "bonus": 0.4, "duration": 3.0,
		"detail": "移速 +40%，持续 3 秒。料理区内释放时效果和持续时间翻倍；离开料理区立即结束。", "note": "强化仅在释放时判定。"},
	{"id": RANDOM, "name": "随运而行", "cooldown": 6.0, "cost": 3, "bonus": 0.0, "duration": 3.0,
		"random_bonus_min": 0.3, "random_bonus_max": 0.9, "random_duration_min": 3.0, "random_duration_max": 5.0,
		"detail": "随机移速 +30%～90%，持续 3～5 秒。", "note": "每次固定消耗 3 魔力。"},
	{"id": WORK, "name": "越忙越快", "cooldown": 8.0, "cost": 2, "bonus": 0.8, "duration": 1.5,
		"detail": "移速 +80%，持续 1.5 秒。完成读条型工作或上菜后，重置小技能冷却。", "note": "点单、切、粗磨、细磨、洗盘分别触发；不回复魔力。取烤物、组合出菜与酒桶投料不触发。"},
	{"id": FIELD, "name": "灶边顺风", "cooldown": 18.0, "cost": 5, "bonus": 0.6, "duration": 10.0,
		"radius": 320.0, "team_bonus": 0.6, "team_duration": 10.0,
		"detail": "仅料理区可用。在原地制造半径 2.5 格的加速区。范围内移速 +60%，持续 10 秒。", "note": "固定地点，对范围内所有玩家生效。"},
	{"id": DIRECTION, "name": "一路不停", "cooldown": 10.0, "cost": 4, "bonus": 0.7, "duration": 3.0,
		"direction_wait": 3.0,
		"detail": "移速 +70%，持续 3 秒。前 3 秒转向不取消加速。释放后沿首次移动方向及相邻方向实际移动可持续续时。", "note": "保护期结束后，转出允许方向立即结束；停止或撞墙仅停止续时。箭头始终指向最初方向。"},
	{"id": TRAIL, "name": "熟路生风", "cooldown": 14.0, "cost": 4, "bonus": 0.5, "duration": 4.0,
		"trail_duration": 8.0, "trail_width": 96.0,
		"detail": "移速 +50%，持续 4 秒，移动时留下小径。技能结束后小径才生效，为所有玩家提供 +40% 移速，持续 8 秒。", "note": "铺设期间无小径加速；重复路径不叠加。"}
]

static func get_definition(id: StringName) -> Dictionary:
	for entry: Dictionary in OPTIONS:
		if StringName(entry.id) == id:
			return entry.duplicate(true)
	return OPTIONS[0].duplicate(true)

static func get_options() -> Array[Dictionary]:
	return OPTIONS.duplicate(true)

static func get_description(id: StringName) -> String:
	var entry: Dictionary = get_definition(id)
	return "%s\nU · %d 魔力 · 冷却 %s 秒\n%s\n%s" % [entry.name, entry.cost, str(entry.cooldown), entry.detail, entry.note]
