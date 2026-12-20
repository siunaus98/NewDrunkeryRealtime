extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const State = preload("res://Scripts/Core/RunProgressionState.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(8): await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	var state = State.new()
	state.reset(50, 3, 477)
	state.unlock_dishes(Items.get_all_dish_ids())
	state._set_map_mechanism_order([&"scarab", &"quicksand", &"sandstorm", &"monitor"])
	var menu: Array[StringName] = state.get_menu_dish_ids()
	for mechanism: StringName in [&"quicksand", &"scarab", &"sandstorm", &"monitor"]:
		var day := 6 if mechanism == &"monitor" else 3
		var selected := Groups.get_boss_menu_dish_ids(mechanism, menu, state.modifiers.run_seed, Items.get_all_dish_ids(), day)
		check(selected.size() == 3 and selected.all(func(id: StringName) -> bool: return not Items.is_boss_dish(id)), "%s selects three ordinary dishes from unlocked menus" % mechanism)
		var grades: Array[int] = []
		for id: StringName in selected: grades.append(Items.get_dish_difficulty(id))
		check(grades.count(1) == (0 if day == 6 else 1) and grades.count(2) == 2 and grades.count(3) == (1 if day == 6 else 0), "%s uses the agreed random grade combination" % mechanism)
		var generated := Groups.get_boss_special_orders(mechanism, selected)
		var flagged: Array[StringName] = []
		for order: Dictionary in generated:
			if bool(order.get("boss_selected_menu_dish", false)):
				flagged.append(StringName(order.dish_item_id))
		check(generated.size() == 4 and flagged.size() == selected.size() and selected.all(func(id: StringName) -> bool: return id in flagged), "%s guest gets all three selected dishes plus signature dish" % mechanism)
		check(generated[0].dish_item_id in selected and Items.get_item_category(generated[0].dish_item_id) == &"small_plate" and generated[1].dish_item_id in selected and Items.get_item_category(generated[1].dish_item_id) == &"drink" and generated[2].dish_item_id in selected and Items.get_item_category(generated[2].dish_item_id) == &"main_dish", "%s keeps the agreed course category order" % mechanism)
		check(Items.is_boss_dish(StringName(generated[3].dish_item_id)) and generated[3].special_guest_index == 3, "%s serves its fixed signature dish fourth" % mechanism)
		var group := Groups.append_boss_special_orders({"waves": [Groups._wave(1, [])]}, mechanism, selected)
		check(group.boss_selected_menu_dish_ids == selected and group.boss_special_orders.size() == 4, "%s records locked menu dishes and four courses" % mechanism)

	var chosen := state.get_or_create_boss_menu_selection(&"scarab", menu)
	state.commit_menu_plan(Rules.INITIAL)
	check(state.get_or_create_boss_menu_selection(&"scarab", state.get_menu_dish_ids()) == chosen, "Menu edits do not reroll the day's boss selection")
	var active_menu: Array[StringName] = state.get_menu_dish_ids()
	var locked_id: StringName = chosen[0]
	var alternative: StringName = &""
	for candidate: StringName in Items.get_all_dish_ids():
		if candidate not in active_menu and Items.get_item_category(candidate) == Items.get_item_category(locked_id) and not Items.is_boss_dish(candidate):
			alternative = candidate
			break
	var illegal_menu: Array[StringName] = active_menu.duplicate()
	illegal_menu[illegal_menu.find(locked_id)] = alternative
	check(not state.commit_menu_plan(illegal_menu) and state.get_menu_dish_ids() == active_menu, "Authoritative menu commit rejects replacing BOSS-locked dishes")
	check(state.event_menu_candidates(locked_id, &"same").is_empty() and not state.create_event_menu_offer(locked_id, &"same"), "Recipe replacement events cannot remove BOSS-locked dishes")
	var restored = State.new()
	restored.apply_snapshot(state.get_snapshot())
	check(restored.get_or_create_boss_menu_selection(&"scarab", restored.get_menu_dish_ids()) == chosen, "Boss selection survives progression snapshots")

	var planner: Control = preload("res://Scripts/UI/DailyMenuPlanner.gd").new()
	root.add_child(planner)
	planner.open(restored, &"scarab")
	await settle()
	for slot: Button in planner.slot_buttons:
		var id := StringName(slot.get_meta("dish_id", &""))
		if id in chosen:
			check(bool(slot.get_meta("boss_locked", false)) and slot.find_child("BossLockBadge", true, false) != null, "Selected menu card visibly marks BOSS-locked dishes")
			var before: Array[StringName] = planner.draft.duplicate()
			planner._slot_pressed(id, Items.get_item_category(id))
			check(planner.draft == before, "Locked dish cannot be removed from its menu slot")
			planner._dish_pressed(id)
			check(planner.draft == before, "Locked dish cannot be removed from its recipe card")
	check(chosen.all(func(id: StringName) -> bool: return id in planner.draft), "All BOSS selections remain in the editable menu")
	planner.pending_dish = alternative
	var before_replacement: Array = planner.draft.duplicate()
	planner._slot_pressed(locked_id, Items.get_item_category(locked_id))
	check(planner.draft == before_replacement and planner.pending_dish == alternative, "Pending replacement cannot overwrite a locked slot")
	var editable_id: StringName = &""
	for id: StringName in planner.slot_ids:
		if id not in chosen and Items.get_item_category(id) == Items.get_item_category(alternative):
			editable_id = id
			break
	planner._slot_pressed(editable_id, Items.get_item_category(editable_id))
	check(alternative in planner.draft and chosen.all(func(id: StringName) -> bool: return id in planner.draft), "Other dishes in the same category can still be replaced")
	planner.queue_free()
	await process_frame

	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.progression_state.reset(50, 3, 477)
	flow.progression_state.unlock_dishes(Items.get_all_dish_ids())
	flow.progression_state._set_map_mechanism_order([&"scarab", &"quicksand", &"sandstorm", &"monitor"])
	flow._refresh_order_groups_for_current_day()
	var actual_group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	var actual_boss_ids: Array = actual_group.get("boss_selected_menu_dish_ids", [])
	var actual_guest_orders: Array = actual_group.get("boss_special_orders", [])
	check(actual_boss_ids == flow.progression_state.get_or_create_boss_menu_selection(&"scarab", flow.progression_state.get_menu_dish_ids()), "Live order build uses the stored menu selection")
	var requested_ids: Array[StringName] = []
	for order: Dictionary in actual_guest_orders:
		if bool(order.get("boss_selected_menu_dish", false)) and order.dish_item_id not in requested_ids: requested_ids.append(order.dish_item_id)
	check(requested_ids == actual_boss_ids and actual_guest_orders.size() == 7, "Live banquet repeats only locked dishes and ends with its signature")
	var expected_fixed_xp: int = maxi(flow.progression_state.xp_for_next_level - flow.progression_state.xp, 0) + flow.progression_state._get_xp_requirement_for_level(flow.progression_state.level + 1)
	check(actual_guest_orders.back().boss_fixed_xp_reward == expected_fixed_xp and actual_guest_orders.all(func(order: Dictionary) -> bool: return int(order.xp_reward) == 0), "BOSS reward is a fixed two-level XP grant, independent of dish values")
	var boss_manager: Node = preload("res://Scripts/Orders/OrderManager.gd").new()
	root.add_child(boss_manager)
	boss_manager.set_process(false)
	boss_manager.begin_banquet(actual_guest_orders)
	boss_manager.special_guest_time_remaining = boss_manager.special_guest_patience_duration * .8
	var completed_boss_orders: Array[Dictionary] = []
	boss_manager.order_completed.connect(func(order: Dictionary) -> void: completed_boss_orders.append(order))
	for course in range(7):
		var current: Dictionary = boss_manager.get_active_orders()[0] if boss_manager.has_active_order() else {}
		check(not current.is_empty(), "Banquet course %d is available" % (course + 1))
		if current.is_empty(): break
		boss_manager.complete_current_order(int(current.target_slot), true, String(current.order_id))
	check(completed_boss_orders.size() == 7 and completed_boss_orders.slice(0, 6).all(func(order: Dictionary) -> bool: return int(order.xp_reward) == 0), "No BOSS XP is paid until the banquet finale")
	if completed_boss_orders.size() == 7:
		var last_boss_order: Dictionary = completed_boss_orders.back()
		check(int(last_boss_order.xp_reward) == roundi(expected_fixed_xp * 1.5), "BOSS XP reaches at most a fifty percent bonus at eighty percent patience")
		check(int(last_boss_order.patience_bonus_gold) == roundi(float(last_boss_order.gold_reward) / 1.5 * .5), "BOSS gold patience bonus also caps at fifty percent")
	boss_manager.queue_free()
	await process_frame
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = resolution
		root.content_scale_size = resolution
		flow._open_menu_dish_overlay()
		await settle()
		var live_planner: Control = flow.daily_menu_planner
		check(live_planner.boss_menu_dish_ids == actual_boss_ids, "Live planner shows the same locked dishes as BOSS orders at %s" % resolution)
		for card: Button in live_planner.slot_buttons:
			if not card.get_meta("boss_locked", false): continue
			var badge: Control = card.find_child("BossLockBadge", true, false)
			check(badge != null and card.get_global_rect().encloses(badge.get_global_rect()), "Lock icon fits inside the corresponding selected dish card at %s" % resolution)
			var escaped: Array[String] = []
			for child: Control in card.find_children("*", "Control", true, false):
				if not card.get_global_rect().grow(1).encloses(child.get_global_rect()): escaped.append(String(child.name))
			check(escaped.is_empty(), "Locked dish recipe remains inside its card at %s: %s" % [resolution, escaped])
	flow.daily_menu_planner.hide()
	flow.run_context.selected_order_group.clear()
	var requirements: Array[StringName] = flow._collect_current_menu_ingredient_ids()
	var boss_dishes: Array[StringName] = []
	for order: Dictionary in actual_guest_orders:
		if Items.is_boss_dish(order.dish_item_id): boss_dishes.append(order.dish_item_id)
	var boss_ingredients: Array[StringName] = preload("res://Scripts/Core/MenuRequirementsQuery.gd").collect_ingredient_ids(boss_dishes)
	check(boss_ingredients.all(func(id: StringName) -> bool: return id in requirements), "BOSS signature ingredients are available during night planning before orders are built")
	flow.run_context.selected_order_group = actual_group
	flow.progression_state.day_index = 4
	var next_day: Array[StringName] = flow._collect_current_menu_ingredient_ids()
	var menu_only: Array[StringName] = preload("res://Scripts/Core/MenuRequirementsQuery.gd").collect_ingredient_ids(flow.progression_state.get_menu_dish_ids())
	check(next_day == menu_only, "Yesterday's BOSS orders cannot create ingredient boxes the next night")
	flow.progression_state.day_index = 6
	check(flow._get_daily_boss_mechanism_id() == &"monitor", "Final day uses the monitor BOSS selection")
	var final_selection: Array = flow.progression_state.get_or_create_boss_menu_selection(&"monitor")
	check(final_selection.size() == 3 and final_selection.all(func(id: StringName) -> bool: return id in flow.progression_state.get_menu_dish_ids()), "Final BOSS courses override and enter the player's menu")
	flow._refresh_order_groups_for_current_day()
	var final_group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	var final_orders: Array = final_group.get("boss_special_orders", [])
	check(final_group.get("boss_selected_menu_dish_ids", []) == final_selection, "Final-day live order group keeps the locked menu selection")
	check(final_orders.filter(func(order: Dictionary) -> bool: return bool(order.get("boss_selected_menu_dish", false))).size() == 9 and final_orders.size() == 10 and final_orders.back().dish_item_id == Items.DISH_MONITOR_ROYAL_BANQUET_ID, "Final banquet repeats selected dishes for nine courses and serves fixed signature last")
	main.queue_free()
	paused = false
	await process_frame
	print("BOSS MENU SELECTION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
