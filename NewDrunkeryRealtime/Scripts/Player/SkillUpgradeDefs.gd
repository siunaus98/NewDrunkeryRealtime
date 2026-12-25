extends RefCounted

const SmallSkillDefs = preload("res://Scripts/Player/SmallSkillDefs.gd")
const BigSkillDefs = preload("res://Scripts/Player/BigSkillDefs.gd")

const SMALL_KIND: StringName = &"small"
const BIG_KIND: StringName = &"big"

const SUMMARIES := {
	&"rush_order": "短暂提高移动速度。",
	&"kitchen_rush": "短暂加速。在料理区内释放时更强、持续更久，离开料理区后结束。",
	&"lucky_rush": "随机获得一段时间的移动加速，强度和持续时间每次不同。",
	&"working_rush": "短暂大幅加速。完成接单、切磨、洗盘等读条工作或上菜，可以重置冷却；不返还魔力。",
	&"kitchen_field": "仅料理区可用。在原地留下加速区域，范围内所有玩家移动更快。",
	&"planned_rush": "持续向初始方向或相邻方向移动，就能延长加速。起步时可以转向，之后转出允许方向会结束。",
	&"lasting_trail": "短暂加速并沿途铺路。技能结束后，小径为所有经过的玩家加速。",
	&"steady_pot": "暂时加快读条型工作，仍会受到伤害和控制。",
	&"long_service": "暂时加快读条型工作。完成手动工作或上菜可延长效果，延长有上限。",
	&"focused_chef": "暂时加快读条型工作，并解除和免疫控制，仍会受到伤害。",
	&"empowered_kitchen": "暂时加快附近料理设施的工作速度，范围跟随玩家。",
	&"rapid_prep": "一定时间内，接下来的若干次手动工作立即完成。",
	&"blessed_station": "选择一台料理设施，大幅加快它的工作速度，效果持续较久。",
	&"comeback_feast": "暂时加快读条型工作，完成手动工作或上菜还能恢复生命与魔力。"
}

const DETAILS := {
	&"kitchen_rush": "移速 +40%，持续3秒。在料理区释放时两者翻倍；离开料理区立即结束。",
	&"lucky_rush": "每次随机获得 +30%～90% 移速，持续3～5秒。",
	&"working_rush": "移速 +80%，持续1.5秒。完成接单、切菜、粗磨、细磨、洗盘或上菜，重置小技能冷却；不返还魔力。",
	&"kitchen_field": "仅料理区可用。原地留下半径2.5格的加速区，所有玩家移速 +60%，持续10秒。",
	&"planned_rush": "移速 +70%，初始持续3秒。沿最初方向或相邻方向移动可续时；停止或撞墙不续时。前3秒可自由转向，之后转出允许方向结束。",
	&"lasting_trail": "移速 +50%，持续4秒，并沿途铺路。技能结束后小径生效8秒，让所有经过的玩家移速 +40%；重复路径不叠加。",
	&"long_service": "读条工作速度 +100%，持续12秒。完成手动工作或上菜延长3秒，最多延长30秒。",
	&"focused_chef": "读条工作速度 +100%，持续20秒。解除并免疫控制，仍会受到伤害。",
	&"empowered_kitchen": "附近切、磨、烤台与酒桶效率 +100%，持续25秒；范围跟随玩家。",
	&"rapid_prep": "30秒内，接下来6次手动工作立即完成。粗磨与细磨各算一次，但粗磨后1秒内继续细磨不扣次数。",
	&"blessed_station": "点化一台料理设施，效率 +200%，持续60秒。可用于烤台和酒桶，增益跟随设施。",
	&"comeback_feast": "读条工作速度 +125%，持续20秒。完成工作回复生命与魔力，上菜回复更多；中断或重复放置不触发。"
}

static func get_description(option: Dictionary, detailed: bool = false) -> String:
	if not detailed:
		return String(SUMMARIES.get(StringName(option.get("id", &"")), option.get("detail", "")))
	return String(DETAILS.get(StringName(option.get("id", &"")), option.get("detail", "")))

static func get_pool(kind: StringName, current_id: StringName) -> Array[Dictionary]:
	var source: Array[Dictionary] = SmallSkillDefs.get_options() if kind == SMALL_KIND else BigSkillDefs.get_options()
	if preload("res://Scripts/Player/VanillaSkillDefs.gd").is_vanilla(current_id):
		source = preload("res://Scripts/Player/VanillaSkillDefs.gd").options(kind)
	elif preload("res://Scripts/Player/NefertitiSkillDefs.gd").is_nefertiti(current_id):
		source = preload("res://Scripts/Player/NefertitiSkillDefs.gd").options(kind)
	var result: Array[Dictionary] = []
	for option: Dictionary in source:
		var option_id := StringName(option.get("id", &""))
		if option_id == current_id:
			continue
		# The base skill is the starting state, not an upgrade card.
		if kind == SMALL_KIND and option_id == SmallSkillDefs.BASE:
			continue
		if kind == BIG_KIND and option_id == BigSkillDefs.BASE:
			continue
		result.append(option.duplicate(true))
	return result

static func draw_three(kind: StringName, current_id: StringName, rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var pool := get_pool(kind, current_id)
	if rng == null:
		pool.shuffle()
	else:
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap := pool[i]
			pool[i] = pool[j]
			pool[j] = swap
	var result: Array[Dictionary] = []
	for option in pool:
		if result.size() >= 3:
			break
		result.append(option)
	return result

static func draw_replacement(kind: StringName, current_id: StringName, excluded_ids: Array[StringName]) -> Dictionary:
	var pool := get_pool(kind, current_id)
	var excluded: Dictionary = {}
	for id in excluded_ids:
		excluded[id] = true
	pool = pool.filter(func(option: Dictionary) -> bool:
		return not excluded.has(StringName(option.get("id", &"")))
	)
	if pool.is_empty():
		return {}
	pool.shuffle()
	return pool[0]
