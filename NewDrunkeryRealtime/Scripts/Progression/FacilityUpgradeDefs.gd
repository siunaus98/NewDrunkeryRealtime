extends RefCounted

## Run-wide upgrades. Counts live in the existing progression snapshot, so
## carried, newly purchased and restored facilities all query the same state.
const Refs = preload("res://Scripts/Core/LevelRefs.gd")
const ENTRIES: Array[Dictionary] = [
	{"id": &"magic_capacity", "facility": &"goddess", "name": "魔力容器", "description": "魔力上限 +5。", "cost": 150, "step": 50},
	{"id": &"magic_regen", "facility": &"goddess", "name": "泉眼复苏", "description": "魔力恢复速度 +25%。", "cost": 120, "step": 60},
	{"id": &"roast_safety", "facility": &"roast_station", "name": "余温保护", "description": "烤糊所需时间 +100%。", "cost": 100},
	{"id": &"grind_yield", "facility": &"grind_station", "name": "满份研磨", "description": "每批研磨产量 +1。", "cost": 80},
	{"id": &"conveyor_auto", "facility": &"conveyor", "name": "自动交互", "description": "出口自动向合法设施投料，或向对应客人上菜。", "cost": 180},
	{"id": &"conveyor_speed", "facility": &"conveyor", "name": "高速运输", "description": "履带运输速度 +25%。", "cost": 80},
	{"id": &"conveyor_reverse", "facility": &"conveyor", "name": "逆向通行", "description": "玩家逆着履带行走时不再受到履带减速。", "cost": 80},
	{"id": &"lamp_range", "facility": &"lamp", "name": "广域照明", "description": "明光灯作用范围增加 2 格。", "cost": 150},
	{"id": &"lamp_power", "facility": &"lamp", "name": "强效照明", "description": "加工加速效果提升至 50%。", "cost": 120},
	{"id": &"flyer_reward", "facility": &"flyer", "name": "招客回报", "description": "招揽来的客人额外提供 10% 收益。", "cost": 80},
	{"id": &"flyer_cost", "facility": &"flyer", "name": "轻松揽客", "description": "揽客魔力消耗 -1。", "cost": 80},
	{"id": &"furnace_stack", "facility": &"fire_furnace", "name": "旺火连席", "description": "每层叠加额外增加 5% 收益，上限不变。", "cost": 100},
	{"id": &"furnace_cap", "facility": &"fire_furnace", "name": "火神盛宴", "description": "额外收益上限提升至 50%。", "cost": 150},
	{"id": &"furnace_time", "facility": &"fire_furnace", "name": "迅速赐福", "description": "祝福所需时间减少 4 秒。", "cost": 100},
	{"id": &"water_cost", "facility": &"water_dispenser", "name": "节魔接水", "description": "接水魔力消耗 -1。", "cost": 50},
	{"id": &"water_power", "facility": &"water_dispenser", "name": "沁凉冰水", "description": "冰水恢复最大耐心值的 50%。", "cost": 80},
	{"id": &"net_cost", "facility": &"net_rack", "name": "轻便魔网", "description": "取网魔力消耗 -1。", "cost": 80},
	{"id": &"net_duration", "facility": &"net_rack", "name": "持久束缚", "description": "魔网禁锢与减速的持续时间翻倍。", "cost": 80},
	{"id": &"spring_heal", "facility": &"healing_spring", "name": "充沛泉水", "description": "治疗量提升至最大生命值的 100%。", "cost": 100},
	{"id": &"spring_cost", "facility": &"healing_spring", "name": "无偿疗愈", "description": "治疗不再消耗魔力。", "cost": 50},
	{"id": &"spring_regen", "facility": &"healing_spring", "name": "温养料理区", "description": "料理区内每秒恢复 1% 最大生命值。", "cost": 150},
	{"id": &"portal_speed", "facility": &"portal", "name": "快速传送", "description": "传送速度 +100%。", "cost": 80},
	{"id": &"portal_player", "facility": &"portal", "name": "载人传送", "description": "空手时可以传送玩家，出口需有安全空间。", "cost": 150},
	{"id": &"duplicator_yield", "facility": &"duplicator", "name": "双份复制", "description": "每次复制产出两份副本。", "cost": 100},
	{"id": &"duplicator_collect", "facility": &"duplicator", "name": "原料归仓", "description": "复制的未加工食材自动收集至食材库存。", "cost": 100},
	{"id": &"forklift_speed", "facility": &"forklift", "name": "强化引擎", "description": "铲车移动速度 +30%。", "cost": 100},
	{"id": &"forklift_collect", "facility": &"forklift", "name": "自动采集", "description": "驾驶经过采集点时自动采集。", "cost": 150},
	{"id": &"forklift_armor", "facility": &"forklift", "name": "重装冲撞", "description": "铲车获得 50% 减伤，撞击伤害 +200%。", "cost": 150},
	{"id": &"culture_speed", "facility": &"culture", "name": "快速培育", "description": "培养速度 +50%。", "cost": 120},
	{"id": &"culture_collect", "facility": &"culture", "name": "自动采收", "description": "培养完成的食材自动收集至库存。", "cost": 150},
	{"id": &"trap_damage", "facility": &"trap_rack", "name": "强力夹口", "description": "捕兽夹对敌人的伤害 +100%。", "cost": 80},
	{"id": &"ballista_damage", "facility": &"ballista", "name": "重型弩箭", "description": "弩箭伤害 +100%。", "cost": 200},
	{"id": &"ballista_speed", "facility": &"ballista", "name": "快速装填", "description": "弩台攻击速度 +50%。", "cost": 120}
]
const TITLES := {&"goddess": "女神像", &"roast_station": "烤台", &"grind_station": "研磨台", &"conveyor": "履带", &"lamp": "明光灯", &"flyer": "传单机", &"fire_furnace": "火神炉", &"water_dispenser": "饮水机", &"net_rack": "魔网架", &"healing_spring": "治疗之泉", &"portal": "微型传送门", &"duplicator": "神奇复制器", &"forklift": "铲车", &"culture": "培养皿", &"trap_rack": "捕兽夹", &"ballista": "弩台"}

static func definition(id: StringName) -> Dictionary:
	for entry: Dictionary in ENTRIES:
		if entry.id == id: return entry
	return {}

static func shop_id(id: StringName) -> StringName:
	return StringName("facility_upgrade_" + String(id))

static func count(state: RefCounted, id: StringName) -> int:
	return state.get_stat_purchase_count(shop_id(id)) if state != null else 0

static func state_for(node: Node) -> RefCounted:
	var refs := Refs.find_from(node)
	var flow: Node = refs.get_level_flow_controller() if refs != null else null
	return flow.get("progression_state") as RefCounted if flow != null else null

static func has(node: Node, id: StringName) -> bool:
	return count(state_for(node), id) > 0

static func owns(state: RefCounted, facility: StringName) -> bool:
	return state != null and (facility in [&"goddess", &"roast_station", &"grind_station"] or state.get_stat_purchase_count(StringName("facility_" + String(facility))) > 0)

static func price(entry: Dictionary, purchases: int) -> int:
	return int(entry.cost) + int(entry.get("step", 0)) * purchases

static func can_buy(state: RefCounted, entry: Dictionary) -> bool:
	return not entry.is_empty() and owns(state, entry.facility) and (entry.has("step") or count(state, entry.id) == 0)

static func magic_cost(node: Node, type: StringName, base: int) -> int:
	var id: StringName = {&"flyer": &"flyer_cost", &"water_dispenser": &"water_cost", &"net_rack": &"net_cost"}.get(type, &"")
	if type == &"healing_spring" and has(node, &"spring_cost"): return 0
	return maxi(base - (1 if id != &"" and has(node, id) else 0), 0)
