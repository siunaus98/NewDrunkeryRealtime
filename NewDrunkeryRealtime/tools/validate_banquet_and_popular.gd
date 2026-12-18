extends "res://tools/validate_conveyor_serving.gd"

const Banquet = preload("res://Scripts/Orders/BossBanquetDefs.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Popular = preload("res://Scripts/Orders/DailyPopularDishes.gd")
const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
var banquet_finishes := 0

func validate_popular() -> void:
	var state := Progression.new()
	state.reset(100, 0, 521)
	var initial := state.get_menu_dish_ids()
	var preview := state.get_popular_dishes()
	check(preview.size() == 2 and preview.all(func(id: StringName) -> bool: return id in initial and not Items.is_dessert(id)), "First two days preview two non-dessert menu dishes")
	check(state.get_popular_dishes() == preview and state.daily_popular_dishes.is_empty(), "Preview is stable but does not freeze selection")
	var reversed := initial.duplicate()
	reversed.reverse()
	check(Popular.preview(reversed, 0, 521) == preview, "Menu order cannot reroll popular dishes")
	state.day_index = 4
	var popular := state.freeze_popular_dishes()
	check(popular.size() == 2, "Every day selects two hot dishes")
	check(popular.all(func(id: StringName) -> bool: return id in initial), "Hot dishes always belong to the player's menu")
	var medium_menu: Array[StringName] = []
	for id: StringName in Items.get_all_dish_ids():
		if not Items.is_boss_dish(id) and not Items.is_dessert(id) and Items.get_dish_difficulty(id) == 2: medium_menu.append(id)
	var medium_hot := Popular.preview(medium_menu, 4, 521)
	check(medium_hot.size() == 2 and medium_hot.all(func(id: StringName) -> bool: return Items.get_dish_difficulty(id) == 2), "Days five and six choose two medium hot dishes when available")
	var snapshot := state.get_snapshot()
	var restored := Progression.new()
	restored.reset(100)
	restored.apply_snapshot(snapshot)
	check(restored.get_popular_dishes() == popular, "Frozen popular dishes survive day snapshots")
	check(state.get_popular_dishes([Items.DRINK_ROYAL_AGED_ID]) == popular, "After prep starts menu preview cannot reroll the frozen list")
	state.day_index = 5
	check(not state.daily_popular_dishes.has("5"), "Next day starts with a fresh preview")
	var menu: Array[StringName] = []
	for level in range(1, 4):
		var matching: Array[StringName] = []
		for id: StringName in Items.get_all_dish_ids():
			if Items.get_item_category(id) == &"drink" and Items.get_dish_difficulty(id) == level: matching.append(id)
		menu.append_array(matching.slice(0, 2))
	var hot: Array[StringName] = [menu[2], menu[4]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 850
	var counts := [0, 0, 0]
	var hot_draws := 0
	var first_hot_count := 0
	for index in range(16000):
		var id := Groups._choose_weighted_dish(menu, rng, hot[0], 6, hot)
		var level := Items.get_dish_difficulty(id) - 1
		counts[level] += 1
		if id in hot:
			hot_draws += 1
			if id == hot[0]: first_hot_count += 1
	for level in range(3):
		check(absf(float(counts[level]) / 16000 - [0.2, 0.5, 0.3][level]) < 0.025, "Fifty-percent popular branch blends into the target day-tier curve")
	check(float(hot_draws) / 16000 >= 0.5, "Hot dishes receive at least half of all order draws")
	var heat_rng := RandomNumberGenerator.new()
	heat_rng.seed = 851
	var first_heat_draws := 0
	for index in range(10000):
		if Groups.draw_popular_dish(hot, heat_rng) == hot[0]: first_heat_draws += 1
	check(absf(float(first_heat_draws) / 10000 - 0.5) < 0.025, "The two heat dishes have equal theoretical draw probability")

func validate_banquet_data() -> void:
	for mechanism: StringName in [&"quicksand", &"scarab", &"sandstorm", &"monitor"]:
		var final_boss := mechanism == &"monitor"
		var source := Groups.get_boss_special_orders(mechanism, [Items.DISH_CRISP_PLATE_ID, Items.DRINK_GOLD_ALE_ID, Items.DISH_WHITE_PLATE_ID])
		var orders := Banquet.build(source, final_boss, 7 if final_boss else 5)
		check(orders.size() == (10 if final_boss else 7), "Banquet has finite advertised number of dishes: " + String(mechanism))
		var before := 0
		var after := 0
		var xp_sources := 0
		var members := {}
		for order: Dictionary in source: before += int(order.gold_reward)
		for order: Dictionary in orders:
			after += int(order.gold_reward)
			members[order.target_slot] = true
			if int(order.get("boss_fixed_xp_reward", 0)) > 0: xp_sources += 1
		check(after == before, "Extra courses redistribute existing BOSS gold budget instead of multiplying it")
		check(xp_sources == 1 and orders.back().get("boss_fixed_xp_reward", 0) > 0, "Fixed XP is paid once on the finale")
		check(members.size() == (5 if final_boss else 3), "Guests occupy advertised table count")
		check(Items.is_boss_dish(orders.back().dish_item_id), "Signature dish is the finite finale")

func finish_active_orders() -> void:
	var guard := 0
	while manager.has_active_order() and guard < 30:
		guard += 1
		var active: Array[Dictionary] = manager.get_active_orders()
		var main_orders := active.filter(func(order: Dictionary) -> bool: return int(order.target_slot) == 1)
		var order: Dictionary = main_orders[0] if not main_orders.is_empty() else active[0]
		if bool(order.get("banquet_finale", false)):
			check(manager.banquet_completed < manager.banquet_total - 1, "Signature opens while followers still have unfinished orders")
			check(manager.customers.size() > 1, "Main guest can be served before followers")
		var counter: Node = get_nodes_in_group("serving_counters").filter(func(node: Node) -> bool: return int(node.slot_number_offset) + 1 == int(order.target_slot))[0]
		player.clear_held_item()
		player.pick_up_item(order.dish_item_id, Items.get_item_texture(order.dish_item_id), &"", Items.get_recipe_signature(order.recipe_items), {"uses_plate": true})
		counter.focused_slot_index = 0
		check(counter.receive_item_from_player(player), "Every banquet course serves through its real target table")
		var served_slot := int(order.target_slot)
		manager.table_dirty_plates.erase(served_slot)
		manager.dirty_plates_changed.emit()
		manager._seat_waiting_banquet_guests()
		if bool(order.get("banquet_finale", false)):
			check(manager.banquet_active and not results.any(func(result: Dictionary) -> bool: return int(result.get("boss_fixed_xp_reward", 0)) > 0), "Serving main signature early keeps banquet active and defers fixed XP to full completion")
		player.clear_held_item()
	check(guard < 30, "No infinite order refill")

func validate_live_banquet(day: int) -> void:
	clear()
	flow.progression_state.reset(100, day, 448)
	flow.progression_state.unlock_dishes(Items.get_all_dish_ids())
	flow._refresh_order_groups_for_current_day()
	var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	check(group.get("boss_banquet", false), "Production BOSS group uses banquet mode")
	flow.run_context.initialize(group)
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 0
	# Open ordinary orders keep their seats while the BOSS arrival timer runs.
	manager.add_orders([Groups._order("departing", 2, Items.DRINK_GOLD_ALE_ID, 0)])
	manager.take_order_at_slot(2)
	manager.add_table_dirty_plate(4)
	var sink: Node = main.get_node("PlateSink")
	var before_dirty: int = sink.dirty_plates
	var before_rep: int = flow.run_context.reputation
	var before_gold: int = flow.progression_state.gold
	flow._begin_service_closing()
	check(is_equal_approx(flow.boss_arrival_countdown_remaining, 30.0) and manager.customers.has("slot:2"), "Closing starts a 30-second BOSS buffer while preserving ordinary orders")
	flow.boss_arrival_countdown_remaining = 0.0
	flow.run_context.boss_arrival_countdown_remaining = 0.0
	flow._process(0.0)
	check(flow.banquet_transition_active and paused, "Arrival animation pauses players and gameplay")
	check(not flow.can_summon_flyer_customer(), "Flyers cannot add guests during the arrival transition")
	check(not manager.banquet_active, "Patience cannot tick before arrival animation ends")
	var transition: Node = flow.get_children().filter(func(node: Node) -> bool: return node.get_script() == load("res://Scripts/UI/BossBanquetArrival.gd"))[0]
	transition._process(3.0)
	check(not paused and not flow.banquet_transition_active and manager.banquet_active, "Animation completes into playable banquet")
	check(flow.run_context.special_guest_arrived, "Arrival recorded once")
	check(flow.run_context.reputation == before_rep and flow.progression_state.gold == before_gold, "Transition preserves earned rewards without charging departing guests")
	check(sink.dirty_plates == before_dirty, "BOSS arrival preserves dirty plates on their original tables")
	check(manager.customers.size() == 4 and manager.customers.has("slot:2"), "Ordinary seated customer keeps the table through BOSS arrival")
	check(manager.banquet_waiting_orders.size() == (0 if day == 3 else 2), "BOSS members without a clean free table wait without taking another order's seat")
	check(not flow.customer_arrival_controller.is_accepting_customers(manager, flow.run_context, 100) and not flow.can_summon_flyer_customer(), "Ordinary and flyer arrivals stop during private banquet")
	check(manager.get_active_orders().any(func(order: Dictionary) -> bool: return not order.get("banquet_member", false)) and manager.get_active_orders().any(func(order: Dictionary) -> bool: return order.get("banquet_member", false)), "Ordinary and BOSS orders coexist")
	flow._update_run_status_hud()
	check(flow.run_status_hud.popular_strip.visible, "Popular recipe reference stays available throughout the banquet")
	var duration: float = manager.special_guest_patience_duration
	manager._process(1.0)
	check(is_equal_approx(manager.special_guest_time_remaining, duration - 1), "Shared clock ticks once, not once per table")
	flow._update_day_clock()
	var clock: Node = flow.run_status_hud.day_clock
	check(clock.visible and clock.progress_layer.phase_text == "宴会" and clock.progress_layer.countdown.visible, "Right-hand business timer changes to visible banquet countdown")
	check(clock.progress_layer.countdown.text.contains("0/%d" % manager.banquet_total), "Timer shows finite completion progress")
	for viewport_size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = viewport_size
		root.content_scale_size = viewport_size
		flow.run_status_hud._layout_ui()
		await settle()
		flow._update_day_clock()
		check(clock.get_global_rect().encloses(clock.progress_layer.countdown.get_global_rect()), "Banquet time and course count remain inside the meter at %s" % viewport_size)
	var counter: Node = main.get_node("TestServingCounter")
	counter.focused_slot_index = 0
	player.clear_held_item()
	player.pick_up_item(&"ice_water", load("res://ArtResource/Facilities/ice_water.svg"))
	check(not counter.receive_item_from_player(player) and player.get_held_item_id() == &"ice_water", "BOSS rejects ice water without consuming it")
	check(not manager.offer_water(1), "Direct/automated water path also refuses BOSS")
	player.clear_held_item()
	var dessert := Items.DISH_QINGMEI_SWEET_BOWL_ID
	var signature := Items.get_recipe_signature(Items.get_recipe_for_dish(dessert))
	manager.special_guest_time_remaining = 0.4 * duration
	manager._process(0)
	check(manager.special_guest_rage_triggered, "Half-patience rage is latched")
	var rage_before: float = manager.special_guest_time_remaining
	manager._process(1.0)
	check(is_equal_approx(rage_before - manager.special_guest_time_remaining, 1.25), "Rage meaningfully accelerates shared patience by 25 percent")
	var remaining: float = manager.special_guest_time_remaining
	check(manager.offer_dessert(1, dessert, signature), "Group accepts dessert")
	check(is_equal_approx(manager.special_guest_time_remaining - remaining, duration * 0.02), "Dessert restores theoretical 20% times group 10%, exactly once")
	check(not manager.offer_dessert(1, dessert, signature), "Each member still has one dessert opportunity")
	remaining = manager.special_guest_time_remaining
	var lost: float = duration - remaining
	manager.restore_all_lost_patience_fraction(0.2)
	check(is_equal_approx(manager.special_guest_time_remaining - remaining, lost * 0.2 * 0.1), "Group-wide blessing recovery scales once and is not multiplied by member count")
	manager.special_guest_time_remaining = 0
	manager._process(6.0)
	check(flow.run_context.reputation < before_rep, "Zero patience inflicts continuing reputation damage")
	var active: Array[Dictionary] = manager.get_active_orders()
	var drink: Dictionary = {}
	for order: Dictionary in active:
		if bool(order.get("banquet_member", false)) and Items.is_drink(order.dish_item_id): drink = order; break
	check(not drink.is_empty(), "Banquet includes a drink request")
	var finishes_before := banquet_finishes
	if not drink.is_empty():
		manager.complete_current_order(int(drink.target_slot), true, String(drink.order_id))
		check(is_equal_approx(manager.special_guest_time_remaining, duration * 0.01), "Drink restores 1% of max shared patience")
		check(manager.banquet_active and banquet_finishes == finishes_before, "Finishing an individual guest does not finish the whole banquet")
		var rep: int = flow.run_context.reputation
		manager._process(0.5)
		check(flow.run_context.reputation == rep and manager.special_guest_rage_triggered, "Recovery suspends zero pressure without clearing rage")
	manager.special_guest_time_remaining = duration * 0.8
	finish_active_orders()
	check(banquet_finishes == finishes_before + 1 and not manager.banquet_active, "Whole banquet completes once after advertised total")
	check(manager.customers.is_empty() and not manager.has_active_order(), "No unpaid regular tail remains after banquet")
	check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "Production flow reaches successful day completion")
	var rewards := results.filter(func(order: Dictionary) -> bool: return int(order.get("boss_fixed_xp_reward", 0)) > 0)
	check(rewards.size() == 1 and rewards[0].xp_reward >= rewards[0].boss_fixed_xp_reward, "Final fixed XP and patience bonus are paid once")
	check(not bool(rewards[0].get("banquet_finale", false)), "Deferred group reward is preserved when a follower finishes last")
	check(rewards[0].patience_bonus_gold == roundi(float(manager.banquet_reward_source.gold_reward) * rewards[0].boss_patience_bonus_ratio), "Signature-based gold bonus does not depend on which table finishes last")
	if is_instance_valid(transition) and not transition.is_queued_for_deletion(): transition.queue_free()
	await settle()

func _run() -> void:
	validate_popular()
	validate_banquet_data()
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	player = main.get_node("Player")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	flow.progression_state.freeze_popular_dishes()
	flow._update_run_status_hud()
	for viewport_size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = viewport_size
		root.content_scale_size = viewport_size
		flow.run_status_hud._layout_ui()
		await settle()
		var hud: Node = flow.run_status_hud
		check(hud.popular_strip.visible and not hud.popular_strip.current_ids.is_empty(), "Popular dishes remain visible during preparation")
		for slot: Control in [hud.action_slot_dash, hud.skill_slot_small, hud.skill_slot_big]:
			check(not hud.popular_strip.get_global_rect().intersects(slot.get_global_rect()), "Popular panel does not cover skill controls")
	manager.order_completed.connect(func(data: Dictionary) -> void: results.append(data))
	manager.special_guest_completed.connect(func() -> void: banquet_finishes += 1)
	await validate_live_banquet(3)
	await validate_live_banquet(6)
	paused = false
	main.queue_free()
	await process_frame
	print("BANQUET AND POPULAR DISHES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
