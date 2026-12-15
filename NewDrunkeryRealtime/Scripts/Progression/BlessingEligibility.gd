extends RefCounted

const Defs = preload("res://Scripts/Progression/BlessingDefs.gd")
const DICE := ["加注骰", "作弊骰", "禁魔三角骰", "赌怪！", "奖励骰"]
const PROBABILITY := ["农耕血脉", "热情好客", "异界来客的威压", "手抖刀法", "天降小费", "天生好运", "节约用水", "剩料大师", "捡钱"]
const FACILITIES := { "化肥知识": &"culture", "营销话术": &"flyer", "驾照持有者": &"forklift"}

static func can_offer(data: Dictionary, state: Object, actor: Node = null, temporary: bool = false) -> bool:
	if data.is_empty(): return false
	var title := String(data.get("title", ""))
	var ids: Array[StringName] = []
	if state != null: ids = state.get_owned_blessing_ids()
	var titles: Array[String] = []
	for id in ids: titles.append(String(Defs.get_definition(id).get("title", "")))
	var runtime: RefCounted = actor.get_blessing_controller() if actor != null and actor.has_method("get_blessing_controller") else null
	if title in titles or (runtime != null and runtime.has_title(title)): return false
	if StringName(data.get("type", &"general")) == &"chi_baobao" and actor != null and StringName(actor.get_meta("selected_character_id", &"chi_baobao")) != &"chi_baobao": return false
	if title in DICE:
		for die in DICE:
			if die in titles or (runtime != null and runtime.has_title(die)): return false
	if bool(data.get("ultimate", false)):
		if temporary or state == null or bool(state.ultimate_blessing_claimed): return false
		match title:
			"气运加身":
				var count := 0
				for name in PROBABILITY:
					if name in titles: count += 1
				if count < 5: return false
			"黄龙":
				for name in ["青龙", "白虎", "朱雀", "玄武"]:
					if name not in titles: return false
			"美食编辑之魂":
				if runtime == null or int(runtime.counters.get("big_casts", 0)) < 5 or int(runtime.counters.get("assemblies", 0)) <= 30 or int(runtime.counters.get("serves", 0)) <= 30: return false
	if FACILITIES.has(title):
		if actor == null or not actor.is_inside_tree(): return false
		var found := false
		for facility in actor.get_tree().get_nodes_in_group("facility_layout_blockers"):
			if facility.get("facility_type") == FACILITIES[title]: found = true
		if not found: return false
	if title == "坚韧祝福":
		if actor == null: return false
		var combat: RefCounted = actor.get("combat_controller")
		var healing: bool = combat != null and (combat.bonus_health_regen > 0 or combat.percent_health_regen > 0 or combat.bonus_lifesteal > 0)
		if not healing and "青龙" not in titles and not (runtime != null and runtime.has_title("青龙")): return false
	return true

