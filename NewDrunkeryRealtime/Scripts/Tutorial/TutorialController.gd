extends Node2D

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Style = preload("res://Scripts/UI/AtelierStyle.gd")
const Layout = preload("res://Scripts/Tutorial/TutorialFacilityLayout.gd")
const SpawnSafety = preload("res://Scripts/Tutorial/TutorialSpawnSafety.gd")

signal order_exclusions_changed()

var main: Node
var flow: Node
var player: Node2D
var step := 0
var events: Dictionary = {}
var visited: Dictionary = {}
var ready_to_advance := false
var lesson_title: Label
var lesson_body: Label
var checklist: Label
var next_button: Button
var previous_button: Button
var hud: CanvasLayer
var panel: PanelContainer
var forage: Node2D
var enemy: Node2D
var highlight_nodes: Array[Node2D] = []
var supply_clock := 0.0
var completed := false
var completion_layer: CanvasLayer
var completion_panel: PanelContainer
var completion_opened_frame := -1
var facility_templates: Dictionary = {}
var lesson_nodes: Array[Node] = []
var lesson_bounds := Rect2()
var lesson_progression_snapshot: Dictionary = {}
var built_lesson_names: Dictionary = {}
var purchased_facilities: Array[Node] = []
var purchased_homes: Dictionary = {}
var chapter_complete_time := 0.0
var spawn_check_revision := 0
# Shared production map, with a compact teaching circuit around the island.
const CONTINUOUS_LAYOUT = {
	"StorageCabinetCrispSprout": Vector2(1856, 960), "CuttingStation": Vector2(2112, 960), "AssemblyStation": Vector2(2368, 1280),
	"PlateSink": Vector2(1792, 1344), "TestServingCounter": Vector2(1664, 1856),
	"StorageCabinetGoldenWheat": Vector2(1856, 1600), "BakeCooker": Vector2(1856, 1728),
	"StorageCabinetSunnyBerry": Vector2(2624, 1600), "GrindCooker": Vector2(2624, 1728),
	"TutorialPrepTableA": Vector2(2112, 1600), "TutorialPrepTableB": Vector2(2368, 1600),
	"TrashBin": Vector2(2496, 960), "FixedBarrelLeftA": Vector2(1344, 1216),
	"TestTable": Vector2(1472, 1088),
	"TutorialDishTable": Vector2(1728, 1088), "TutorialMainTable": Vector2(1984, 1088),
	"NightMerchant": Vector2(2304, 320), "BlessingStatue": Vector2(2240, 704)
}
const LESSON_SPAWNS = {
	0: Vector2(1920, 1216), 1: Vector2(1920, 1216), 2: Vector2(1984, 1472),
	3: Vector2(2432, 704), 4: Vector2(1536, 1216), 5: Vector2(1536, 1216),
	6: Vector2(2304, 384), 7: Vector2(2304, 384), 8: Vector2(2432, 256),
	9: Vector2(2112, 832), 10: Vector2(2432, 832), 11: Vector2(2432, 832)
}

var earned_gold := 0
var earned_xp := 0
var info_page := 0
var info_button: Button
var actions: VBoxContainer
var ui_highlight: Panel
var magic_hint: Label
var drop_stock_before := 0
var practice_time_remaining := 180.0
var assembly_error: Dictionary = {}

const TITLES = ["制作第一道料理", "盘子、接单与上菜", "搬运、烤制与研磨", "酒水与菜品", "甜品额外招待", "精英客人的逐道点单", "收益与商店", "采集补充库存", "战斗与掉落", "小技能与大技能", "菜单与夜间生活", "BOSS日与特殊客人"]
const SHOP := 6
const FORAGE := 7
const COMBAT := 8
const SKILLS := 9
const NIGHT := 10
const BOSS := 11
const LAYOUTS = [
	{"StorageCabinetCrispSprout": Vector2(384, 384), "CuttingStation": Vector2(640, 384), "AssemblyStation": Vector2(960, 512), "TrashBin": Vector2(1152, 768)},
	{"AssemblyStation": Vector2(384, 512), "PlateSink": Vector2(768, 768), "TestServingCounter": Vector2(1152, 384), "TrashBin": Vector2(1152, 768)},
	{"StorageCabinetGoldenWheat": Vector2(384, 384), "BakeCooker": Vector2(640, 384), "StorageCabinetSunnyBerry": Vector2(896, 384), "GrindCooker": Vector2(1152, 384), "TutorialPrepTableA": Vector2(384, 704), "TutorialPrepTableB": Vector2(640, 704), "TrashBin": Vector2(1152, 768)},
	{"StorageCabinetCrispSprout": Vector2(384, 384), "FixedBarrelLeftA": Vector2(704, 384), "TestServingCounter": Vector2(1088, 384)},
	{"TestTable": Vector2(384, 384), "TestServingCounter": Vector2(1088, 384), "PlateSink": Vector2(768, 768), "TutorialDishTable": Vector2(384, 768)},
	{"TestTable": Vector2(384, 384), "TutorialDishTable": Vector2(640, 384), "TutorialMainTable": Vector2(896, 384), "TestServingCounter": Vector2(1216, 512), "PlateSink": Vector2(768, 768)},
	{"NightMerchant": Vector2(512, 384)}, {}, {},
	{"StorageCabinetCrispSprout": Vector2(384, 384), "CuttingStation": Vector2(640, 384), "TestTable": Vector2(896, 384)},
	{"BlessingStatue": Vector2(640, 384), "BakeCooker": Vector2(1024, 384)},
	{}
]
const MAP_SIZES = [Vector2(1152, 768), Vector2(1280, 768), Vector2(1408, 896), Vector2(1152, 768), Vector2(1152, 768), Vector2(1280, 768), Vector2(768, 640), Vector2(1024, 768), Vector2(1152, 768), Vector2(1152, 768), Vector2(1280, 768), Vector2(1280, 768)]
var highlight_clock := 0.0
var target_label: Label
var last_guide_text := ""
var route_active := false
var route_display_position := Vector2.ZERO
var guide_portrait: Control

func setup(scene: Node) -> void:
	main = scene
	step = clampi(int(main.run_setup.get("tutorial_step", 0)), 0, BOSS)
	flow = main.get_node("LevelFlowController")
	player = main.get_node("Player")
	main.get_node("OrderHud").hide_unaccepted_orders = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 180
	flow.order_manager.order_completed.connect(_record_service)
	flow.order_manager.dessert_served.connect(_record_dessert)
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow._set_overlay_visible(false)
	flow._stop_map_mechanisms()
	flow.battle_manager.reset_runtime_state()
	flow.battle_manager.set_process(false)
	flow.support_facility_spawn_origin = Vector2(2624, 1728)
	flow.order_manager.set_process(false)
	main.get_node("PrototypeLabel").hide()
	var keep = ["PrototypeMap", "Player", "Camera2D", "OrderHud", "RunStatusHud", "OrderManager", "StorageManager", "BattleManager", "ScarabMechanismController", "QuicksandMechanismController", "WindSandMechanismController", "LevelFlowController", "LevelRefs", "CuttingStation", "BakeCooker", "GrindCooker", "AssemblyStation", "TestTable", "FixedBarrelLeftA", "TestServingCounter", "NightMerchant", "BlessingStatue", "PlateSink", "TrashBin", "StorageCabinetCrispSprout", "StorageCabinetGoldenWheat", "StorageCabinetSunnyBerry", "TutorialController"]
	for child: Node in main.get_children():
		if child is Node2D and child.name not in keep:
			child.free()
	for name: String in ["StorageCabinetCrispSprout", "StorageCabinetGoldenWheat", "StorageCabinetSunnyBerry", "CuttingStation", "BakeCooker", "GrindCooker", "AssemblyStation", "TestTable", "FixedBarrelLeftA", "PlateSink", "TrashBin", "NightMerchant", "BlessingStatue", "TestServingCounter"]:
		var original: Node = main.get_node(name)
		var template := PackedScene.new()
		template.pack(original)
		facility_templates[name] = template
		original.free()
	flow.progression_state.menu_non_drink_ids.assign([Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID])
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	preload("res://Scripts/Audio/AudioCue.gd").play_music(&"tutorial")
	flow.run_context.selected_order_group = {"day_index": 0, "tutorial": true, "map_mechanism_ids": [], "menu_dish_ids": flow.progression_state.get_menu_dish_ids()}
	flow.night_shop_controller.purchase_completed.connect(func(_gold: int) -> void: record_event(&"purchase"))
	flow.night_shop_controller.purchase_completed.connect(_register_purchased_facilities)
	target_label = _label(64)
	target_label.add_theme_color_override("font_color", Color("ffea90"))
	target_label.add_theme_color_override("font_outline_color", Color("3c2b16"))
	target_label.add_theme_constant_override("outline_size", 6)
	target_label.text = "↓"
	target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	target_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_label.size = Vector2(112, 96)
	_build_hud()
	lesson_progression_snapshot = flow.progression_state.get_snapshot()
	_reset_practice()
	get_tree().paused = false
	player.suppress_action_inputs_until_release()

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 75
	add_child(hud)
	# Screen-edge guidance must not inherit the moving world's transform.
	hud.add_child(target_label)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 26
	panel.offset_top = -174
	panel.offset_right = -26
	panel.offset_bottom = -20
	panel.add_theme_stylebox_override("panel", Style.panel())
	hud.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 25)
	margin.add_child(row)
	guide_portrait = preload("res://Scripts/Tutorial/TutorialGuideNPC.gd").new()
	guide_portrait.name = "GuidePortrait"
	row.add_child(guide_portrait)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	row.add_child(column)
	lesson_title = _label(29)
	column.add_child(lesson_title)
	lesson_body = _label(22)
	lesson_body.custom_minimum_size.y = 66
	column.add_child(lesson_body)
	info_button = Button.new()
	info_button.text = preload("res://Scripts/Input/GameKeys.gd").text("下一句  ·  Enter")
	info_button.custom_minimum_size = Vector2(240, 44)
	info_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	info_button.add_theme_font_size_override("font_size", 23)
	info_button.add_theme_stylebox_override("normal", Style.panel(true))
	info_button.focus_mode = Control.FOCUS_NONE
	info_button.pressed.connect(_next_info_page)
	info_button.visible = false
	column.add_child(info_button)
	actions = VBoxContainer.new()
	hud.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	actions.offset_left = -370
	actions.offset_right = -26
	actions.offset_top = 24
	actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actions.add_theme_constant_override("separation", 10)
	var action_theme := Theme.new()
	action_theme.default_font_size = 23
	action_theme.set_stylebox("normal", "Button", Style.panel())
	action_theme.set_stylebox("hover", "Button", Style.panel(true))
	action_theme.set_stylebox("pressed", "Button", Style.panel(true))
	actions.theme = action_theme
	checklist = _label(21)
	actions.add_child(checklist)
	next_button = Button.new()
	next_button.text = preload("res://Scripts/Input/GameKeys.gd").text("完成当前练习后继续")
	next_button.pressed.connect(_skip_to_next)
	actions.add_child(next_button)
	var retry := Button.new()
	retry.text = preload("res://Scripts/Input/GameKeys.gd").text("重置 / 补给  ·  F5")
	retry.pressed.connect(_reset_practice)
	actions.add_child(retry)
	var leave := Button.new()
	leave.text = "退出教学"
	leave.pressed.connect(_leave)
	actions.add_child(leave)
	for button: Node in actions.get_children():
		if button is Button:
			button.custom_minimum_size.y = 52
			button.focus_mode = Control.FOCUS_NONE
	previous_button = Button.new()
	previous_button.text = "上一项教学"
	previous_button.theme = action_theme
	previous_button.custom_minimum_size = Vector2(230, 52)
	previous_button.focus_mode = Control.FOCUS_NONE
	previous_button.pressed.connect(_previous_lesson)
	actions.add_child(previous_button)
	actions.move_child(previous_button, 1)

	ui_highlight = Panel.new()
	ui_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var highlight_style := StyleBoxFlat.new()
	highlight_style.bg_color = Color(1, .86, .3, .06)
	highlight_style.border_color = Color("ffe199")
	highlight_style.set_border_width_all(4)
	highlight_style.set_corner_radius_all(12)
	ui_highlight.add_theme_stylebox_override("panel", highlight_style)
	hud.add_child(ui_highlight)
	magic_hint = _label(22)
	magic_hint.text = "魔力 · U 消耗 / 自动恢复"
	magic_hint.position = Vector2(1460, 590)
	magic_hint.size = Vector2(420, 34)
	magic_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(magic_hint)
	actions.item_rect_changed.connect(_on_order_exclusion_changed)
	actions.visibility_changed.connect(_on_order_exclusion_changed)
	hud.visibility_changed.connect(_on_order_exclusion_changed)
	var refs: LevelRefs = LevelRefs.find_from(self)
	if refs != null and refs.get_order_hud() != null:
		refs.get_order_hud().register_exclusion_provider(self)

func _on_order_exclusion_changed() -> void:
	order_exclusions_changed.emit()

func _next_info_page() -> void:
	info_page += 1
	_update_objectives()

func _label(size_value: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_value)
	label.add_theme_color_override("font_color", Style.LIGHT)
	return label

func record_event(id: StringName) -> void:
	events[id] = true
	if step == SKILLS and id == &"cut" and events.has(&"small"):
		if not events.has(&"skill_cut_before") and not player.skill_controller.is_big_skill_buff_active():
			events[&"skill_cut_before"] = true
		elif events.has(&"skill_cut_before") and events.has(&"skill_cut_stored") and player.skill_controller.is_big_skill_buff_active():
			events[&"skill_cut_after"] = true
	if id == &"order": _on_order_taken()

func record_facility_action(facility: Node, action: StringName) -> void:
	if step != 2 or facility != main.get_node_or_null("TutorialPrepTableA"):
		return
	if action == &"pickup":
		events[&"layout_pickup"] = true
	elif action == &"rotate" and events.has(&"layout_pickup"):
		events[&"layout_rotate"] = true
	elif action == &"place" and events.has(&"layout_pickup"):
		events[&"layout_place"] = true

func record_table_storage(table: Node, id: StringName, state_value: StringName) -> void:
	if step == SKILLS and table == main.get_node_or_null("TestTable") and events.has(&"skill_cut_before") and id == Items.VEG_LEAF_ID and state_value == Items.PROCESS_STATE_CUT:
		events[&"skill_cut_stored"] = true
	if step == BOSS and table.name in [&"TutorialPrepTableA", &"TutorialPrepTableB"] and id == Items.SANDWORM_CORE_ID:
		events[&"boss_core_stored"] = true

func _process(delta: float) -> void:
	if not is_instance_valid(flow) or completed:
		return
	panel.visible = not get_tree().paused
	actions.visible = panel.visible
	previous_button.visible = panel.visible
	ui_highlight.visible = panel.visible and (step == SKILLS or step == 1 and info_page < 2)
	magic_hint.visible = panel.visible and step == SKILLS and not events.has(&"small")
	target_label.visible = panel.visible and route_active
	highlight_clock += delta
	if step == SHOP and flow.run_context.state == Context.LevelState.NIGHT_SHOP:
		visited[flow.night_shop_controller.selected_shop_category_index] = true
	if get_tree().paused:
		return
	if step == 1: practice_time_remaining = maxf(practice_time_remaining - delta, 0.0)
	_update_lesson_hud_visibility()
	_update_tutorial_camera()
	supply_clock += delta
	if supply_clock >= 2.0:
		supply_clock = 0.0
		for id: StringName in [Items.VEG_LEAF_ID, Items.RICE_ID, Items.EGG_ID, Items.MEAT_WHITE_ID]:
			if flow.storage_manager.get_stock(id) < 6:
				flow.storage_manager.add_stock(id, 6)
	# Record this before hiding the panel, as the shop itself pauses the world.

	_update_objectives()
	_update_route_target()
	_update_highlights()
	queue_redraw()
	if ready_to_advance and step < BOSS:
		chapter_complete_time += delta
		if chapter_complete_time >= 1.2:
			advance()
	else:
		chapter_complete_time = 0.0

func _input(_event: InputEvent) -> void:
	if not is_instance_valid(flow):
		return
	if completed:
		if _event.is_pressed() and not _event.is_echo():
			get_viewport().set_input_as_handled()
			if Engine.get_process_frames() > completion_opened_frame and (_event.is_action_pressed("tutorial_next") or _event.is_action_pressed("ui_cancel")): _leave()
		return
	if step == SHOP and flow.run_context.state == Context.LevelState.NIGHT_SHOP:
		visited[flow.night_shop_controller.selected_shop_category_index] = true
	if not get_tree().paused and _event.is_pressed() and not _event.is_echo():
		if _event.is_action_pressed("tutorial_next") and info_button.visible:
			preload("res://Scripts/Audio/AudioCue.gd").play_ui()
			get_viewport().set_input_as_handled()
			_next_info_page()
		elif _event.is_action_pressed("tutorial_next") and ready_to_advance:
			preload("res://Scripts/Audio/AudioCue.gd").play_ui()
			get_viewport().set_input_as_handled()
			advance()
		elif _event.is_action_pressed("tutorial_reset"):
			preload("res://Scripts/Audio/AudioCue.gd").play_ui()
			get_viewport().set_input_as_handled()
			_reset_practice()

func _record_service(data: Dictionary) -> void:
	events[&"courses"] = int(events.get(&"courses", 0)) + 1
	if step == BOSS and bool(data.get("special_guest", false)) and int(events.get(&"courses", 0)) >= 3:
		events[&"phantom_service"] = true
	if step == 1:
		earned_gold = int(data.get("gold_reward", 0))
		earned_xp = int(data.get("xp_reward", 0))

func _on_order_taken() -> void:
	if step in [4, 5] and flow.order_manager.customers.has("slot:1"):
		var customer: Dictionary = flow.order_manager.customers["slot:1"]
		customer["time_remaining"] = float(customer.patience_duration) * .45
		flow.order_manager._publish_customer_progress("slot:1")

func _record_dessert(_data: Dictionary) -> void:
	record_event(&"dessert")
	if step == 4:
		_stage_dish("TutorialDishTable", Items.DISH_CRISP_PLATE_ID)

func _dish_ready() -> bool:
	var assembly: Node = main.get_node_or_null("AssemblyStation")
	return is_instance_valid(assembly) and not assembly.stored_items.is_empty() and assembly.stored_items[0].item_id == Items.DISH_CRISP_PLATE_ID

func _first_dish_exists() -> bool:
	if _dish_ready() or _holds(Items.DISH_CRISP_PLATE_ID):
		return true
	var dish: Node2D = _find_dish_target(Items.DISH_CRISP_PLATE_ID, "AssemblyStation")
	return is_instance_valid(dish) and dish.get("item_id") == Items.DISH_CRISP_PLATE_ID

func _update_objectives() -> void:
	var checks: Array[Dictionary] = []
	match step:
		0:
			checks = [_check("组合脆芽冷盘", _first_dish_exists())]
		1: checks = [_check("装盘", events.has(&"plated")), _check("接单", events.has(&"order")), _check("上菜", events.has(&"serve")), _check("洗盘", events.has(&"wash")), _check("净盘归还组合台", events.has(&"plate_stored") and main.get_node("AssemblyStation").clean_plates >= 3)]
		2:
			if _holds(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL): events[&"roast_taken"] = true
			if _holds(Items.SEASONING_BOX_ID): events[&"grind_taken"] = true
			checks = [_check("搬起", events.has(&"layout_pickup")), _check("全熟烤料", events.has(&"roast_taken")), _check("取出研磨小料盒", events.has(&"grind_taken")), _check("桌上暂存两份半成品", _practice_item_on_table(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL) and _practice_item_on_table(Items.SEASONING_BOX_ID))]
		3: checks = [_check("接单并交付酒水", int(events.get(&"courses", 0)) > 0), _check("查看组合台菜单并返回", events.has(&"dish_book") and not main.codex_controller.is_open())]
		4: checks = [_check("额外招待甜品", events.has(&"dessert")), _check("原订单仍需完成", int(events.get(&"courses", 0)) > 0)]
		5: checks = [_check("依次完成三道菜", int(events.get(&"courses", 0)) == 3)]
		SHOP: checks = [_check("浏览四栏", visited.size() == 4), _check("退出商店", flow.is_night_rest_active())]
		FORAGE:
			checks = [_check("采集入库", events.has(&"forage"))]
			if not events.has(&"forage") and (not is_instance_valid(forage) or forage.is_queued_for_deletion()): _spawn_forage()
		COMBAT: checks = [_check("冲刺", events.has(&"dash")), _check("击败沙原禽", events.has(&"kill")), _check("触碰掉落入库", events.has(&"kill") and flow.storage_manager.get_stock(Items.MEAT_WHITE_ID) > drop_stock_before)]
		SKILLS:
			if events.has(&"skill_cut_before") and _item_on_table("TestTable", Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT): events[&"skill_cut_stored"] = true
			if player.skill_controller.get_small_skill_remaining() > 0: events[&"small"] = true
			if player.skill_controller.is_big_skill_buff_active(): events[&"big"] = true
			checks = [_check("普通切配", events.has(&"skill_cut_before")), _check("切芽存到指定桌", events.has(&"skill_cut_stored")), _check("小技能", events.has(&"small")), _check("大招切配", events.has(&"skill_cut_after"))]
		NIGHT:
			checks = [_check("了解夜间", info_page > 0), _check("祝福", not flow.get_owned_blessing_ids().is_empty()), _check("访客", flow.progression_state.events.is_complete(&"furnace"))]
		BOSS: checks = [_check("了解 BOSS 和特殊客人", info_page >= 3), _check("击败小沙幻影", events.has(&"phantom_kill")), _check("晶髓暂存备料桌", events.has(&"boss_core_stored")), _check("完成幻影客人流程", events.has(&"phantom_service"))]
	if step == 1 and _holds(Items.DISH_CRISP_PLATE_ID): events[&"plated"] = true
	ready_to_advance = not checks.is_empty() and checks.all(func(value: Dictionary) -> bool: return bool(value.ok))
	checklist.text = "已完成 %d / %d" % [checks.filter(func(value: Dictionary) -> bool: return bool(value.ok)).size(), checks.size()]
	next_button.disabled = false
	previous_button.disabled = step == 0
	next_button.text = preload("res://Scripts/Input/GameKeys.gd").text("跳过当前环节" if not ready_to_advance else ("完成教学  ·  Enter" if step == BOSS else "继续学习  ·  Enter"))
	lesson_title.text = "小沙带练 · %s" % TITLES[step]
	info_button.visible = (step == BOSS and info_page in [0, 2]) or step in [NIGHT, COMBAT, FORAGE] and info_page == 0 or step == 1 and info_page < 2
	info_button.text = preload("res://Scripts/Input/GameKeys.gd").text("下一句  ·  Enter")
	_update_current_instruction()
	panel.offset_top = -210 if info_button.visible else -174
	_update_lesson_hud_visibility()

func _guide(text: String, targets: Array = []) -> void:
	text = text.replace("Space 冲刺", "{dash_key} 冲刺")
	text = preload("res://Scripts/Input/GameKeys.gd").text(text)
	text = text.replace("{dash_key}", preload("res://Scripts/Input/GameKeys.gd").label(&"dash"))
	if text != last_guide_text:
		last_guide_text = text
		lesson_body.text = "小沙：" + text
	for node in highlight_nodes:
		if is_instance_valid(node):
			node.modulate = Color.WHITE
			if node.has_method("set_guidance_highlight"): node._update_highlight_visual()
	highlight_nodes.clear()
	for target in targets:
		var node: Node = main.get_node_or_null(target) if target is String else target
		if is_instance_valid(node): highlight_nodes.append(node)


func _update_current_instruction() -> void:
	if step in [0, 1] and not assembly_error.is_empty():
		if String(assembly_error.context) == _assembly_action_context():
			_guide(String(assembly_error.text), [String(assembly_error.target)])
			return
		assembly_error.clear()
	if ready_to_advance and step != BOSS:
		_guide("第一盘菜做好了！先留在台上，客人马上就到。" if step == 0 else "做得好！接着来，下一招马上用得上。")
		return
	match step:
		0: _guide_cooking()
		1:
			if info_page == 0: _guide("先看右侧发光的时间条：灰蓝是备菜，金色是营业，分别显示剩余秒数。营业时客人逐个到来；到点停止迎客，等位客人离开，在座客人耐心会越来越急。等他们吃好或离开，就能闭店啦！练习关不计时，放心学！")
			elif info_page == 1: _guide("右侧是声望。客人等不及、服务失败会扣声望。满位还会有等位提醒，别让门口的客人白等；声望归零，整局就结束啦！")
			elif _guide_assembly_recovery(): pass
			elif not events.has(&"order"): _guide("营业结束前客人会持续到来，一次来一位。先到外侧桌前按住 K 接单，听听这一位想吃什么。", ["TestServingCounter"])
			elif not events.has(&"serve") and _holds(Items.DIRTY_PLATE_ID):
				_guide("先把脏盘 J 放进净化池，腾出双手，再继续准备冷盘。", ["PlateSink"])
			elif not events.has(&"serve") and not _first_dish_exists(): _guide_cooking()
			elif _dish_ready():
				if _holds(Items.PLATE_ID): _guide("面对组合台按 J，把刚做好的脆芽冷盘装进盘子。", ["AssemblyStation"])
				elif main.get_node("AssemblyStation").clean_plates > 0: _guide("净盘已经备在组合台下方啦！空手面对组合台按 J，直接装盘取菜。以后也能提前 J 存入净盘。", ["AssemblyStation"])
				elif main.get_node("PlateSink").clean_plates > 0: _guide("到盘架 J 取洗好的净盘，再去组合台 J 装菜；也能提前存进台里。", [main.get_node("PlateSink").rack])
				elif main.get_node("PlateSink").dirty_plates > 0: _guide("净盘用完了，先面对净化池按住 J 清洗，再去盘架取净盘装菜。", ["PlateSink"])
				else: _guide("净盘放到别处啦！找到盘子 J 拿回，存入组合台再装菜。", [_find_dish_target(Items.PLATE_ID, "AssemblyStation")])
			elif not events.has(&"serve"):
				if _holds(Items.DISH_CRISP_PLATE_ID):
					_guide("面对上菜口按 J 交付脆芽冷盘，上菜可获得金币和经验。", ["TestServingCounter"])
				else:
					_guide("冷盘放到别处也没关系，去发光的位置按 J 取回，再交给客人。", [_find_dish_target(Items.DISH_CRISP_PLATE_ID, "AssemblyStation")])
			elif not events.has(&"wash"): _guide("盘子也要洗个澡：J 放进净化池，再空手按住 J 清洗。脏盘可以继续 J 叠拿、整叠放入，再逐个洗；净盘最后记得送回组合台！", ["PlateSink"])
			elif _holds(Items.PLATE_ID): _guide("净盘真正的家在组合台！面对组合台按 J 存好，下次菜做好就能直接装盘取走，别让空盘占住备料桌啦。", ["AssemblyStation"])
			else: _guide("到发光处按 J 取回净盘，再 J 存入组合台。净化池只是临时停靠，组合台才是净盘的家。", [_find_clean_plate_target()])
		2:
			if not events.has(&"layout_pickup") or player.is_carrying_facility(): _guide_layout()
			elif _guide_burnt_roast(): pass
			elif events.has(&"roast_taken") and not _practice_item_on_table(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL):
				_guide_store_practice(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL, "烤料要放在备料桌上，丢在地上可不算备好菜哦！")
			elif events.has(&"grind_taken") and not _practice_item_on_table(Items.SEASONING_BOX_ID):
				_guide_store_practice(Items.SEASONING_BOX_ID, &"", "小料盒也要 J 放在另一张备料桌上，两个半成品都存好才继续。")
			elif events.has(&"grind_taken") and player.is_holding_item():
				_guide("小料盒也做好了！J 放到另一张空桌，腾出双手，我们接着酿酒。", ["TutorialPrepTableA"] if not main.get_node("TutorialPrepTableA").has_item else ["TutorialPrepTableB"])
			elif not events.has(&"roast_taken"):
				_guide("烤条旁 1=微生、2=半熟、3=全熟；第4段走完就烤糊了！箱子 J 取碎金子放烤台，等全熟 J 取走。", ["BakeCooker"] if _holds(Items.RICE_ID) or main.get_node("BakeCooker").has_item else ["StorageCabinetGoldenWheat"])
			elif _holds(Items.RICE_ID):
				_guide("烤料拿稳啦。面对空桌按 J 暂存，腾出双手再去研磨。", ["TutorialPrepTableA"] if not main.get_node("TutorialPrepTableA").has_item else ["TutorialPrepTableB"])
			elif main.get_node("GrindCooker").has_item:
				_guide("磨条 1=粗磨、2=细磨。按住 K，粗磨可提前 J 取出，继续磨到细磨也可；取走小料盒后放到空桌。", ["GrindCooker"])
			else: _guide("先把烤好的食材 J 放到空桌。晴天梅箱 J 取料，再 J 放到磨台；研磨也有粗磨、细磨两档。", ["GrindCooker"] if _holds(Items.EGG_ID) else ["StorageCabinetSunnyBerry"])
		3:
			if int(events.get(&"courses", 0)) > 0: _guide("酒水自带杯子，不用净盘。面对组合台按 K 查看菜品与配方，Esc 返回。", ["AssemblyStation"])
			elif not events.has(&"order"): _guide("本关客人想喝绿洲酒。先走近上菜口按住 K 接单。", ["TestServingCounter"])
			elif _holds(Items.DRINK_OASIS_WINE_ID): _guide("绿洲酒自带杯子，无需装盘。面对上菜口按 J 直接上酒。", ["TestServingCounter"])
			elif main.get_node("FixedBarrelLeftA").current_drink_item_id != &"": _guide("等待酒桶酿好，空手面对酒桶按 J 取一杯绿洲酒。", ["FixedBarrelLeftA"])
			elif _holds(Items.VEG_LEAF_ID): _guide("生脆芽无需切配，直接面对酒桶按 J 投入。", ["FixedBarrelLeftA"])
			else: _guide("酒水也是菜品。先到脆芽箱，空手按 J 取一份生脆芽。", ["StorageCabinetCrispSprout"])
		4:
			if not events.has(&"order"): _guide("甜品是额外招待，不会出现在普通点单里。先面对客人按住 K 接单。", ["TestServingCounter"])
			elif not events.has(&"dessert"):
				_guide("J 取桌上的晴梅甜羹，再 J 招待客人：增加金币和经验，并恢复部分耐心，每客限一次。", ["TestServingCounter"] if _holds(Items.DISH_QINGMEI_SWEET_BOWL_ID) else ["TestTable"])
			elif _holds(Items.DIRTY_PLATE_ID): _guide("甜品没有抵消原订单，客人仍在等冷盘。先把脏盘 J 放入净化池腾出双手。", ["PlateSink"])
			else: _guide("取另一张桌上的脆芽冷盘，再 J 交给客人，完成原订单。", ["TestServingCounter"] if _holds(Items.DISH_CRISP_PLATE_ID) else ["TutorialDishTable"])
		5:
			if not events.has(&"order"): _guide("这位精英客人一次点多道菜，共享耐心。先按住 K 接单，再观察上酒和上菜怎样恢复耐心。", ["TestServingCounter"])
			elif _holds(Items.DIRTY_PLATE_ID): _guide("上菜后会恢复部分耐心。先 J 把脏盘放进净化池，再取下一道菜。", ["PlateSink"])
			else:
				var course: int = int(events.get(&"courses", 0))
				var ids = [Items.DRINK_OASIS_WINE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID]
				var tables = ["TestTable", "TutorialDishTable", "TutorialMainTable"]
				course = clampi(course, 0, ids.size() - 1)
				var dish_target: Node2D = _find_dish_target(ids[course], tables[course])
				_guide("按“酒水 → 小菜 → 主菜”上菜。当前：%s；看，上菜会恢复部分耐心。" % Items.get_item_display_name(ids[course]), ["TestServingCounter"] if _holds(ids[course]) else [dish_target])
		SHOP:
			var reward_text := "第一次上菜获得 %d 金币、%d 经验。" % [earned_gold, earned_xp] if earned_gold > 0 else "上菜赚金币和经验；金币用来购物，经验用来成长。"
			_guide(reward_text + "商人 K 打开商店，Q/E 浏览四栏，K 退出。\n属性强化角色；厨房升级工作台；设施添置设备；冷冻食材补充原料。", ["NightMerchant"])
		FORAGE:
			if info_page == 0: _guide("越过沙丘就是战斗区：中区最早开放，左区第三天、右区第五天解锁食材。各区产物不同，入口路牌能查。这次先去中区采集。", [forage])
			elif is_instance_valid(forage) and forage.state == forage.ForageState.SELECTING: _guide("选项围着你：上 W、左 A、下 S、右 D。按对应键选一种，食材直接入库。")
			else: _guide("靠近采集点，空手按住 K 搜寻。松开可中断，采集点会保留；成功采集还会回魔，选项不限时。", [forage])
		COMBAT:
			if info_page == 0: _guide("先认识魔力：每天开局只有上限的一半，冲刺和小技能按标注消耗；色块填满恢复1点，采集、击杀也回魔。血量归零会晕眩15秒，以10%生命复活，夜间回满。")
			elif not events.has(&"dash"): _guide("按 Space 冲刺一次：白天消耗1点魔力，冷却0.5秒；采集、杀敌能回魔。", [enemy])
			elif not events.has(&"kill"): _guide("靠近沙原禽，按 L 攻击。也可按住 L 后松开，发动重击。", [enemy])
			elif flow.storage_manager.get_stock(Items.MEAT_WHITE_ID) <= drop_stock_before: _guide("走过去触碰禽肉就自动进入库存，不用按 J，也不用空出双手。", get_tree().get_nodes_in_group("battle_drops"))
			else: _guide("食材收好啦！接着来试试技能。")
		SKILLS: _guide_skills()
		NIGHT:
			if info_page == 0: _guide("收工后才选新菜，L 刷新候选。夜间生命回满、搬运不减速；魔力和能量持续补足，技能仍显示正常消耗，可以尽情试！开门清除试用效果，魔力设为上限一半。")
			elif flow.get_owned_blessing_ids().is_empty(): _guide("面对女神像按 J 祈福。祝福不合心意可按 L 刷新当前选项；刷新次数整局共享，别一口气花光哦。", ["BlessingStatue"])
			else: _guide("女神像附近有访客啦，靠近按 J 交谈。祝福与临时效果可在 Esc 的“祝福&强化”回顾；不记得操作，也能查说明书。", [flow.night_event_controller.npcs.get(&"furnace")])
		BOSS:
			if info_page == 0:
				_guide("压轴练习！小沙召唤了残血 BOSS 幻影。正式 BOSS 有攻击预警；主菜一定需要专属食材。")
			elif not events.has(&"phantom_kill"):
				if not events.has(&"boss_travel"):
					_guide("面对女神像按 J，传送到存活 BOSS 的安全入口。可以带食材，但先放下搬运的设施。", ["BlessingStatue"])
				else:
					_guide("幻影只剩一点血啦！靠近按 L 攻击，留意预警；打倒后 J 拿起专属食材。", [enemy] if is_instance_valid(enemy) else [])
			elif info_page == 2:
				_guide("正式营业结束后迎来 BOSS 客人，接单后逐道上菜。上菜和甜品能恢复耐心，归零时持续扣声望；恢复耐心可暂缓扣除，但已触发的狂暴不会取消。越快完成奖励越高。")
			elif not events.has(&"phantom_service"):
				_guide_boss_service()
			else:
				_guide("幻影宴席完成！正式 BOSS 和首次地图机制会在营业前展示说明卡，至少停留3秒。忘记了就查 Esc 说明书，小沙这次真的收工啦！")

func _guide_burnt_roast() -> bool:
	var burnt_target: Node2D
	if player.is_holding_item() and player.get_held_item_process_state() == Items.PROCESS_STATE_BURNT:
		burnt_target = player
	else:
		for node: Node in lesson_nodes:
			if is_instance_valid(node) and node.get("has_item") == true and node.get("item_process_state") == Items.PROCESS_STATE_BURNT:
				burnt_target = node as Node2D
				break
	if not is_instance_valid(burnt_target): return false
	# Taking an earlier well-done portion must not strand a retry after it burns.
	if not _practice_item_on_table(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL):
		events.erase(&"roast_taken")
	if burnt_target == player:
		_guide("哎呀，烤成炭啦！面对发光的垃圾桶按 J 丢弃，再取一份碎金子重新烤。", ["TrashBin"])
	elif player.is_holding_item():
		_guide("烤糊的不能用了！先把手中物品 J 放到空桌，腾出手取走烤糊的食材，再送进垃圾桶。", ["TutorialPrepTableA", "TutorialPrepTableB"])
	else:
		_guide("烤糊啦，没关系！先面对发光处按 J 取走，再到垃圾桶按 J 丢弃，然后重新取料烤制。", [burnt_target])
	return true

func _guide_layout() -> void:
	var table: Node2D = main.get_node("TutorialPrepTableA")
	if player.is_carrying_facility():
		if player.get_carried_facility_node() != table:
			_guide("先按 K 放下手里的设施，再试试发光的空备料桌。", [table])
		else:
			_guide("举起来就学会啦！L 可以转向，这次不用试。K 放下，也可以放回原格。白天搬运会减速且不能冲刺，不耗魔力；夜间女神加速，搬运不减速。")
	elif player.is_holding_item():
		_guide("先用 J 把手中物品放到空桌，腾出双手再搬设施。", ["TutorialPrepTableB"])
	else:
		_guide("先学会安排厨房！空手面对发光的备料桌按 K 搬起。搬着时 L 转向、K 放下；这次只要搬起，不必转向或换格。组合台固定，其余设施都能转向。", [table])

func _practice_item_on_table(id: StringName, state_value: StringName = &"") -> bool:
	for name: String in ["TutorialPrepTableA", "TutorialPrepTableB"]:
		if _item_on_table(name, id, state_value): return true
	return false

func _item_on_table(name: String, id: StringName, state_value: StringName = &"") -> bool:
	var table: Node = main.get_node_or_null(name)
	return is_instance_valid(table) and table.has_item and table.item_id == id and (state_value == &"" or table.item_process_state == state_value)

func _guide_store_practice(id: StringName, state_value: StringName, text: String) -> void:
	if _holds(id, state_value):
		for name: String in ["TutorialPrepTableA", "TutorialPrepTableB"]:
			if not main.get_node(name).has_item:
				_guide(text, [name])
				return
		_guide("备料桌满啦，先 J 取走不需要的东西，留个位置给半成品。", ["TutorialPrepTableA", "TutorialPrepTableB"])
	else:
		_guide("半成品还没存上桌。先 J 取回，再 J 放到空备料桌。", [_find_dish_target(id, "BakeCooker" if id == Items.RICE_ID else "GrindCooker")])

func _guide_boss_service() -> void:
	if not events.has(&"order"):
		_guide("这是小沙缩小的幻影宴席，先到外侧桌按住 K 接单。正式BOSS宴会会有多位客人共享倒计时，拒绝冰水，所有耐心恢复只发挥20%。这次酒水和小菜已备好，主菜等你带回晶髓来完成。", ["TestServingCounter"])
	elif not events.has(&"boss_core_stored"):
		if _holds(Items.SANDWORM_CORE_ID):
			_guide("先 J 把晶髓存到发光备料桌上，别丢在地上，腾出手来上酒和小菜。", ["TutorialPrepTableA"] if not main.get_node("TutorialPrepTableA").has_item else ["TutorialPrepTableB"])
		else:
			_guide("先 J 取回晶髓，再存到备料桌上，稍后用它制作主菜。", [_find_dish_target(Items.SANDWORM_CORE_ID, "BakeCooker")])
	elif _holds(Items.DIRTY_PLATE_ID):
		_guide("先把脏盘 J 放进净化池，再继续下一道。上菜会恢复部分耐心，但已触发的狂暴不会取消。", ["PlateSink"])
	elif int(events.get(&"courses", 0)) < 2:
		var course := int(events.get(&"courses", 0))
		var id: StringName = Items.DRINK_OASIS_WINE_ID if course == 0 else Items.DISH_STONEFLOWER_COLD_PLATE_ID
		var table := "TestTable" if course == 0 else "TutorialDishTable"
		if player.is_holding_item() and not _holds(id):
			var empty_table: Node = main.get_node("TutorialPrepTableA") if not main.get_node("TutorialPrepTableA").has_item else main.get_node("TutorialPrepTableB")
			_guide("先 J 把手里的物品放到备料桌，腾出手来上当前这道菜；晶髓留着做主菜。", [empty_table])
		else:
			_guide("只接一次单，按当前菜品上菜。J 取%s，再 J 交给客人，完成后才显示下一道。" % Items.get_item_display_name(id), ["TestServingCounter"] if _holds(id) else [_find_dish_target(id, table)])
	else:
		_guide_boss_main()

func _guide_boss_main() -> void:
	var assembly: Node = main.get_node("AssemblyStation")
	var roast: Node = main.get_node("BakeCooker")
	var dish := Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID
	if _holds(dish):
		_guide("主菜装盘了！面对客人按 J 完成宴席，剩余耐心会带来额外金币和经验。", ["TestServingCounter"])
	elif not assembly.stored_items.is_empty() and assembly.stored_items[0].item_id == dish:
		_guide("J 从组合台装盘取走热盘；小沙已预存净盘，不必再跑一趟。", [assembly])
	elif assembly.stored_items.size() == 5:
		_guide("晶髓和四份配料齐了，空手面对组合台按 K，做出 BOSS 主菜！", [assembly])
	elif _holds(Items.SANDWORM_CORE_ID, Items.PROCESS_STATE_ROAST_MEDIUM):
		_guide("半熟晶髓 J 放组合台中央。四份配料已备好，之后空手 K 组合。", [assembly])
	elif roast.has_item and roast.item_id == Items.SANDWORM_CORE_ID:
		_guide("晶髓烤到第2档“半熟”时 J 取走，再放组合台；四份配料小沙都备好啦。", [roast])
	elif _holds(Items.SANDWORM_CORE_ID):
		_guide("带回晶髓，面对烤台 J 放入，等第2档半熟时取走。若烤糊可 F5 重置本段，不用重学前面。", [roast])
	else:
		var target: Node2D = _find_dish_target(dish, "AssemblyStation")
		if target != assembly:
			_guide("主菜已经做好啦，J 取回后送给客人。", [target])
		else:
			_guide("回到幻影倒下的地方，空手 J 拿起晶髓，步行带回烤台。专属食材不会自动进箱子。", [_find_dish_target(Items.SANDWORM_CORE_ID, "BakeCooker")])

func _guide_cooking() -> void:
	var station: Node = main.get_node("CuttingStation")
	var assembly: Node = main.get_node("AssemblyStation")
	if _guide_assembly_recovery(): return
	if _holds(Items.PLATE_ID):
		if not Array(player.get_held_item_payload().get("items", [])).is_empty():
			_guide("盘里装了材料，先面对垃圾桶按 J 倒空，净盘会保留；再 J 存回组合台，空手练习切配。", ["TrashBin"])
		else:
			_guide("盘子先别急着拿，面对组合台按 J 存回去，腾出双手。我们先切好两份脆芽，再组合。", [assembly])
		return
	if _holds(Items.DIRTY_PLATE_ID):
		_guide("脏盘先面对空地按 J 放下，稍后会教你清洗。先腾出双手，重新切两份脆芽。")
		return
	if assembly.stored_items.size() >= 2: _guide("两份切芽已放好。空手面对组合台按 K，做出脆芽冷盘。", ["AssemblyStation"])
	elif _holds(Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT): _guide("面对组合台按 J 放入切芽。脆芽冷盘需要两份切芽。", ["AssemblyStation"])
	elif station.has_item:
		if station.processing_active: _guide("面对切台连按 K 切配；完成后食材会留在台上。", ["CuttingStation"])
		else: _guide("切配完成！脆芽不会自己跳进手里，面对切台按 J 主动取走吧。", ["CuttingStation"])
	elif _holds(Items.VEG_LEAF_ID): _guide("面对切台按 J 放入脆芽，准备切配。", ["CuttingStation"])
	else:
		var dropped_raw: Node2D
		for item: Node2D in get_tree().get_nodes_in_group("loose_items"):
			if item.is_queued_for_deletion() or item.get("item_id") != Items.VEG_LEAF_ID or not Items.is_raw_state(item.get("item_process_state")): continue
			if not is_instance_valid(dropped_raw) or player.global_position.distance_squared_to(item.global_position) < player.global_position.distance_squared_to(dropped_raw.global_position):
				dropped_raw = item
		if is_instance_valid(dropped_raw):
			_guide("脆芽还在地上躺着呢！空手面对它按 J 捡回，再放到切台，不必再取一份。", [dropped_raw])
		else:
			_guide("这里是料理区，石板地外的沙丘通向战斗区。原材料可以先 J 放到地上；加工后的半成品要暂存桌上，不能丢地上。到脆芽箱空手按 J 取料。", ["StorageCabinetCrispSprout"])

func _assembly_action_context() -> String:
	return str([player.get_held_item_id(), player.get_held_item_process_state(), player.get_held_item_payload(), main.get_node("AssemblyStation").stored_items])

func allow_assembly_action(actor: Node, action: StringName) -> bool:
	if actor != player or step not in [0, 1]: return true
	var assembly: Node = main.get_node("AssemblyStation")
	var text := ""
	var target := "AssemblyStation"
	if action == &"receive":
		var id: StringName = player.get_held_item_id()
		if id in [Items.PLATE_ID, Items.DISH_CRISP_PLATE_ID]:
			assembly_error.clear()
			return true
		if id != Items.VEG_LEAF_ID or player.get_held_item_process_state() != Items.PROCESS_STATE_CUT:
			text = "等等，这份脆芽还没切！先面对切台按 J 放入，再连按 K 切好，最后 J 取走。" if id == Items.VEG_LEAF_ID else "这次要做的是脆芽冷盘，只需要两份切芽。先把错误材料 J 放进垃圾桶，再取脆芽切配。"
			target = "CuttingStation" if id == Items.VEG_LEAF_ID else "TrashBin"
			if id == Items.VEG_LEAF_ID and main.get_node("CuttingStation").has_item:
				text = "这份还没切，切台也有食材啦！先把手里的生料 J 放到空地，取回并处理台上的食材，再切这一份。"
				target = "CuttingStation"
		elif assembly.stored_items.size() >= 2:
			text = "先别加料啦！冷盘只需要两份切芽，多切的这份先 J 丢进垃圾桶，再空手面对组合台按 K。"
			target = "TrashBin"
	elif action == &"unload":
		var contents: Array = player.get_held_item_payload().get("items", [])
		var valid: bool = assembly.stored_items.size() + contents.size() <= 2
		for entry: Dictionary in contents:
			valid = valid and entry.get("item_id") == Items.VEG_LEAF_ID and entry.get("process_state") == Items.PROCESS_STATE_CUT
		if not valid:
			text = "盘里有不符合这次配方的材料，或份数太多啦！先到垃圾桶 J 倒空，净盘会保留，再 J 存回组合台。"
			target = "TrashBin"
	elif action == &"combine":
		var valid: bool = assembly.stored_items.size() == 2
		for entry: Dictionary in assembly.stored_items:
			valid = valid and entry.get("item_id") == Items.VEG_LEAF_ID and entry.get("process_state") == Items.PROCESS_STATE_CUT
		if not valid:
			text = "先别急着组合！脆芽冷盘需要两份切好的脆芽；少一份就再取料切配，材料放错就 J 取回修正。"
			target = "AssemblyStation" if assembly.stored_items.size() >= 2 else "StorageCabinetCrispSprout"
	if text.is_empty():
		assembly_error.clear()
		return true
	assembly_error = {"context": _assembly_action_context(), "text": text, "target": target}
	_update_objectives()
	return false

func allows_unplated_trash_pickup() -> bool:
	return step in [0, 1]

func _guide_assembly_recovery() -> bool:
	if step not in [0, 1]: return false
	var assembly: Node = main.get_node_or_null("AssemblyStation")
	var trash_bin: Node = main.get_node_or_null("TrashBin")
	if not is_instance_valid(assembly) or not is_instance_valid(trash_bin): return false
	var has_trash := false
	var has_wrong_component := false
	var wrong_is_raw_sprout := false
	for entry: Dictionary in assembly.stored_items:
		var id := StringName(entry.get("item_id", &""))
		var state := StringName(entry.get("process_state", &""))
		if id == Items.TRASH_ID:
			has_trash = true
		elif Items.is_assembly_component(id):
			if id != Items.VEG_LEAF_ID or state != Items.PROCESS_STATE_CUT:
				has_wrong_component = true
				wrong_is_raw_sprout = id == Items.VEG_LEAF_ID and Items.is_raw_state(state)
	if not has_trash and not has_wrong_component and not (_holds(Items.TRASH_ID)):
		return false
	if _holds(Items.TRASH_ID):
		_guide("配方做错会变成垃圾。先把手里的垃圾 J 丢进发光的垃圾桶，清空组合台后再按正确材料重做。", [trash_bin])
		return true
	if has_trash:
		if player.is_holding_item():
			if _holds(Items.PLATE_ID):
				_guide("先把净盘 J 存回组合台，空手就能取走垃圾，不必浪费盘子。", [assembly])
			else:
				_guide("先到垃圾桶 J 清理手里的材料，腾出双手，再回组合台 J 取走垃圾。", [trash_bin])
			return true
		_guide("材料搭配错啦，组合台产出了垃圾。空手 J 取出垃圾，不用盘子，再到垃圾桶 J 丢掉；然后重新切两份脆芽。", [assembly])
		return true
	if player.is_holding_item():
		if wrong_is_raw_sprout:
			_guide("这份脆芽还没切，不能直接组合。先把它放回切台，切好后再放入组合台。", [main.get_node("CuttingStation")])
		else:
			_guide("这不是本关需要的切芽，先把手里的材料 J 丢进垃圾桶，再取脆芽切配。", [trash_bin])
		return true
	_guide("这份材料还不对，先面对组合台按 J 取回；生脆芽要先切好，其他错误材料请丢进垃圾桶。", [assembly])
	return true


func _guide_skills() -> void:
	if not events.has(&"small"):
		_guide("先试小技能：U 释放“抢灶步”，短冷却。不同变种消耗不同；看右侧蓝色块逐渐填满。升级增加魔力上限，仅额外回一小点。")
		return
	if not events.has(&"skill_cut_before"):
		_guide("小技能会用了！接下来先不开大招，普通速度切一份脆芽：箱子 J 取料→切台 J 放入→连按 K。", ["CuttingStation"] if player.is_holding_item() or main.get_node("CuttingStation").has_item else ["StorageCabinetCrispSprout"])
	elif not events.has(&"skill_cut_stored"):
		_guide("大技能效果强力，上菜、采集与强敌按价值充能。先 J 取走切芽，放到发光的指定备料桌，再准备第二份来对比。", ["TestTable"] if _holds(Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT) else [_find_dish_target(Items.VEG_LEAF_ID, "CuttingStation")])
	elif not main.get_node("CuttingStation").has_item:
		_guide("再取一份生脆芽 J 放切台。准备好再开大招，就不会把强力时间花在找菜上啦。", ["CuttingStation"] if _holds(Items.VEG_LEAF_ID) else ["StorageCabinetCrispSprout"])
	elif not player.skill_controller.is_big_skill_buff_active():
		player.fill_ultimate_energy()
		_guide("按 I 开“稳住这锅”，再连按 K 切第二份。对比第一次需要的按键次数。")
	else:
		_guide("趁大招生效，面对切台连按 K！同样食材更快完成，这就是强力效果。", ["CuttingStation"])

func _update_lesson_hud_visibility() -> void:
	var status: Node = flow.run_status_hud
	# Tutorial controls stay anchored to the screen corner, independent of
	# which meters this lesson reveals. Teaching meters fit beneath them.
	actions.offset_right = -26.0
	actions.offset_left = -370.0
	var meter_top := actions.get_global_rect().end.y + 16.0
	for meter: Control in [status.magic_panel, status.day_clock, status.reputation_panel]:
		meter.position.y = meter_top
	status.day_clock.visible = step == 1
	if step == 1: status.set_day_clock(practice_time_remaining, 240.0, 60.0, "营业")
	status.gold_panel.position.y = 814
	status.xp_panel.position.y = 798
	for slot: Control in [status.action_slot_dash, status.skill_slot_small, status.skill_slot_big]: slot.position.y = 770
	status.reputation_panel.visible = step == 1 and info_page > 0
	status.gold_panel.visible = step in [1, 3, 4, 5, SHOP, NIGHT, BOSS]
	status.xp_panel.visible = step in [1, 3, 4, 5, SHOP, NIGHT, BOSS]
	status.magic_panel.visible = step in [COMBAT, SKILLS, BOSS]
	var focus: Control = null
	if step == SKILLS:
		focus = status.magic_panel if not events.has(&"skill_cut_before") else status.skill_slot_big
	elif step == 1 and info_page < 2:
		focus = status.day_clock if info_page == 0 else status.reputation_panel
	if focus != null:
		ui_highlight.position = focus.get_global_rect().position - Vector2(8, 8)
		ui_highlight.size = focus.get_global_rect().size + Vector2(16, 16)
		ui_highlight.modulate.a = .72 + .28 * sin(highlight_clock * 4)
	status.skill_bar_root.visible = step in [COMBAT, SKILLS, BOSS]
	status.skill_slot_small.visible = step == SKILLS
	status.skill_slot_big.visible = step == SKILLS and events.has(&"skill_cut_before")

func _build_lesson_map() -> void:
	# Keep one continuous map and reveal the next chapter's props in place.
	highlight_nodes.clear()
	var map: Node = main.get_node("PrototypeMap")
	lesson_bounds = map.get_world_bounds()
	for chapter in range(step + 1):
		for name: String in LAYOUTS[chapter]:
			if name == "NightMerchant" and step != SHOP: continue
			if built_lesson_names.has(name):
				continue
			var template_name: String = "TestTable" if name in ["TutorialDishTable", "TutorialMainTable", "TutorialPrepTableA", "TutorialPrepTableB"] else name
			var node: Node2D = facility_templates[template_name].instantiate()
			node.name = name
			node.position = CONTINUOUS_LAYOUT[name]
			if name == "NightMerchant": node.position = _outdoor_lesson_position(CONTINUOUS_LAYOUT[name])
			node.rotation = 0.0
			node.set_meta("facility_quarter_turn", 0)
			node.visible = true
			if name == "NightMerchant": node.always_visible = true
			if name == "AssemblyStation": node.scale = Vector2.ONE * 0.52
			if name == "TestServingCounter":
				node.scale = Vector2(.44, .2)
				node.slot_center_y = -220.0
				node.marker_y = -70.0
			# Only new props claim their home. Existing unrelated placements and
			# contents survive chapter transitions.
			if name != "TestServingCounter":
				var homes: Dictionary = CONTINUOUS_LAYOUT.duplicate()
				homes.merge(purchased_homes)
				Layout.clear_spawn(Layout.footprint_rect(node, CONTINUOUS_LAYOUT[name], true), lesson_nodes + purchased_facilities, homes)
			main.add_child(node)
			lesson_nodes.append(node)
			built_lesson_names[name] = true
	var refs: Node = main.get_node("LevelRefs")
	refs.station_paths.clear()
	for node: Node in lesson_nodes:
		if node.has_method("reset_state"): refs.station_paths.append(NodePath("../" + String(node.name)))
	flow.run_setup_controller.station_nodes = refs.get_station_nodes()
	flow.serving_counter = refs.get_serving_counter()
	player.movement_bounds = lesson_bounds
	player.push_controller.set_movement_bounds(lesson_bounds)
	# Create the full walk blockers before resolving overlaps, including the
	# wider footprint that otherwise appears on the following render frame.
	for node: Node in lesson_nodes:
		if node.is_in_group("movable_facilities") or node.is_in_group("assembly_stations"):
			preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(node)
	# Player escape is resolved once, after the chapter also creates its
	# visitors/enemies, using the complete live layout in _reset_practice.
	var camera: Camera2D = main.get_node("Camera2D")
	camera.set_physics_process(false)
	camera.zoom = Vector2.ONE * .84
	_update_tutorial_camera()
	camera.reset_smoothing()
	camera.force_update_scroll()

func is_recipe_view_step() -> bool:
	return step == 3 and int(events.get(&"courses", 0)) > 0

func open_assembly_recipes() -> void:
	main.codex_controller.open_codex(&"dishes")
	events[&"dish_book"] = true

func _update_route_target() -> void:
	# The circle is enough for an on-screen target. Only offer a directional
	# arrow when the actual interaction target is outside the usable view.
	route_active = false
	if highlight_nodes.is_empty() or not is_instance_valid(highlight_nodes[0]): return
	var target: Node2D = highlight_nodes[0]
	var canvas := get_viewport().get_canvas_transform()
	var screen := canvas * target.global_position
	var view := get_viewport_rect().grow(-48)
	view.size.y = maxf(100, panel.get_global_rect().position.y - view.position.y - 48)
	if view.has_point(screen): return
	var centre := view.get_center()
	var direction := screen - centre
	var half := view.size * .5
	var ratio := maxf(absf(direction.x) / half.x, absf(direction.y) / half.y)
	var arrow_screen := centre + direction / maxf(ratio, 1.0)
	route_active = true
	route_display_position = arrow_screen
	var angle := direction.angle()
	var arrows := ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"]
	target_label.text = arrows[posmod(roundi(angle / (PI / 4.0)), 8)]

func _outdoor_lesson_position(preferred: Vector2) -> Vector2:
	var map: Node = main.get_node("PrototypeMap")
	var candidates: Array[Vector2] = [preferred]
	var bounds: Rect2 = map.get_region_bounds(&"near")
	for y in range(int(bounds.position.y) + 128, int(bounds.end.y) - 128, 64):
		for x in range(int(bounds.position.x) + 128, int(bounds.end.x) - 128, 64): candidates.append(Vector2(x, y))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	for candidate: Vector2 in candidates:
		if not map.is_point_in_playable_area(candidate, Vector2(88, 96)) or map.is_environment_blocked(candidate, Vector2(100, 100)): continue
		if candidate.distance_to(player.global_position) < 150: continue
		var clear := true
		for fixture: Node in lesson_nodes:
			if is_instance_valid(fixture) and fixture.global_position.distance_to(candidate) < 190: clear = false
		if clear: return candidate
	push_error("No safe tutorial outdoor spawn")
	return Vector2.INF

func _place_tutorial_visitor() -> void:
	var visitors: Node = flow.night_event_controller
	var visitor: StaticBody2D = visitors.npcs.get(&"furnace")
	if not is_instance_valid(visitor): return
	var map: Node2D = main.get_node("PrototypeMap")
	var bounds: Rect2 = map.get_kitchen_zone_bounds()
	var origin: Vector2 = main.get_node("BlessingStatue").global_position
	var candidates: Array[Vector2] = []
	for y in range(int(bounds.position.y) + 128, int(bounds.end.y) - 96, 64):
		for x in range(int(bounds.position.x) + 128, int(bounds.end.x) - 96, 64): candidates.append(Vector2(x,y))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(origin) < b.distance_squared_to(origin))
	# Reuse the production safety checks, without treating this NPC's old
	# random location as another visitor. Temporarily remove its own body too.
	visitors.npcs.erase(&"furnace")
	var layer := visitor.collision_layer
	visitor.collision_layer = 0
	for point: Vector2 in candidates:
		# Keep retry locations and later chapter entrances clear as well as
		# the player's current position.
		if LESSON_SPAWNS.values().any(func(at: Vector2) -> bool: return point.distance_to(at) < 128): continue
		if visitors._is_safe_npc_spawn_point(map, bounds, point, &"furnace", &"kitchen"):
			visitor.global_position = point
			break
	visitor.collision_layer = layer
	visitors.npcs[&"furnace"] = visitor

func _update_tutorial_camera() -> void:
	if lesson_bounds.size == Vector2.ZERO:
		return
	var camera: Camera2D = main.get_node("Camera2D")
	# Keep nearby teaching props above the bottom dialogue while preserving
	# production zoom, asset scale and the player's continuous position.
	camera.global_position = player.global_position + Vector2(0, 96)
	# Project guidance with the camera transform used by this rendered frame.
	camera.force_update_scroll()

func _prepared_dish(id: StringName) -> Dictionary:
	var components: Array[Dictionary] = []
	for entry: Dictionary in Items.get_recipe_for_dish(id):
		for count in range(int(entry.get("count", 1))):
			components.append({"item_id": entry.item_id, "process_state": entry.process_state})
	var recipe: Dictionary = Items.find_matching_recipe(components, false)
	return {"item_id": id, "texture": Items.get_item_texture(id), "process_state": Items.PROCESS_STATE_NONE, "recipe_signature": String(recipe.get("recipe_signature", ""))}

func _stage_dish(table_name: String, id: StringName) -> void:
	var dish := _prepared_dish(id)
	var table: Node = main.get_node(table_name)
	table.has_item = true
	table.item_id = id
	table.item_texture = Items.get_item_texture(id)
	table.item_process_state = Items.PROCESS_STATE_NONE
	table.item_recipe_signature = dish.recipe_signature
	table.item_payload = {} if Items.is_drink(id) else {"uses_plate": true}
	table._update_item_visual()

func _add_customer(dishes: Array, elite: bool = false) -> void:
	var orders: Array[Dictionary] = []
	for index in dishes.size():
		var order := preload("res://Scripts/Orders/OrderGroupDefs.gd")._order("TUTORIAL-%d" % index, 1, dishes[index], 3600)
		order.merge({"customer_name": "练习精英客人" if elite else "练习客人", "order_take_patience_duration": 3600.0, "patience_duration": 3600.0, "elite_customer": elite, "customer_order_index": index, "customer_order_total": dishes.size()}, true)
		orders.append(order)
	flow.order_manager.add_orders(orders)

func _update_highlights() -> void:
	target_label.visible = not get_tree().paused and route_active
	for node in lesson_nodes:
		if is_instance_valid(node): node.modulate = Color.WHITE
	for node in highlight_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			var pulse := 1.12 + .16 * sin(highlight_clock * 4.0)
			if node.has_method("set_guidance_highlight"): node.set_guidance_highlight(true, pulse)
			else: node.modulate = Color(pulse, pulse, 1.0)
	if route_active:
		# Position and animate in screen pixels so zoom does not shrink the
		# arrow. Reserve the whole float envelope before clamping at the edges.
		var half := target_label.size * .5
		var float_offset := Vector2(0, sin(highlight_clock * TAU / 3.2) * 10.0)
		var screen := route_display_position
		var viewport_size := get_viewport_rect().size
		screen = screen.clamp(half + Vector2(16, 26), Vector2(viewport_size.x - half.x - 16, panel.get_global_rect().position.y - half.y - 26))
		target_label.position = screen - half + float_offset

func _check(value: String, ok: bool) -> Dictionary:
	return {"text": value, "ok": ok}

func _holds(id: StringName, state_value: StringName = &"") -> bool:
	return player.get_held_item_id() == id and (state_value == &"" or player.get_held_item_process_state() == state_value)

func _find_dish_target(id: StringName, fallback: String) -> Node2D:
	if _holds(id):
		return player
	for item: Node in get_tree().get_nodes_in_group("loose_items"):
		if not item.is_queued_for_deletion() and item.get("item_id") == id:
			return item as Node2D
	for node: Node in lesson_nodes:
		if is_instance_valid(node) and node.get("has_item") == true and node.get("item_id") == id:
			return node as Node2D
	return main.get_node_or_null(fallback) as Node2D

func _find_clean_plate_target() -> Node2D:
	for node: Node in get_tree().get_nodes_in_group("table_facilities"):
		if is_instance_valid(node) and node.get("has_item") == true and node.get("item_id") == Items.PLATE_ID: return node as Node2D
	return main.get_node("PlateSink").rack

func record_plate_storage() -> void:
	if step == 1 and events.has(&"wash"):
		events[&"plate_stored"] = true

func advance() -> void:
	_update_objectives()
	if not ready_to_advance:
		return
	if step == BOSS:
		_show_completion()
		return
	step += 1
	chapter_complete_time = 0.0
	lesson_progression_snapshot = flow.progression_state.get_snapshot()
	_reset_practice(true)

func _skip_to_next() -> void:
	if step == BOSS:
		_show_completion()
		return
	step += 1
	chapter_complete_time = 0.0
	lesson_progression_snapshot = flow.progression_state.get_snapshot()
	_reset_practice(true)

func _previous_lesson() -> void:
	if step <= 0: return
	step -= 1
	chapter_complete_time = 0.0
	lesson_progression_snapshot = flow.progression_state.get_snapshot()
	_reset_practice(false, false)

func _register_purchased_facilities(_gold: int) -> void:
	for facility: Node2D in get_tree().get_nodes_in_group("movable_facilities"):
		if facility.is_queued_for_deletion() or lesson_nodes.has(facility) or purchased_facilities.has(facility): continue
		purchased_facilities.append(facility)
		facility.set_meta("tutorial_introduced_step", step)
		purchased_homes[String(facility.name)] = facility.global_position
	_ensure_spawn_escape()

func _ensure_spawn_escape() -> void:
	if not SpawnSafety.ensure_connected(player, main, _spawn_safety_bounds()):
		push_error("Tutorial spawn has no safe connected floor")
	spawn_check_revision += 1
	_check_spawn_after_sync.call_deferred(spawn_check_revision)

func _check_spawn_after_sync(revision: int) -> void:
	await get_tree().physics_frame
	await get_tree().process_frame
	if not is_instance_valid(self) or revision != spawn_check_revision or not is_instance_valid(player): return
	# Presence scripts may enable a statue/NPC body after the phase changes.
	# Recheck that final state once, instead of running a safety scan per frame.
	SpawnSafety.ensure_connected(player, main, _spawn_safety_bounds())

func _spawn_safety_bounds() -> Rect2:
	# Spawns only need to escape their current region. Scanning every distant
	# battle area at each kitchen prop reveal adds no useful safety coverage.
	var map: Node = main.get_node("PrototypeMap")
	var region: StringName = map.get_battle_region_for_point(player.global_position)
	return map.get_region_bounds(&"kitchen" if region == &"" else region)

func is_purchase_home_clear(rect: Rect2) -> bool:
	# Reserve future lesson homes too: a purchased fixture must be able to
	# return to its own initial position without displacing a fixed fixture.
	for name: String in CONTINUOUS_LAYOUT:
		if name == "TestServingCounter": continue
		var cells := Vector2(3, 2) if name == "AssemblyStation" else (Vector2(2, 1) if name == "PlateSink" else Vector2.ONE)
		var size := cells * 128.0
		if rect.intersects(Rect2(CONTINUOUS_LAYOUT[name] - size * .5, size)): return false
	# Retry/re-entry spawn points must also stay clear when a bought fixture
	# later returns to its recorded home.
	for spawn: Vector2 in LESSON_SPAWNS.values():
		if rect.intersects(Rect2(spawn - Vector2(32, 32), Vector2(64, 112))): return false
	for facility: Node2D in purchased_facilities:
		if is_instance_valid(facility) and rect.intersects(Layout.footprint_rect(facility, purchased_homes[String(facility.name)], true)): return false
	return true

func get_order_exclusion_rects() -> Array[Rect2]:
	if is_instance_valid(actions) and actions.is_visible_in_tree() and hud.visible:
		return [actions.get_global_rect().grow(8.0)]
	return []

func _remove_future_lesson_elements() -> void:
	# Pruning is independent of restoring transforms: back navigation keeps
	# the player's existing layout but removes props introduced later.
	var required: Dictionary = {}
	for chapter in range(step + 1):
		for name: String in LAYOUTS[chapter]:
			if name != "NightMerchant" or step == SHOP: required[name] = true
	for index in range(lesson_nodes.size() - 1, -1, -1):
		var node: Node2D = lesson_nodes[index]
		if not required.has(String(node.name)):
			built_lesson_names.erase(String(node.name))
			lesson_nodes.remove_at(index)
			node.free()
	for index in range(purchased_facilities.size() - 1, -1, -1):
		var facility: Node2D = purchased_facilities[index]
		if int(facility.get_meta("tutorial_introduced_step", SHOP)) > step:
			purchased_homes.erase(String(facility.name))
			purchased_facilities.remove_at(index)
			facility.free()

func _restore_lesson_layout() -> void:
	# Only explicit retry restores transforms; pruning also runs on back.
	_remove_future_lesson_elements()
	for facility: Node2D in purchased_facilities:
		if is_instance_valid(facility): Layout.restore_home(facility, purchased_homes[String(facility.name)])
	for node: Node2D in lesson_nodes:
		node.position = CONTINUOUS_LAYOUT[String(node.name)]
		node.rotation = 0.0
		node.set_meta("facility_quarter_turn", 0)

func _reset_practice(continuing: bool = false, restore_layout: bool = true) -> void:
	if not is_instance_valid(flow): return
	purchased_facilities = purchased_facilities.filter(func(node) -> bool: return is_instance_valid(node) and not node.is_queued_for_deletion())
	get_tree().paused = false
	flow._set_overlay_visible(false)
	flow._set_blessing_overlay_visible(false)
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.magic_current = flow.magic_max
	if player.interaction_controller != null:
		var target: Node = player.interaction_controller.get_current_interaction_target()
		if is_instance_valid(target) and target.has_method("cancel_interaction"):
			target.cancel_interaction(player)
		player.interaction_controller._set_current_interaction_target(null)
	if player.is_carrying_facility():
		player.facility_carry_controller.cancel_carry()
	if not continuing:
		player.clear_held_item()
		for loose: Node in get_tree().get_nodes_in_group("loose_items"): loose.free()
		for drop: Node in get_tree().get_nodes_in_group("battle_drops"): drop.free()
		if restore_layout:
			_restore_lesson_layout()
			player.global_position = LESSON_SPAWNS.get(step, Vector2(2304, 1664))
	if is_instance_valid(enemy):
		enemy.set_physics_process(false)
		for group in ["quicksand_hazards", "enemy_projectiles", "sandworm_tail_strikes", "boss_storm_hazards"]:
			for hazard: Node in get_tree().get_nodes_in_group(group):
				if hazard.get("boss_owner") == enemy or hazard.get("owner_enemy") == enemy:
					hazard.queue_free()
		enemy.queue_free()
	if is_instance_valid(forage): forage.queue_free()
	var visitors: Node = flow.night_event_controller
	for visitor: Node in visitors.npcs.values():
		if is_instance_valid(visitor): visitor.free()
	visitors.npcs.clear()
	visitors.hosts.clear()
	visitors.spawned_night = -1
	visitors.active_id = &""
	visitors.npc = null
	visitors.host_facility = null
	visitors.indicators.update_targets({})
	highlight_nodes.clear()
	_remove_future_lesson_elements()
	flow.order_manager.clear_orders()
	flow.progression_state.apply_snapshot(lesson_progression_snapshot)
	_build_lesson_map()
	events.clear()
	assembly_error.clear()
	info_page = 0
	practice_time_remaining = 180.0
	last_guide_text = ""
	visited.clear()
	flow.order_manager.clear_orders()
	flow.storage_manager.fill_test_stock(20)
	for cabinet: Node in get_tree().get_nodes_in_group("storage_facilities"):
		cabinet.clear_menu_filter()
	player.reset_temporary_state()
	if not continuing:
		for node: Node in lesson_nodes:
			if node.has_method("reset_state"): node.reset_state()
	if is_instance_valid(player.interaction_controller.hint_label):
		player.interaction_controller.hint_generation += 1
		player.interaction_controller.hint_label.hide()
	player.suppress_action_inputs_until_release()
	highlight_nodes.clear()
	match step:
		1:
			if not _first_dish_exists():
				main.get_node("AssemblyStation").stored_items.assign([_prepared_dish(Items.DISH_CRISP_PLATE_ID)])
				main.get_node("AssemblyStation")._update_item_visual()
			_add_customer([Items.DISH_CRISP_PLATE_ID])
		3: _add_customer([Items.DRINK_OASIS_WINE_ID])
		4:
			_add_customer([Items.DISH_CRISP_PLATE_ID])
			_stage_dish("TestTable", Items.DISH_QINGMEI_SWEET_BOWL_ID)
		5:
			_add_customer([Items.DRINK_OASIS_WINE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID], true)
			_stage_dish("TestTable", Items.DRINK_OASIS_WINE_ID)
			_stage_dish("TutorialDishTable", Items.DISH_CRISP_PLATE_ID)
			_stage_dish("TutorialMainTable", Items.DISH_WHITE_PLATE_ID)
		SHOP:
			player.clear_held_item()
			flow.run_context.state = Context.LevelState.NIGHT_REST
		FORAGE: _spawn_forage()
		COMBAT: _spawn_enemy()
		SKILLS:
			player.skill_controller.ultimate_energy = 0.0
			main.get_node("CuttingStation").reset_state()
			main.get_node("TestTable").reset_state()
		NIGHT:
			flow.run_context.state = Context.LevelState.NIGHT_REST
			flow.progression_state.day_index = 1
			flow.progression_state.blessing_points = 1
			flow.progression_state.events.night_index = 1
			flow.progression_state.events.event_id = &"furnace"
			flow.progression_state.events.resolved = false
			flow.night_event_controller.refresh_night()
			_place_tutorial_visitor()
		BOSS: _spawn_boss_practice()
	# Include ALL newly created bodies (book, stations, visitors, forage and
	# boss), after setup. The snapshot does not wait for physics-server sync.
	_ensure_spawn_escape()
	flow.overlay_controller.hide_toast()
	_update_lesson_hud_visibility()

	_update_objectives()
	_update_route_target()
	_update_highlights()
	_update_tutorial_camera()
	main.get_node("Camera2D").reset_smoothing()
	main.get_node("Camera2D").force_update_scroll()

func _spawn_boss_practice() -> void:
	player.clear_held_item()
	for facility: Node2D in lesson_nodes:
		player.eject_from_facility_if_needed(facility)
	player.push_controller.last_playable_position = player.global_position
	for loose: Node in get_tree().get_nodes_in_group("loose_items"):
		if loose.has_meta("tutorial_phantom_loot"): loose.queue_free()
	for name: String in ["TestTable", "TutorialDishTable", "TutorialMainTable", "TutorialPrepTableA", "TutorialPrepTableB", "BakeCooker", "AssemblyStation"]:
		main.get_node(name).reset_state()
	var assembly: Node = main.get_node("AssemblyStation")
	for ingredient: Dictionary in Items.get_recipe_for_dish(Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID):
		if ingredient.item_id != Items.SANDWORM_CORE_ID:
			assembly.stored_items.append({"item_id": ingredient.item_id, "texture": Items.get_item_texture(ingredient.item_id), "process_state": ingredient.process_state})
	assembly._update_item_visual()
	_stage_dish("TestTable", Items.DRINK_OASIS_WINE_ID)
	_stage_dish("TutorialDishTable", Items.DISH_STONEFLOWER_COLD_PLATE_ID)
	enemy = load("res://Scenes/Enemies/sandworm_boss.tscn").instantiate()
	enemy.contact_damage = 2
	enemy.skill_damage = 3
	enemy.projectile_damage = 2
	main.add_child(enemy)
	enemy.setup_for_battle(Items.SANDWORM_CORE_ID, main.get_node("PrototypeMap").get_region_bounds(&"top"))
	enemy.global_position = main.get_node("PrototypeMap").get_region_bounds(&"top").get_center()
	enemy.current_health = 120
	enemy.modulate = Color(.65, .83, 1.0, .8)
	enemy._update_health_label()
	enemy.defeated.connect(_on_phantom_defeated)

func _on_phantom_defeated(_actor: Node2D, _id: StringName, _count: int, at: Vector2) -> void:
	record_event(&"phantom_kill")
	info_page = 2
	var loot: Node2D = preload("res://Scripts/Facilities/FacilityItems.gd").drop(main, at, {"item_id": Items.SANDWORM_CORE_ID, "process_state": Items.PROCESS_STATE_NONE})
	loot.set_meta("tutorial_phantom_loot", true)
	var orders := preload("res://Scripts/Orders/OrderGroupDefs.gd").get_boss_special_orders(&"quicksand")
	for order: Dictionary in orders:
		# Normal guests can vary maturity. This lesson must match the staged
		# components and the explicit medium-core instruction on every retry.
		var recipe_items: Array[Dictionary] = []
		for ingredient: Dictionary in Items.get_display_recipe_for_dish(order.dish_item_id):
			var entry := {"item_id": ingredient.item_id, "process_state": ingredient.process_state, "count": ingredient.get("count", 1)}
			if ingredient.has("source"): entry["source"] = ingredient.source
			recipe_items.append(entry)
		order["recipe_items"] = recipe_items
		order["customer_name"] = "小沙的幻影客人"
		order["order_take_patience_duration"] = 3600.0
		order["special_guest_patience_duration"] = 3600.0
	flow.order_manager.add_orders(orders)
	# The finale introduces a new order type; always open its full card, even
	# if TAB collapsed the preceding practice guest.
	main.get_node("OrderHud").set_visibility_mode(true, true)
	_update_objectives()

func _spawn_forage() -> void:
	forage = load("res://Scenes/Forage/forage_point.tscn").instantiate()
	forage.search_duration = 3.0
	forage.selection_duration = 5.0
	forage.forage_item_ids.assign([Items.VEG_LEAF_ID, Items.RICE_ID, Items.EGG_ID])
	forage.remove_after_attempt = false
	main.add_child(forage)
	forage.global_position = _outdoor_lesson_position(Vector2(2432, 256))
	highlight_nodes.assign([forage])
	_ensure_spawn_escape()

func _spawn_enemy() -> void:
	drop_stock_before = flow.storage_manager.get_stock(Items.MEAT_WHITE_ID)
	enemy = load("res://Scenes/Enemies/chicken_enemy.tscn").instantiate()
	enemy.max_health = 130
	enemy.move_speed = 75
	enemy.contact_damage = 2
	enemy.drop_item_id = Items.MEAT_WHITE_ID
	main.add_child(enemy)
	enemy.global_position = _outdoor_lesson_position(Vector2(2432, 256))
	enemy.setup_for_battle(Items.MEAT_WHITE_ID, main.get_node("PrototypeMap").get_region_bounds(&"near"))
	enemy.defeated.connect(func(_actor: Node2D, id: StringName, _count: int, at: Vector2) -> void:
		record_event(&"kill")
		var item: Node2D = load("res://Scenes/Battle/battle_drop.tscn").instantiate()
		main.add_child(item)
		item.global_position = at
		item.max_lifetime = 3600
		item.lifetime_remaining = 3600
		item.setup_drop(id, Vector2.ZERO, lesson_bounds)
	)
	highlight_nodes.assign([enemy])

func _draw() -> void:
	for node in highlight_nodes:
		if not is_instance_valid(node) or node.is_queued_for_deletion(): continue
		if node.is_in_group("serving_counters"): continue
		var radius := 78.0 + sin(highlight_clock * 4.0) * 7
		draw_circle(node.global_position, radius, Color(1.0, .80, .25, .10))
		draw_arc(node.global_position, radius, 0, TAU, 56, Color(1.0, .85, .36, .95), 5, true)
		draw_arc(node.global_position, radius + 9, 0, TAU, 56, Color(1.0, .9, .55, .4), 2, true)

func _leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://Scenes/Main/game_start.tscn")

func _show_completion() -> void:
	if completed: return
	completed = true
	completion_opened_frame = Engine.get_process_frames()
	player.suppress_action_inputs_until_release()
	get_tree().paused = true
	hud.hide()
	target_label.hide()
	highlight_nodes.clear()
	queue_redraw()
	completion_layer = CanvasLayer.new()
	completion_layer.layer = 145
	completion_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(completion_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	completion_layer.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.04, 0.85)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	completion_panel = PanelContainer.new()
	completion_panel.name = "TutorialComplete"
	completion_panel.custom_minimum_size = Vector2(680, 360)
	completion_panel.add_theme_stylebox_override("panel", Style.panel(true))
	center.add_child(completion_panel)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 32)
	completion_panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 22)
	margin.add_child(stack)
	var heading := _label(38)
	heading.text = "教学完成！"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(heading)
	var message := _label(24)
	message.text = "小沙：从第一刀到BOSS宴席，你已经能独当一面啦！\n开张去吧，别把客人也烤糊了。"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(message)
	var reminder := _label(21)
	reminder.text = "忘记操作？随时从 Esc 打开说明书。"
	reminder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(reminder)
	var back := Button.new()
	back.text = preload("res://Scripts/Input/GameKeys.gd").text("返回标题  ·  Enter")
	back.custom_minimum_size = Vector2(280, 52)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_size_override("font_size", 24)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(_leave, CONNECT_DEFERRED)
	stack.add_child(back)
