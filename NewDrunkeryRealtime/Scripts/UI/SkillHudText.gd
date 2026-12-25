extends RefCounted

## Short live prompts. Complete numbers and upgrade rules stay in the effects panel.
static func small(skills: RefCounted) -> String:
	if skills.divinity != null:
		var skill: RefCounted = skills.small
		var descriptions: Array[String] = [
			"按住瞄准，松开雷击范围内敌人。",
			"随机指定类别，下次本人匹配上菜则收益提高。",
			"面向已接单的普通客人，换菜并恢复耐心。",
			"随机获得食材，用其做菜收益提高。",
			"下一次工作瞬间完成，根据时长消耗金币。"
		]
		var text: String = ["雷击", "御定菜单", "重新点菜", "神赐食材", "瞬间工作"][skill.current_card - 1] + "\n" + descriptions[skill.current_card - 1]
		if skill.buff_remaining > 0.0: text += "\n瞬间工作待触发 · %.0f秒" % ceilf(skill.buff_remaining)
		return text
	if skills.nfertiti != null:
		var descriptions: Array[String] = ["消耗生命冲刺，攻击沿途敌人。", "消耗生命，恢复魔力；不会造成伤害。", "消耗生命，发动更远、更强的冲刺。", "消耗生命狩猎，击杀返还消耗并恢复魔力。", "消耗生命冲刺，标记命中敌人使其受伤增加。", "消耗魔力冲刺，命中敌人返还消耗。", "消耗生命冲刺，可免费再次朝首次起点冲刺。"]
		return String(skills.small.definition.name) + "\n" + ("再次释放，免费朝首次起点冲刺。" if skills.small.second_ready() else descriptions[skills.small.index()])
	var id := StringName(skills.small.variant_id)
	var descriptions := {&"rush_order": "短暂提高移动速度。", &"kitchen_rush": "短暂加速，在料理区内释放更强。", &"lucky_rush": "随机获得一段移动加速。", &"working_rush": "短暂加速，完成工作或上菜重置冷却。", &"kitchen_field": "料理区内留下加速区，经过的队友也会加速。", &"planned_rush": "沿起步方向持续移动，可延长加速。", &"lasting_trail": "加速并铺路，技能结束后小径为队友加速。"}
	return String(skills.small.definition.name) + "\n" + String(descriptions.get(id, "短暂提高移动速度。"))

static func pending(skills: RefCounted) -> String:
	if skills.divinity != null and skills.small.category != &"":
		return "御定菜单 · " + skills.small.category_name(skills.small.category)
	return ""

static func big(skills: RefCounted) -> String:
	var description: String
	if skills.divinity != null:
		var index: int = preload("res://Scripts/Player/VanillaSkillDefs.gd").big_index(skills.big.variant_id)
		description = ["全队上菜收益提高，每次上菜额外获得神力。", "全队上菜收益提高，宴会额外神力翻倍。", "全队上菜收益提高，宴会额外神力可恢复魔力。", "全队上菜金币提高，每次上菜额外获得神力。", "全队上菜收益提高，所有客人耐心暂时停滞。", "长时间宴会，每次上菜后继续提高收益增幅。", "全队上菜经验提高，每次上菜额外获得神力。"][index]
	elif skills.nfertiti != null:
		description = ["短暂准备后，重创周围敌人。", "斩击周围敌人，每次击杀返还能量。", "斩击周围敌人，根据实际伤害恢复生命。", "斩击后，小技能暂时免费且冷却更快。", "发动冲刺斩击，可免费追加两次。", "立即保护全队，随后斩击周围敌人。", "斩击周围敌人，根据实际伤害恢复魔力。"][skills.big.index()]
	else:
		var descriptions := {&"steady_pot": "暂时加快读条工作。", &"long_service": "加快工作，完成工作或上菜可以续时。", &"focused_chef": "暂时加快工作，并解除和免疫控制。", &"empowered_kitchen": "暂时加快周围料理设施的工作速度。", &"rapid_prep": "接下来数次手动工作瞬间完成。", &"blessed_station": "面向一台料理设施，长期提高其工作效率。", &"comeback_feast": "加快工作，完成工作或上菜恢复生命和魔力。"}
		description = String(descriptions.get(StringName(skills.big.variant_id), "暂时加快读条工作。"))
	return String(skills.big.definition.name) + "\n" + description

static func passive(skills: RefCounted) -> String:
	if skills.divinity != null:
		var power: float = skills.divinity.state().get("power", 0.0)
		var stage: int = skills.divinity.stage()
		if stage == 7: return "神权回收 · 已圆满\n神力 %.0f · 成长 %d 次" % [power, skills.divinity.state().get("growth", 0)]
		var next: int = preload("res://Scripts/Player/VanillaSkillDefs.gd").THRESHOLDS[stage]
		var effects := ["刷新与经验提升", "魔力上限提升", "工作速度提升", "移动速度提升", "回魔加快", "小技能消耗降低", "大招充能加快"]
		return "神权回收 · %d/7\n神力 %.0f / %d\n下一档：%s" % [stage, power, next, effects[stage]]
	if skills.nfertiti != null: return "平衡 · 回魔\n损失生命越多，回魔越快。" if skills.player.get_health_ratio_for_blessings() > 0.5 else "平衡 · 回血\n缺少魔力越多，回血越快。"
	return "幸运骰子\n上菜时掷骰，获得随机增益。"
