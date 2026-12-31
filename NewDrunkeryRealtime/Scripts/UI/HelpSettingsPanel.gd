extends CanvasLayer

const Style = preload("res://Scripts/UI/AtelierStyle.gd")
const Audio = preload("res://Scripts/Audio/AudioCue.gd")
const Keys = preload("res://Scripts/Input/GameKeys.gd")
const PAGES = [
	["基本操作"], ["料理与熟成度"], ["组合、盘子与酒水"], ["客人、甜品与营业"], ["魔力"], ["祝福、技能与强化"], ["采集与战斗"], ["夜间与设施"], ["选择菜单"], ["BOSS日"], ["地图机制"], ["沙冠巨虫"], ["金甲蝎王"], ["沙暴秃鹫"], ["沙宴巨蜥"]
]
const PAGE_ROWS = [
	[{"icon":"res://ArtResource/UI/move.svg", "title":"移动", "text":"WASD"}, {"icon":"res://ArtResource/UI/attack.svg", "title":"战斗", "text":"L 攻击 · Space 冲刺"}, {"icon":"res://ArtResource/Kitchen/plate.svg", "title":"互动", "text":"J 取放/上菜 · K 互动"}],
	[{"icon":"res://ArtResource/Generated/Process/cut.svg", "title":"切", "text":"K 加工 · J 取走"}, {"icon":"res://ArtResource/Generated/Process/roast_rare.svg", "title":"烤 1", "text":"微生"}, {"icon":"res://ArtResource/Generated/Process/roast_medium.svg", "title":"烤 2", "text":"半熟"}, {"icon":"res://ArtResource/Generated/Process/roast_well.svg", "title":"烤 3", "text":"全熟；再继续会烤糊"}, {"icon":"res://ArtResource/Generated/Process/grind_coarse.svg", "title":"磨 1", "text":"粗磨"}, {"icon":"res://ArtResource/Generated/Process/grind_fine.svg", "title":"磨 2", "text":"细磨"}],
	[{"icon":"res://ArtResource/Cooker/assembly_station.svg", "title":"组合", "text":"半成品 J 放入 · K 组合；左右各两格，BOSS食材放中央"}, {"icon":"res://ArtResource/Kitchen/plate.svg", "title":"盘子", "text":"组合台可预存净盘"}, {"icon":"res://ArtResource/Kitchen/dirty_plate.svg", "title":"清洗", "text":"脏盘放入净化池"}, {"icon":"res://ArtResource/Kitchen/drink_barrel.svg", "title":"酒水", "text":"酒桶投料；酒水自带杯子"}],
	[{"icon":"res://ArtResource/UI/customer_order.svg", "title":"接单", "text":"K 接单 · J 上菜"}, {"icon":"res://ArtResource/Generated/Dish/dish_qingmei_sweet_bowl.svg", "title":"甜品", "text":"每位客人一次，恢复耐心"}, {"icon":"res://ArtResource/UI/service_clock.svg", "title":"营业", "text":"时间条：灰蓝备菜、金色营业，从上往下消耗；最后30秒倒计时。客人持续到店，满座等位"}, {"icon":"res://ArtResource/UI/reputation.svg", "title":"声望", "text":"初始1000，跨日保留；上菜恢复，完美营业额外+100；归零则结束"}],
		[{"icon":"res://ArtResource/UI/Shop/magic_capacity.svg", "title":"魔力", "text":"每日开局为上限的50%；冲刺和小技能按标注消耗。"}],
		[{"icon":"res://ArtResource/UI/forage_point.svg", "title":"采集", "text":"K 搜寻；松开可中断；完成后用方向键选择结果"}, {"icon":"res://ArtResource/Generated/Ingredient/meat_white.svg", "title":"掉落", "text":"普通掉落触碰自动拾取"}, {"icon":"downed_player", "title":"倒地", "text":"15秒后以10%生命复活；夜间回满"}],
		[{"icon":"res://ArtResource/Events/merchant.svg", "title":"商店", "text":"设施强化、设施、食材补给"}, {"icon":"res://ArtResource/Restaurant/goddess_statue.svg", "title":"祝福", "text":"可刷新；次数全局共享；BOSS 日可传送到战斗区入口"}, {"icon":"res://ArtResource/Restaurant/prep_table.svg", "title":"布局", "text":"白天搬运不耗魔力，但会减速"}, {"icon":"res://ArtResource/UI/service_clock.svg", "title":"营业", "text":"右上角开始营业"}],
	[{"icon":"res://ArtResource/UI/customer_order.svg", "title":"预选", "text":"J 暂存新菜"}, {"icon":"res://ArtResource/UI/menu_confirm.svg", "title":"确认", "text":"Space 确定 · K 返回"}, {"icon":"res://ArtResource/UI/recipe.svg", "title":"配方", "text":"图鉴随时查看"}],
	[{"icon":"res://ArtResource/Generated/Enemy/sandworm_boss.svg", "title":"BOSS敌人", "text":"带预警的专属机制"}, {"icon":"res://ArtResource/UI/customer_order.svg", "title":"BOSS客人", "text":"酒水 → 小菜 → 主菜"}, {"icon":"res://ArtResource/Generated/Ingredient/sandworm_core.svg", "title":"专属食材", "text":"BOSS主菜需五种材料，含对应专属食材"}]
]

var root: Control
var body: Label
var heading: Label
var page_icon: TextureRect
var page_rows_root: HBoxContainer
var page_index_root: VBoxContainer
var page_detail_root: VBoxContainer
var page := 0
var settings := false
var was_paused := false
var sliders: Array[HSlider] = []
var selected_slider := 0
var slider_names: Array[Label] = []
var directory_buttons: Array[Button] = []
var directory_scroll: ScrollContainer
var settings_tab := 0
var audio_column: VBoxContainer
var binding_panel: VBoxContainer
var settings_tabs: Array[Button] = []

func _ready() -> void:
	layer = 130
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	Keys.manager().bindings_changed.connect(_refresh_binding_hints)

func open_manual() -> void:
	_open(false)

func open_settings() -> void:
	_open(true)

func _open(show_settings: bool) -> void:
	was_paused = get_tree().paused
	get_tree().paused = true
	settings = show_settings
	page = 0
	selected_slider = 0
	settings_tab = 0
	_rebuild()
	show()

func close() -> void:
	Audio.play_ui(&"ui_cancel")
	if is_instance_valid(binding_panel): binding_panel.cancel_capture()
	hide()
	get_tree().paused = was_paused

func _rebuild() -> void:
	if is_instance_valid(root):
		root.free()
	binding_panel = null
	sliders.clear()
	slider_names.clear()
	settings_tabs.clear()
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
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	margin.add_child(column)
	heading = _label("设置" if settings else "说明书", 38)
	column.add_child(heading)
	if settings:
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 16)
		column.add_child(tabs)
		for index in range(2):
			var tab := Button.new()
			tab.text = "声音" if index == 0 else "按键设置"
			tab.custom_minimum_size = Vector2(220, 50)
			tab.add_theme_font_size_override("font_size", 25)
			tab.focus_mode = Control.FOCUS_NONE
			tab.pressed.connect(_select_settings_tab.bind(index))
			tab.set_meta("audio_cue", &"ui_tab")
			tabs.add_child(tab)
			settings_tabs.append(tab)
		audio_column = VBoxContainer.new()
		audio_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		audio_column.add_theme_constant_override("separation", 28)
		column.add_child(audio_column)
		var audio := Audio.manager()
		for bus: StringName in [&"Music", &"SFX"]:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 30)
			audio_column.add_child(row)
			var text := _label("音乐" if bus == &"Music" else "音效", 30)
			text.custom_minimum_size.x = 110
			row.add_child(text)
			slider_names.append(text)
			var slider := HSlider.new()
			slider.min_value = 0
			slider.max_value = 1
			slider.step = .01
			slider.value = float(audio.volume_controls.get(bus, .8)) if audio != null else .8
			slider.custom_minimum_size = Vector2(700, 64)
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(slider)
			var percent := _label("%d%%" % roundi(slider.value * 100), 30)
			row.add_child(percent)
			slider.value_changed.connect(func(value: float) -> void:
				Audio.play_ui(&"ui_move")
				percent.text = "%d%%" % roundi(value * 100)
				if audio != null: audio.set_volume(bus, value))
			sliders.append(slider)
		audio_column.add_child(_label("滑块调整 · 0% 静音", 23))
		binding_panel = preload("res://Scripts/UI/InputBindingPanel.gd").new()
		binding_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(binding_panel)
		_select_settings_tab(0)
		_refresh_slider_focus()
	else:
		page_rows_root = HBoxContainer.new()
		page_rows_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page_rows_root.add_theme_constant_override("separation", 28)
		column.add_child(page_rows_root)
		directory_scroll = ScrollContainer.new()
		directory_scroll.custom_minimum_size.x = 280
		directory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page_rows_root.add_child(directory_scroll)
		page_index_root = VBoxContainer.new()
		page_index_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page_index_root.add_theme_constant_override("separation", 8)
		directory_scroll.add_child(page_index_root)
		directory_buttons.clear()
		for index in range(PAGES.size()):
			var entry := Button.new()
			entry.text = PAGES[index][0]
			entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
			entry.custom_minimum_size = Vector2(250, 48)
			entry.add_theme_font_size_override("font_size", 23)
			entry.add_theme_stylebox_override("hover", Style.panel(true))
			entry.pressed.connect(_select_page.bind(index))
			entry.set_meta("audio_cue", &"ui_move")
			page_index_root.add_child(entry)
			directory_buttons.append(entry)
		var detail_scroll := ScrollContainer.new()
		detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page_rows_root.add_child(detail_scroll)
		page_detail_root = VBoxContainer.new()
		page_detail_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page_detail_root.add_theme_constant_override("separation", 14)
		detail_scroll.add_child(page_detail_root)
		_refresh_page()
	var back := Button.new()
	back.name = "SettingsBack"
	back.text = Keys.text("返回 · Esc / K")
	back.custom_minimum_size.y = 56
	back.add_theme_font_size_override("font_size", 23)
	back.pressed.connect(close)
	back.set_meta("audio_cue", &"ui_cancel")
	column.add_child(back)

func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Style.LIGHT)
	return label

func _turn_page(delta: int) -> void:
	_select_page(wrapi(page + delta, 0, PAGES.size()))

func _select_page(index: int) -> void:
	if page != index: Audio.play_ui(&"ui_move")
	page = index
	_refresh_page()
	if directory_scroll != null:
		directory_scroll.ensure_control_visible(directory_buttons[page])

func _page_entries() -> Array:
	if page == 5:
		return [
			{"icon":"res://ArtResource/UI/small_skill.svg", "title":"小技能", "text":"U 释放；短冷却，消耗魔力，提供移动或工作上的帮助。"},
			{"icon":"res://ArtResource/UI/ultimate_skill.svg", "title":"大技能", "text":"I 释放；加工、采集、击杀与上菜积攒独立能量。高价值料理和强敌给予更多能量；暂停时停止。"},
			{"icon":"res://ArtResource/UI/small_skill.svg", "title":"技能强化", "text":"升级后可选择技能变种与强化；先看效果和魔力图标标注的新消耗。"},
			{"icon":"res://ArtResource/Restaurant/goddess_statue.svg", "title":"祝福", "text":"夜间面对女神像 J 祈福；L 刷新，次数整局共享。TAB 切换简述与详细。"},
			{"icon":"res://ArtResource/UI/ultimate_skill.svg", "title":"祝福&强化", "text":"Esc 中分为技能、祝福、额外效果；额外效果包含本局强化与削弱，并显示短期效果剩余时间。"}]
	# The skill reference has its own directory entry; the other topics retain
	# their authored base rows below.
	var topic := page - 1 if page > 5 else page
	if topic < PAGE_ROWS.size():
		var rows: Array = PAGE_ROWS[topic].duplicate(true)
		if topic == 2:
			rows.append({"icon":"res://ArtResource/UI/recipe.svg", "title":"配方与收益", "text":"酒水中级用两种、高级三种；其他料理中级三种、高级四种。甜品三道中级、两道高级，都含酒。初级只用中区原料，中级不需右区原料。"})
			rows.append({"icon":"res://ArtResource/Restaurant/prep_table.svg", "title":"暂存", "text":"生食材可 J 放地上；半成品请放到桌子、盘子、组合台或履带。履带自动向出口相邻设施投料，遵循同样的容量、食材与耗魔规则；无法接收时等待。"})
			rows[1].text = "洗好后从盘架 J 取净盘，再 J 存回组合台，做完料理即可直接装盘取走；酒水不需盘子。净化池仅作临时存放。"
			rows[0].text = "材料正确且制作方法正确即可组合；熟成度不在记录中也能完成，但上菜收益会降低。材料错误会产出垃圾。"
		if topic == 3:
			rows.append({"icon":"res://ArtResource/Facilities/conveyor.svg", "title":"履带上菜", "text":"出口对准对应桌子，给已接单客人自动送菜或甜品；熟成度不符也能上菜，收益照常降低。"})
			rows.append({"icon":"res://ArtResource/Kitchen/dirty_plate.svg", "title":"收盘", "text":"履带上菜的脏盘留在桌上。客人离开后也要收盘，下一位才能入座；J 收盘，手持脏盘可继续叠拿，整叠放入净化池后逐个洗。"})
			rows[2].text = "时间条先显示备菜剩余时间，归零后切换营业倒计时；灰蓝备菜、金色营业。客人持续到店，满座等位。"
			rows.append({"icon":"res://ArtResource/UI/customer_order.svg", "title":"精英客人", "text":"接单一次，逐道上菜；菜品越多，等餐时间越长。上菜恢复部分耐心。Tab 收起后保留桌号和当前菜品。"})
			rows.append({"icon":"res://ArtResource/UI/customer_order.svg", "title":"上菜口", "text":"统一位于料理区下方。开局三个，第三天开放第四个，第五天开放第五个。金色桌号对应上菜口，顶部数字是当日订单序号。"})
			rows.append({"icon":"res://ArtResource/UI/service_clock.svg", "title":"等位", "text":"满座仍会来客，独立提示显示首位客人的耐心；等位超时会损失声望。"})
			rows.append({"icon":"res://ArtResource/UI/service_clock.svg", "title":"闭店收尾", "text":"最后5秒有未完成服务时停止新增来客；否则将原定这5秒内到达的最后一位客人提前至剩余5秒。闭店后所有已入座客人保留，仍可点单和上菜，耐心流失逐渐加快；自然超时照常扣声望。"})
		if topic == 4:
			rows[0].text = "初始上限10点；每日备菜开始时为上限的50%。冲刺、小技能和部分设施消耗魔力；大技能使用独立能量。"
			rows.append({"icon":"res://ArtResource/UI/forage_point.svg", "title":"恢复与成长", "text":"采集、击杀与时间回魔；升级增加上限，商店和祝福也能强化魔力。"})
			rows.append({"icon":"res://ArtResource/UI/Shop/magic_capacity.svg", "title":"魔力条", "text":"蓝色色块逐渐填满后恢复1点；技能旁显示每次消耗，使用前留意余量。"})
		if topic == 5:
			rows[0].text = "K 搜寻；松开可中断，成功后按方向键选择采集结果。"
			rows.append({"icon":"res://ArtResource/UI/attack.svg", "title":"击杀掉落", "text":"普通掉落触碰自动入库；BOSS 食材需要主动拾取。"})
		if topic == 7:
			rows[0].title = "搭配菜单"
			rows[0].text = "夜间在组合台选择本局已解锁菜谱：3酒水、2小菜、2主菜，甜品最多1道，可不选。第一日菜单固定。"
			rows[1].text = "Space 选择；同类已满时选择替换对象。完整菜单自动保存，K 返回；缺少必选菜品时需先补齐。换下的菜谱仍可再次选择。"
			rows.append({"icon":"res://ArtResource/UI/recipe.svg", "title":"新菜谱", "text":"第1—6日营业结束后，系统按日程自动解锁三道新菜谱。加入菜谱库后可自由搭配，不会自动替换当日菜单。"})
			rows.append({"icon":"res://ArtResource/UI/recipe.svg", "title":"搭配目标", "text":"界面显示各日中高级菜品目标；高级可替代中级，甜品不计。"})
			rows.append({"icon":"res://ArtResource/UI/customer_order.svg", "title":"今日热门", "text":"每日有2—3道热门菜，菜单中可预览，备菜开始时固定。相同等级内点单权重为其他菜的4倍；营业时金币上方可随时查看。"})
			rows.append({"icon":"res://ArtResource/Generated/Ingredient/golden_wheat.svg", "title":"有味预览", "text":"原料去重、酒水还原酿造原料；甜品不计。界面预览菜单的原料与等级加成。"})
			rows.append({"icon":"res://ArtResource/UI/ultimate_skill.svg", "title":"最终日有味", "text":"最终日，有味总加成同时提高正常订单的上菜能量与魔力自然恢复速度。甜品、BOSS订单及其他能量来源不额外加成，采集和击杀回魔不变。"})
		if topic == 6:
			rows.append({"icon":"res://ArtResource/UI/ultimate_skill.svg", "title":"夜间试用", "text":"魔力与能量持续补足，可反复冲刺和试技能；生命回满。开门清除试用效果，魔力设为上限50%。"})
			rows[3].text = "夜间面对组合台 K 打开菜单，再点击右上角开始营业或按 L；确认当日难度后开门。"
			rows.remove_at(1)
			rows[1].text = "K 搬起或放下，搬起后 L 旋转；组合台固定。白天搬运不耗魔力，但会减速且不能冲刺；夜间正常。"
		if topic == 1:
			return [
				{"icon":"res://ArtResource/Generated/Process/cut.svg", "title":"切", "text":"食材 J 放入，K 加工；完成后 J 取走。"},
				{"icon":"res://ArtResource/Generated/Process/roast_rare.svg", "icons":["res://ArtResource/Generated/Process/roast_rare.svg", "res://ArtResource/Generated/Process/roast_medium.svg", "res://ArtResource/Generated/Process/roast_well.svg"], "title":"烤 · 微生／半熟／全熟", "text":"J 放入后自动烤制；按对应熟成度取走。第三阶段后继续加热会烤糊。"},
				{"icon":"res://ArtResource/Generated/Process/grind_coarse.svg", "icons":["res://ArtResource/Generated/Process/grind_coarse.svg", "res://ArtResource/Generated/Process/grind_fine.svg"], "title":"磨 · 粗磨／细磨", "text":"K 加工，第一阶段为粗磨，继续加工为细磨；J 取走。"},
				{"icon":"res://ArtResource/UI/brew_badge.svg", "title":"酿酒", "text":"生食材 J 投入酒桶，酿好后 J 取酒；酒水不用盘子。配方中的水滴角标表示需要酿造。"}]
		if topic == 8:
			rows[0].text = "备菜开始时 BOSS 就会出现；击败后带回专属食材，并提前准备其他配料。"
			rows[1].text = "营业结束后先有30秒收尾时间，现有普通订单保留。BOSS团体客人随后入场，共享一条耐心；没有空桌的成员会候场，但耐心仍持续流失。各桌独立推进菜品，全部订单完成后宴会结束。"
			rows.append({"icon":"res://ArtResource/Restaurant/goddess_statue.svg", "title":"女神像传送", "text":"BOSS 存活时，面对女神像按 J 传送到战斗区安全入口；先放下搬运的设施。食材可以随身携带，回程步行。"})
			rows.append({"icon":"res://ArtResource/UI/service_clock.svg", "title":"BOSS宴会", "text":"营业结束并收尾30秒后，团体客人到来，停止普通迎客与传单招客，保留现有普通客人。右侧时间条显示共享耐心、已完成菜数和候场人数。小BOSS宴会3位、7道菜、210秒；最终宴会5位、10道菜、240秒。全部完成后闭店，剩余耐心越多，额外奖励越高。"})
			rows.append({"icon":"res://ArtResource/UI/reputation.svg", "title":"共享耐心", "text":"团体拒绝冰水，接受甜品；耐心恢复仅发挥理论效果的10%。降至50%触发狂暴，耐心下降加快25%，恢复后也不取消。归零后每秒扣声望，最初每秒3点，每累计5秒提高1点，累计超时60秒基础扣510点。恢复耐心会暂停累计，重新归零后延续进度。"})
		return rows
	if topic == 9:
		return [
			{"icon":"res://ArtResource/Generated/Enemy/sand_scarab_enemy.svg", "title":"圣甲虫", "text":"三格血条：普通轻击掉一格，重击直接击杀。偷取和逃跑读条期间都能攻击，击杀夺回食材。"},
			{"icon":"res://ArtResource/Tutorial/wind_pad.svg", "title":"风沙跳板", "text":"留意地面风向与落点；踩上会被送出一段距离，提前选好路线。"},
			{"icon":"res://ArtResource/Tutorial/quicksand.svg", "title":"流沙", "text":"尽快离开沙圈，避免拖拽、伤害与操作干扰；不要站在原地加工。"},
			{"icon":"res://ArtResource/Generated/Enemy/vulture_boss.svg", "title":"风暴", "text":"看清预警方向，避开沿途墙壁和设施，防止被吹飞后撞击受伤。"},
			{"icon":"res://ArtResource/UI/service_clock.svg", "title":"营业前说明", "text":"首次出现的地图机制、当日 BOSS 会展示卡片；停留至少3秒后按任意键继续，之后可在说明书回顾。"}]
	var bosses := preload("res://Scripts/UI/CodexController.gd").new()
	var ids := [&"sandworm_boss", &"scorpion_boss", &"vulture_boss", &"monitor_boss"]
	var result: Array = []
	for entry: Dictionary in bosses._get_enemy_entries():
		if entry.id == ids[topic - 10]:
			for paragraph: String in String(entry.body).split("\n\n")[0].split("\n"):
				var colon := paragraph.find("：")
				result.append({"icon":"res://ArtResource/Generated/Enemy/%s.svg" % entry.id, "title":paragraph.substr(0, colon) if colon >= 0 else PAGES[page][0], "text":paragraph.substr(colon + 1) if colon >= 0 else paragraph})
	bosses.free()
	return result

func _refresh_page() -> void:
	heading.text = "说明书 · %s     %d / %d" % [PAGES[page][0], page + 1, PAGES.size()]
	if page_rows_root == null:
		return
	for index in range(directory_buttons.size()):
		directory_buttons[index].add_theme_stylebox_override("normal", Style.panel(index == page))
	for child in page_detail_root.get_children():
		child.free()
	for data: Dictionary in _page_entries():
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.panel())
		page_detail_root.add_child(card)
		var margin := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 14)
		card.add_child(margin)
		var index_row := HBoxContainer.new()
		index_row.add_theme_constant_override("separation", 10)
		index_row.custom_minimum_size = Vector2(0, 58)
		var icon: Control
		if String(data.get("icon", "")) == "downed_player":
			icon = preload("res://Scripts/UI/HelpDownedIcon.gd").new()
		else:
			var texture_icon := TextureRect.new()
			texture_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			texture_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			texture_icon.texture = load(String(data.get("icon", ""))) as Texture2D
			icon = texture_icon
		icon.custom_minimum_size = Vector2(44, 44)
		icon.tooltip_text = String(data.get("title", ""))
		index_row.add_child(icon)
		var text_column := VBoxContainer.new()
		text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		index_row.add_child(text_column)
		var title := _label(String(data.get("title", "")), 25)
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text_column.add_child(title)
		if data.has("icons"):
			var badges := HBoxContainer.new()
			badges.add_theme_constant_override("separation", 10)
			text_column.add_child(badges)
			for path: String in data.icons:
				var badge := TextureRect.new()
				badge.texture = load(path)
				badge.custom_minimum_size = Vector2(36, 36)
				badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				badges.add_child(badge)
		margin.add_child(index_row)
		var content := String(data.get("text", "")).replace("Space 冲刺", "{dash_key} 冲刺")
		content = Keys.text(content).replace("{dash_key}", Keys.label(&"dash"))
		var detail := _label(content, 23)
		detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_column.add_child(detail)

func _refresh_slider_focus() -> void:
	for index in range(slider_names.size()):
		slider_names[index].modulate = Color("ffda83") if index == selected_slider else Color.WHITE

func _input(event: InputEvent) -> void:
	if not visible: return
	if settings and is_instance_valid(binding_panel) and binding_panel.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton: return
	if not event.is_pressed() or event.is_echo() or not (event is InputEventKey or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if Keys.cancel(event):
		close()
	elif settings:
		if event.is_action_pressed("order_previous") or event.is_action_pressed("order_next"):
			_select_settings_tab(1 - settings_tab)
		elif settings_tab == 0 and (event.is_action_pressed("move_up") or event.is_action_pressed("ui_up") or event.is_action_pressed("move_down") or event.is_action_pressed("ui_down")):
			Audio.play_ui(&"ui_move")
			selected_slider = 1 - selected_slider
			_refresh_slider_focus()
		elif settings_tab == 0:
			if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"): sliders[selected_slider].value -= .05
			elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"): sliders[selected_slider].value += .05
	else:
		if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left") or event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"): _turn_page(-1)
		elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right") or event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"): _turn_page(1)

func _select_settings_tab(index: int) -> void:
	if settings_tab != index: Audio.play_ui(&"ui_tab")
	settings_tab = index
	audio_column.visible = index == 0
	binding_panel.visible = index == 1
	for at in range(settings_tabs.size()): settings_tabs[at].add_theme_stylebox_override("normal", Style.panel(at == index))
	var hint := root.find_child("SettingsBack", true, false) as Button
	if hint != null: hint.text = Keys.text("返回 · Esc / K")

func _refresh_binding_hints() -> void:
	if not visible or not is_instance_valid(root): return
	var back := root.find_child("SettingsBack", true, false) as Button
	if back != null: back.text = Keys.text("返回 · Esc / K")
