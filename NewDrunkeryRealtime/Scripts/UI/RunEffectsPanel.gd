extends CanvasLayer

const Style = preload("res://Scripts/UI/AtelierStyle.gd")
const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
const Small = preload("res://Scripts/Player/SmallSkillDefs.gd")
const Big = preload("res://Scripts/Player/BigSkillDefs.gd")
const Forge = preload("res://Scripts/Progression/AttributeForgeDefs.gd")
const LABELS := {&"gold":"金币收益", &"xp":"经验收益", &"attack":"攻击力", &"work":"工作速度", &"move":"移动速度", &"energy":"大招能量获取", &"enemy_attack":"敌人伤害", &"enemy_move":"敌人速度", &"patience":"客人耐心", &"patience_decay":"耐心下降速度", &"reputation":"声望损失", &"ordinary_drop":"普通掉落"}
const TIMER_NAMES := {"next_attack":"下次攻击强化", "invulnerable":"无敌保护", "kill_move":"击杀加速", "door_move":"跨区加速", "exact_move":"精准上菜加速", "serve_move":"上菜加速", "station_move":"换台加速", "hot_move":"热食加速", "response_move":"接单加速", "dash_move":"冲刺余势", "revive_move":"复活加速", "shared_move":"队友共享加速", "bullet_move":"弹幕加速", "assembly_work":"组合工作强化", "take_work":"取物工作强化", "manual_chain_work":"连续工作强化", "cross_station_work":"跨台工作强化", "revive_work":"复活工作强化", "kill_attack":"连斩攻击强化", "grind_rebound":"研磨反弹"}
const CATEGORIES := ["技能", "祝福", "额外效果"]
const PENALTY_LABELS := {&"forage": "采集效率", &"facility": "非料理设施效率", &"cooking": "料理台效率", &"magic_regen": "魔力自然恢复速度", &"dash_distance": "基础冲刺距离"}

var host: Node
var state: RefCounted
var player: Node
var root: Control
var list: VBoxContainer
var tabs: Array[Button] = []
var category := 0
var was_paused := false
var detailed_descriptions := false
var description_toggle: Button

func toggle_description_mode() -> void:
	detailed_descriptions = not detailed_descriptions
	description_toggle.text = preload("res://Scripts/Input/GameKeys.gd").text("详细 · TAB" if detailed_descriptions else "简述 · TAB")
	_select(category)

func _ready() -> void:
	layer = 130
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func open_effects(main: Node) -> void:
	host = main
	state = main.level_flow_controller.progression_state
	player = main.player
	was_paused = get_tree().paused
	get_tree().paused = true
	category = 0
	_build()
	show()

func close() -> void:
	preload("res://Scripts/Audio/AudioCue.gd").play_ui(&"ui_cancel")
	hide()
	get_tree().paused = was_paused

func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Style.LIGHT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _build() -> void:
	if is_instance_valid(root): root.free()
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.03, 0.9)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 70
	panel.offset_right = -70
	panel.offset_top = 60
	panel.offset_bottom = -60
	panel.add_theme_stylebox_override("panel", Style.panel())
	root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var heading := _label("祝福&强化", 38)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	description_toggle = Button.new()
	description_toggle.text = preload("res://Scripts/Input/GameKeys.gd").text("详细 · TAB" if detailed_descriptions else "简述 · TAB")
	description_toggle.add_theme_font_size_override("font_size", 22)
	description_toggle.focus_mode = Control.FOCUS_NONE
	description_toggle.pressed.connect(toggle_description_mode)
	description_toggle.set_meta("audio_cue", &"ui_tab")
	header.add_child(description_toggle)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 12)
	column.add_child(tab_row)
	tabs.clear()
	for index in range(CATEGORIES.size()):
		var button := Button.new()
		button.text = CATEGORIES[index]
		button.custom_minimum_size = Vector2(200, 50)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(_select.bind(index))
		button.set_meta("audio_cue", &"ui_tab")
		tab_row.add_child(button)
		tabs.append(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	var back := Button.new()
	back.text = preload("res://Scripts/Input/GameKeys.gd").text("返回 · Esc / K")
	back.custom_minimum_size.y = 52
	back.pressed.connect(close)
	back.set_meta("audio_cue", &"ui_cancel")
	column.add_child(back)
	_select(0)

func _select(index: int) -> void:
	if category != wrapi(index, 0, CATEGORIES.size()): preload("res://Scripts/Audio/AudioCue.gd").play_ui(&"ui_tab")
	category = wrapi(index, 0, CATEGORIES.size())
	description_toggle.visible = category == 1
	for tab_index in range(tabs.size()): tabs[tab_index].add_theme_stylebox_override("normal", Style.panel(tab_index == category))
	for child in list.get_children(): child.free()
	var rows := entries(category)
	if rows.is_empty(): rows.append({"title":"暂无祝福" if category == 1 else "暂无额外效果", "text":"", "duration":""})
	for entry: Dictionary in rows:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.panel())
		list.add_child(card)
		var margin := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
		card.add_child(margin)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
		margin.add_child(column)
		column.add_child(_label(String(entry.title) + (" · " + String(entry.duration) if not String(entry.get("duration", "")).is_empty() else ""), 27))
		column.add_child(_label(String(entry.text), 23))

func _row(rows: Array[Dictionary], title: String, text: String, duration: String = "本局") -> void:
	rows.append({"title":title, "text":text, "duration":duration})

func _effect(rows: Array[Dictionary], effect: Dictionary, duration: String) -> void:
	if effect.is_empty(): return
	var key := StringName(effect.get("key", &""))
	var text := String(effect.get("description", ""))
	if text.is_empty(): text = "%s %+.0f%%" % [PENALTY_LABELS.get(key, LABELS.get(key, String(key))), (float(effect.get("multiplier", 1)) - 1) * 100]
	_row(rows, String(effect.get("title", effect.get("text", PENALTY_LABELS.get(key, LABELS.get(key, String(key)))))), text, duration)

func entries(index: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if state == null or player == null: return rows
	var skills: RefCounted = player.skill_controller
	if index == 0:
		if skills.nfertiti != null:
			_row(rows, "平衡", "生命＞50%：每损失10%最大生命，额外恢复0.05魔力/秒。\n生命≤50%：每损失10%最大魔力，额外恢复0.3%最大生命/秒。\n按连续比例计算，小数恢复进度保留。", "角色被动")
		if skills.divinity != null:
			var defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
			var description: String = skills.divinity.summary()
			for i in range(defs.THRESHOLDS.size()): description += "\n%s%d：%s" % ["✓ " if skills.divinity.stage() > i else "○ ", defs.THRESHOLDS[i], defs.STAGES[i]]
			_row(rows, "神权回收", description + "\n1500后每100神力随机成长。每日刷新只用于女神像，最多保留1次。", "角色被动")
		if player.get("lucky_dice") != null and player.lucky_dice.is_enabled():
			_row(rows, "幸运骰子", preload("res://Scripts/Player/LuckyDiceDefs.gd").description(), "角色被动")
		var small: Dictionary = skills.small.definition
		var big: Dictionary = skills.big.definition
		if skills.nfertiti != null:
			_row(rows, preload("res://Scripts/Input/GameKeys.gd").label(&"skill_small") + " · " + String(small.name), skills.small.status_text(), "当前小技能")
		else:
			_row(rows, "U · " + String(small.name), "%s\n消耗 %d 魔力 · 冷却 %.1f 秒" % [small.detail, int(small.cost), float(small.cooldown)], "当前小技能")
		_row(rows, "I · " + String(big.name), String(big.detail), "当前大技能")
	elif index == 1:
		for id: StringName in state.get_owned_blessing_ids():
			var data := Blessings.get_definition(id)
			_row(rows, String(data.get("title", id)), Blessings.get_description(data, detailed_descriptions))
	elif index == 2:
		for id: StringName in state.forged_attributes:
			if id in [&"cooldown_haste", &"skill_power"]: continue
			var data: Dictionary = state.forged_attributes[id]
			var parts: Array[String] = []
			if float(data.get("fixed", 0)) != 0: parts.append(Forge.format_value(id, float(data.fixed)))
			var names := {"total_attack":"总攻击", "total_health":"总生命", "total_move_speed":"总移速", "total_work":"总工作速度", "final_damage_reduction":"最终减伤", "percent_health_regen":"每秒最大生命恢复", "omnivamp":"全能吸血"}
			for key: String in names:
				if data.has(key): parts.append("%s +%.0f%%" % [names[key], float(data[key]) * 100])
			_row(rows, Forge.get_attribute_name(id) + " · 锻造 %d 次" % int(data.get("count", 0)), " · ".join(parts))
		var upgrades = preload("res://Scripts/Progression/FacilityUpgradeDefs.gd")
		for entry: Dictionary in upgrades.ENTRIES:
			var count: int = upgrades.count(state, entry.id)
			if count > 0:
				_row(rows, "%s · %s" % [upgrades.TITLES[entry.facility], entry.name], String(entry.description), "已购 %d 次" % count if entry.has("step") else "设施强化")
		for pair: Dictionary in state.modifiers.global_history:
			_effect(rows, pair.buff, "本局强化")
			_effect(rows, pair.debuff, "本局代价")
		for penalty: Dictionary in state.events.permanent_penalties: _effect(rows, penalty, "恶作剧之神 · 本局代价")
		var events: RefCounted = state.events
		for key: StringName in events.event_multipliers:
			_effect(rows, {"key":key, "multiplier":events.event_multipliers[key]}, "事件 · 本局")
		for entry: Array in [["烤制效率", events.roast_speed], ["烤糊速度", events.burn_speed], ["洗盘效率", events.wash_speed]]:
			if not is_equal_approx(float(entry[1]), 1): _row(rows, entry[0], "×%.2f" % float(entry[1]), "事件 · 本局")
		if events.max_health_penalty > 0: _row(rows, "恶魔契约", "最大生命 -%d" % events.max_health_penalty)
		if events.grind_yield_bonus > 0: _row(rows, "沙灵馈赠", "研磨产量 +%d" % events.grind_yield_bonus)
		if events.sand_spirit_aid: _row(rows, "沙灵随行", "战斗区每 3 秒蓄力发动范围沙击。")
		if events.daily_charm: _row(rows, "护身符", "每天免除首位普通／精英客人的声望损失。")
		if events.extra_plates > 0: _row(rows, "净盘补充", "额外获得 %d 个盘子。" % events.extra_plates)
		_append_active_effects(rows, skills)
	return rows

func _append_active_effects(rows: Array[Dictionary], skills: RefCounted) -> void:
	if player.get("lucky_dice") != null and player.lucky_dice.move_remaining > 0:
		_row(rows, "幸运骰子", "移动速度 +%.0f%%。" % (player.lucky_dice.move_bonus * 100), "余 %.1f 秒" % player.lucky_dice.move_remaining)
	var day: int = state.day_index
	if state.modifiers.selected_day_index == day:
		_effect(rows, state.modifiers.selected_day.get("debuff", {}), "仅本日")
		var reward := StringName(state.modifiers.selected_day.get("reward", &""))
		if reward in [&"gold", &"xp"]: _effect(rows, {"key":reward, "multiplier":state.modifiers.selected_day.get("reward_multiplier", 1)}, "仅本日")
	if day <= state.events.temporary_debuff_until_day: _effect(rows, state.events.temporary_debuff, "至第 %d 天结束" % (state.events.temporary_debuff_until_day + 1))
	if not state.events.wager.is_empty() and not state.events.wager.get("settled", false): _row(rows, "赌徒契约", "客人服务失败会触发赌约惩罚。", "本日")
	if not state.events.investment.is_empty(): _row(rows, "游商投资", "到期可领取 %d 金币。" % int(state.events.investment.payout), "第 %d 夜到期" % (int(state.events.investment.due_day) + 1))
	if skills.divinity != null:
		_row(rows, "神力乍现 · 当前状态", skills.small.status_text(), "技能状态")
	elif skills.nfertiti != null:
		_row(rows, "平衡 · 当前状态", skills.nfertiti.summary(), "实时状态")
		if skills.small.second_ready(): _row(rows, "回身狩猎", "再次按小技能键，免费朝首次起点冲刺。", "余 %.1f 秒" % skills.small.second_remaining)
		if skills.big.remaining > 0.0: _row(rows, "斩 · 当前状态", skills.big.status_text(), "大招状态")
	elif skills.small.buff_remaining > 0:
		_row(rows, String(skills.small.definition.name), "移动速度 +%.0f%%" % (skills.small.speed_bonus * 100), "余 %.1f 秒" % skills.small.buff_remaining)
	if skills.big.remaining > 0: _row(rows, String(skills.big.definition.name), String(skills.big.definition.detail), "余 %.1f 秒" % skills.big.remaining)
	var blessing: RefCounted = player.blessing_controller
	var details := {"next_attack": ["突袭", "下一次攻击伤害 +%.0f%%" % ((blessing.pending_next_attack_multiplier - 1) * 100)], "assembly_work": ["组合巧手", "工作效率 +25%"], "manual_chain": ["加工衔接", "同类／交替加工可获得对应祝福加速"], "kill_move": ["猎神之风", "移动速度 +30%"], "door_move": ["虚空步伐", "移动速度 +50%"], "serve_move": ["满足笑容", "移动速度 +30%"], "hot_move": ["烤炉工", "移动速度 +100%"], "response_move": ["快速服务", "移动速度 +50%"], "tiger": ["白虎", "移动速度 +%d%%" % (100 if blessing.has_title("黄龙") else 50)], "full_magic": ["厚积薄发", "移动、工作效率与攻击力 +30%"], "rhythm": ["致命节奏", "攻击速度 +%d%%" % (blessing.rhythm_stacks * 10)]}
	for timer in blessing.timers:
		if float(blessing.timers[timer]) > 0 and details.has(timer):
			if timer == "full_magic" and not blessing.has_title("厚积薄发"): continue
			_row(rows, details[timer][0], details[timer][1], "余 %.1f 秒" % float(blessing.timers[timer]))
	if blessing.shield_remaining > 0: _row(rows, "猎神之护", "可吸收 %.0f 伤害" % blessing.shield_amount, "余 %.1f 秒" % blessing.shield_remaining)
	if blessing.turtle_remaining > 0: _row(rows, "玄武", "可吸收 %.0f 伤害" % blessing.turtle_shield, "余 %.1f 秒" % blessing.turtle_remaining)
	if blessing.today_luck_stat != &"" and blessing.has_title("今日大吉"): _row(rows, "今日大吉", "%s +%d%%" % [LABELS.get(blessing.today_luck_stat, "属性"), {&"attack":40, &"move":30, &"work":35}.get(blessing.today_luck_stat, 0)], "本日")
	if blessing.same_dish_stacks > 0 and blessing.has_title("古代复读机"): _row(rows, "古代复读机", "同菜收益 +%d%%" % (blessing.same_dish_stacks * 10), "连续同菜时")
	if blessing.varied_dish_stacks > 0 and blessing.has_title("多彩餐盘"): _row(rows, "多彩餐盘", "变化菜品收益 +%d%%" % (blessing.varied_dish_stacks * 5), "保持菜品变化时")
	if blessing.light_combo_remaining > 0 and blessing.light_combo_stacks > 0: _row(rows, "回响利刃", "连击 %d 层" % blessing.light_combo_stacks, "余 %.1f 秒" % blessing.light_combo_remaining)
	if blessing.has_title("合理摸鱼"): _row(rows, "合理摸鱼", "移动与工作效率 %+.0f%%" % ((blessing._slack_multiplier() - 1) * 100), "营业期间")
	if blessing.has_title("长跑选手") and blessing.continuous_move_time >= 1: _row(rows, "长跑选手", "移动速度 +%.0f%%" % (minf(floorf(blessing.continuous_move_time) * .1, .3) * 100), "连续移动时")
	if blessing.has_title("熟能生巧"): _row(rows, "熟能生巧", "工作效率 +%.1f%%" % (int(blessing.counters.get("practice", 0)) * .5), "本局")
	for id in blessing.temporary:
		var data := Blessings.get_definition(id)
		_row(rows, String(data.title), Blessings.get_description(data, detailed_descriptions), "美食编辑 · 至夜晚")
	if player.combat_controller.revive_immunity_remaining > 0: _row(rows, "苏醒保护", "短暂无敌。", "余 %.1f 秒" % player.combat_controller.revive_immunity_remaining)
	if player.quicksand_processing_block_remaining > 0: _row(rows, "流沙干扰", "加工暂时被打断。", "余 %.1f 秒" % player.quicksand_processing_block_remaining)
	if player.combat_controller.is_heavy_charging: _row(rows, "重击蓄力", "移动速度下降。", "蓄力期间")
	if player.storm_controller.distance_remaining > 0: _row(rows, "风暴吹飞", "被风暴推动，撞击障碍会受伤并眩晕。", "吹飞期间")
	for field: Node in player.get_tree().get_nodes_in_group("small_skill_fields"):
		if field.get_bonus_at(player.global_position) > 0: _row(rows, "加速区域" if not field.is_trail else "加速小径", "移动速度 +%.0f%%" % (field.speed_bonus * 100), "余 %.1f 秒" % field.remaining)
	if player.is_downed(): _row(rows, "倒地", "苏醒后恢复 10% 最大生命。", "余 %.1f 秒" % player.combat_controller.downed_remaining)
	if player.storm_controller.stun_remaining > 0: _row(rows, "风暴眩晕", "暂时无法行动。", "余 %.1f 秒" % player.storm_controller.stun_remaining)
	if not player.storm_controller.slows.is_empty(): _row(rows, "风暴减速", "身处风暴中，移动速度下降。", "离开风暴后解除")
	var control: Node = player.get_node_or_null("FacilityControlEffect")
	if control != null:
		if control.root_remaining > 0: _row(rows, "禁锢", "暂时无法移动。", "余 %.1f 秒" % control.root_remaining)
		if control.vulnerable_remaining > 0: _row(rows, "易伤", "承受伤害增加。", "余 %.1f 秒" % control.vulnerable_remaining)
		if control.permanent_factor < 1: _row(rows, "陷阱减速", "移动速度下降。", "本局")
		if control.slow_remaining > 0: _row(rows, "临时减速", "移动速度下降。", "余 %.1f 秒" % control.slow_remaining)
	if player.is_carrying_facility() and player._is_daytime_facility_rearrange_active(): _row(rows, "搬运设施", "移速下降。设施亲和可允许冲刺并加速。", "放下后解除")

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo(): return
	# Mouse clicks must reach the tab buttons and scroll area, including when
	# the selected category contains no entries.
	if event is InputEventMouse: return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_orders") and category == 1:
		toggle_description_mode()
	elif preload("res://Scripts/Input/GameKeys.gd").cancel(event): close()
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left") or event.is_action_pressed("order_previous"): _select(category - 1)
	elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right") or event.is_action_pressed("order_next"): _select(category + 1)
