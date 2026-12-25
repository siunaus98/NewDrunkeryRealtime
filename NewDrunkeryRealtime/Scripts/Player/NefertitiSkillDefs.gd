extends RefCounted

const CHARACTER: StringName = &"nefertiti"
const SMALL: StringName = &"nefertiti_hunt"
const BIG: StringName = &"nefertiti_slash"
const SMALL_NAMES: Array[String] = ["猎步回息", "长途狩猎", "猎获回收", "印记追猎", "神力狩猎", "回身狩猎"]
const SMALL_DETAILS: Array[String] = [
	"以最大生命8%换取2魔力；不可致死，不造成伤害。",
	"冲刺6格，造成600%攻击伤害。",
	"每次至少击杀一名敌人，返还本次生命消耗并恢复2魔力。",
	"命中目标标记6秒；所有友方对其伤害+25%。",
	"改为消耗2魔力；命中敌人后返还2魔力。",
	"每段造成200%攻击伤害；首次后4秒内可免费冲刺回首次起点。"
]
const BIG_NAMES: Array[String] = ["斩", "猎获回能", "浴血重斩", "连续狩猎", "三段冲刺斩", "护卫之斩", "神力回收"]
const BIG_DETAILS: Array[String] = [
	"0.45秒后斩击自身周围2.5格，造成1000%攻击伤害。",
	"保持基础斩击；每击杀返还40能量，本次最多160。",
	"造成1200%攻击伤害；按实际伤害的2%回复生命，最多30%最大生命。",
	"造成1200%攻击伤害；之后8秒小技能无消耗，冷却速度提高100%。",
	"改为4格冲刺斩击，每段400%伤害；可追加两次。",
	"造成1100%伤害；按下即为全体友方提供2秒伤害与控制免疫。",
	"造成1200%伤害；每造成500实际伤害恢复1魔力，每次最多4。"
]

static func is_nefertiti(id: StringName) -> bool:
	return String(id).begins_with("nefertiti_")

static func small_index(id: StringName) -> int:
	if id == SMALL: return 0
	return clampi(String(id).trim_prefix("nefertiti_small_").to_int(), 1, 6)

static func big_index(id: StringName) -> int:
	if id == BIG: return 0
	return clampi(String(id).trim_prefix("nefertiti_big_").to_int(), 1, 6)

static func small_definition(id: StringName = SMALL) -> Dictionary:
	var index := small_index(id)
	return {"id": id, "name": "狩猎" if index == 0 else SMALL_NAMES[index - 1], "cost": 0, "cooldown": 6.0, "detail": "冲刺3格并造成300%攻击伤害；消耗最大生命8%。" if index == 0 else SMALL_DETAILS[index - 1]}

static func big_definition(id: StringName = BIG) -> Dictionary:
	var index := big_index(id)
	return {"id": id, "name": BIG_NAMES[index], "duration": 0.45, "detail": BIG_DETAILS[index]}

static func options(kind: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in range(1, 7):
		result.append(small_definition(StringName("nefertiti_small_%d" % index)) if kind == &"small" else big_definition(StringName("nefertiti_big_%d" % index)))
	return result

static func icon_path(kind: StringName, index: int) -> String:
	return "res://ArtResource/UI/nefertiti_%s_%d.svg" % ["small" if kind == &"small" else "big", clampi(index, 0, 6)]

static func hitbox(player: Node) -> float:
	return float(player.get_prototype_map_node().get_tile_size().x) if is_instance_valid(player.get_prototype_map_node()) else 128.0
