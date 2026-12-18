extends RefCounted

## Shop data and construction only; behavior belongs to the facility scripts.
const ENTRIES: Array[Dictionary] = [
	{"id": &"flyer", "name": "传单机", "cost": 80, "limit": 1, "script": "MagicFacility", "shop_description": "消耗魔力招揽客人，可连续使用。", "detail": "消耗1魔力，无冷却招来普通客人。"},
	{"id": &"fire_furnace", "name": "火神炉", "cost": 100, "limit": 1, "script": "MagicFacility", "shop_description": "为料理赐福，提高上菜收益。", "detail": "消耗2魔力，6秒祝福料理。收益+10%，连续上祝福菜每次再+5%，最高+30%。"},
	{"id": &"water_dispenser", "name": "饮水机", "cost": 50, "limit": 1, "script": "MagicFacility", "shop_description": "消耗魔力，自动为最焦急的客人送去冰水。", "detail": "交互消耗3魔力；每12秒自动向耐心比例最低的已接单普通客人送水，恢复其损失耐心的50%，每客一次。BOSS不接受冰水。"},
	{"id": &"net_rack", "name": "魔网架", "cost": 80, "limit": 1, "script": "MagicFacility", "shop_description": "布下魔网，困住敌人并使其更易受伤，小心误伤自己。", "detail": "消耗2魔力。普通敌人禁锢并承伤翻倍；BOSS减速30%、承伤+25%。"},
	{"id": &"healing_spring", "name": "治疗之泉", "cost": 100, "limit": 1, "script": "MagicFacility", "shop_description": "恢复生命，方便再次出发。", "detail": "消耗2魔力回复50%最大生命。每人冷却180秒，跨昼夜重置。"},
	{"id": &"portal", "name": "微型传送门（一对）", "cost": 100, "limit": 1, "script": "PortalFacility", "pair": true, "shop_description": "在传送门之间运送物品。", "detail": "消耗1魔力传送整件物品，距离越远越慢；一对门共用一次传送。"},
	{"id": &"duplicator", "name": "神奇复制器", "cost": 100, "limit": 1, "script": "MagicFacility", "shop_description": "复制普通食材或半成品。", "detail": "复制普通生食材消耗1魔力，半成品消耗2魔力。小料最多4份，不能复制BOSS食材。"},
	{"id": &"stack_table", "name": "堆叠台", "cost": 22, "limit": 3, "script": "StackFacility", "shop_description": "堆放同类食材，节省备料空间。", "detail": "同种同加工食材可堆5份，小料可堆20份。"},
	{"id": &"forklift", "name": "铲车", "cost": 200, "limit": 1, "script": "ForkliftFacility", "shop_description": "驾驶铲车前往战斗区采集和运输。", "detail": "战斗区运输车，容量40、耐久2000、移速120%，空格冲刺消耗1魔力。撞击造成50伤害并击退；耐久不自动恢复。"},
	{"id": &"culture", "name": "培养皿", "cost": 100, "limit": 3, "script": "CultureFacility", "shop_description": "培育普通植物食材，持续补充原料。", "detail": "消耗1份普通非肉类生食材，白天每25秒产1份，最多12份。"},
	{"id": &"trap_rack", "name": "捕兽夹", "cost": 15, "limit": 0, "script": "CombatFacility", "shop_description": "布置陷阱，伤害并拖慢敌人，小心自己踩中。", "detail": "一次性陷阱，敌人受200伤害、玩家受60伤害。普通敌人禁锢2秒并永久减速40%；玩家与BOSS仅暂时减速。"},
	{"id": &"ballista", "name": "弩台", "cost": 80, "limit": 10, "script": "CombatFacility", "shop_description": "朝固定方向射击，协助战斗，小心挡住箭路。", "detail": "每2.5秒沿固定方向发射150伤害弩箭，也会伤害玩家。"}
]

static func definition(id: StringName) -> Dictionary:
	for entry: Dictionary in ENTRIES:
		if StringName(entry.id) == id:
			return entry
	return {}

static func magic_cost(id: StringName) -> int:
	return int({&"fire_furnace": 2, &"water_dispenser": 3, &"net_rack": 2, &"healing_spring": 2, &"portal": 1, &"duplicator": 1, &"flyer": 1}.get(id, 0))

static func available(id: StringName, count: int) -> bool:
	var entry := definition(id)
	return not entry.is_empty() and (int(entry.limit) <= 0 or count < int(entry.limit))

static func create(id: StringName) -> Node2D:
	var entry := definition(id)
	if entry.is_empty():
		return null
	var result: Node2D = load("res://Scripts/Facilities/%s.gd" % entry.script).new()
	if result.has_method("configure"):
		result.configure(id, String(entry.name))
	return result
