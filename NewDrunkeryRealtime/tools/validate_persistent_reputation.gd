extends "res://tools/validate_conveyor_auto_feed.gd"

const Reputation = preload("res://Scripts/Progression/RunReputationState.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Penalties = preload("res://Scripts/Progression/RunPenaltyDefs.gd")
var flow: Node
var manager: Node
var by_grade: Dictionary = {}

func begin_service(balance: int = 500) -> void:
	paused = false
	manager.clear_orders()
	manager.reset_day_tracking()
	flow.customer_traffic.reset()
	flow.progression_state.day_index = 0
	flow.progression_state.modifiers.reset(19)
	flow.progression_state.events.reset()
	flow._refresh_order_groups_for_current_day()
	flow.run_context = Context.new()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	flow.run_context.reputation_state = flow.progression_state.reputation_state
	flow.run_context.reputation = balance
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow._refresh_reputation_warning()
	flow.day_time_remaining = 100
	flow.day_transition_active = false
	flow.input_release_guard_active = false

func dish_order(id: String, dish: StringName, slot: int = 1) -> Dictionary:
	return Groups._order(id, slot, dish, 0)

func serve_one(id: String, dish: StringName) -> void:
	manager.add_orders([dish_order(id, dish)])
	manager.take_order_at_slot(1)
	manager.complete_current_order(1)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	player = main.get_node("Player")
	check(flow.run_context.reputation == 1000 and flow.progression_state.reputation_state.current == 1000, "New run begins with one shared 1000-point balance")
	for dish: StringName in Items.get_all_dish_ids():
		if Items.is_boss_dish(dish): continue
		var kind := "drink" if Items.is_drink(dish) else "dish"
		var grade := clampi(Items.get_dish_difficulty(dish), 1, 3)
		var key := "%s%d" % [kind, grade]
		if not by_grade.has(key): by_grade[key] = dish
	for grade in range(1, 4):
		for kind: String in ["drink", "dish"]:
			var dish: StringName = by_grade["%s%d" % [kind, grade]]
			var order := dish_order("rule", dish)
			check(Reputation.failure_penalty([order], true, false) == [30, 40, 50][grade - 1], "Ordinary failure grade %d" % grade)
			check(Reputation.failure_penalty([order], true, true) == [50, 65, 80][grade - 1], "Elite failure grade %d" % grade)
			check(Reputation.failure_penalty([order], false, true) == 30, "Unaccepted guest always costs thirty")
			begin_service()
			serve_one("grade", dish)
			var gain: int = ([2, 4, 6] if kind == "drink" else [3, 5, 8])[grade - 1]
			check(flow.run_context.reputation == 500 + gain, "Production serving restores %s grade %d" % [kind, grade])
	# A high-grade served course must not determine a later departure's cost.
	begin_service()
	var high := dish_order("elite-high", by_grade.dish3)
	var low := dish_order("elite-low", by_grade.drink1)
	for order: Dictionary in [high, low]:
		order["elite_customer"] = true
		order["customer_order_total"] = 2
	high["customer_order_index"] = 0
	low["customer_order_index"] = 1
	manager.add_orders([high, low])
	manager.take_order_at_slot(1)
	manager.complete_current_order(1)
	manager._expire_customer("slot:1")
	check(flow.run_context.reputation == 500 + 8 - 50, "Elite costs highest remaining grade and preserves already-served rewards")
	begin_service()
	low.customer_order_index = 0
	high.customer_order_index = 1
	manager.add_orders([low, high])
	manager.take_order_at_slot(1)
	var expired: Array[Dictionary] = []
	var record_expiry := func(order: Dictionary) -> void: expired.append(order)
	manager.order_expired.connect(record_expiry)
	manager._expire_customer("slot:1")
	manager.order_expired.disconnect(record_expiry)
	check(expired.size() == 2 and flow.run_context.reputation == 420, "Multi-course elite charges eighty once for remaining high dish")
	flow._on_order_expired(expired.front())
	check(flow.run_context.reputation == 420, "Duplicate failure notification cannot deduct twice")
	begin_service()
	manager.add_orders([high, low])
	manager._expire_customer("slot:1")
	check(flow.run_context.reputation == 470, "Untaken elite costs thirty instead of eighty")
	# Increases add and round up once, recovery remains a fixed integer.
	begin_service()
	flow.progression_state.modifiers.global_multipliers = {&"reputation": 1.48}
	flow.progression_state.modifiers.selected_day = {"debuff": Penalties.effect(&"reputation", 2, true)}
	flow.progression_state.modifiers.selected_day_index = 0
	manager.add_orders([high, low])
	manager.take_order_at_slot(1)
	manager._expire_customer("slot:1")
	check(flow.run_context.reputation == 341, "80 times (1 + 48 percent + 50 percent) rounds up to 159")
	begin_service()
	var serving := dish_order("duplicate", by_grade.dish3)
	serving.merge({"customer_id": "slot:1", "day_customer_index": 0, "flame_blessed": true, "quality_multiplier": 2.0}, true)
	flow.progression_state.modifiers.global_multipliers = {&"gold": 5.0, &"xp": 5.0}
	flow._on_order_completed(serving)
	var gold: int = flow.progression_state.gold
	flow._on_order_completed(serving)
	check(flow.run_context.reputation == 508 and flow.run_context.completed_orders == 1 and flow.progression_state.gold == gold, "A duplicate serving cannot grant reputation or rewards twice; bonuses do not scale restoration")
	for i in range(60):
		serving.order_id = "uncapped-%d" % i
		flow._on_order_completed(serving)
	check(flow.run_context.reputation == 988, "Sixty more servings recover reputation without a daily cap")
	serving.order_id = "no-reward"
	serving.rewards_disabled = true
	flow._on_order_completed(serving)
	check(flow.run_context.reputation == 988, "Rewards-disabled order gives no reputation")
	serving.order_id = "empty-reward"
	serving.rewards_disabled = false
	serving.gold_reward = 0
	serving.xp_reward = 0
	flow._on_order_completed(serving)
	check(flow.run_context.reputation == 988, "Genuinely rewardless order gives no reputation")
	# Dessert has a unique serving identity, even while the main order remains.
	begin_service()
	manager.add_orders([dish_order("dessert-main", by_grade.drink1)])
	manager.take_order_at_slot(1)
	var dessert := Items.DISH_QINGMEI_SWEET_BOWL_ID
	var signature: String = Items.get_recipe_signature(Items.get_recipe_for_dish(dessert))
	check(manager.offer_dessert(1, dessert, signature), "Real dessert API succeeds")
	var after_dessert: int = flow.run_context.reputation
	check(after_dessert == 500 + Reputation.serving_recovery(dish_order("dessert", dessert)), "Dessert restores its own grade's amount")
	check(not manager.offer_dessert(1, dessert, signature) and flow.run_context.reputation == after_dessert, "Second dessert cannot duplicate recovery")
	manager.complete_current_order(1)
	check(flow.run_context.reputation == after_dessert + 2, "Main serving and dessert remain distinct")
	# Full lifecycle: serving, perfect close, night, menu, next day, snapshot.
	begin_service()
	serve_one("perfect", by_grade.drink1)
	flow._begin_service_closing()
	flow._handle_wave_order_resolution()
	check(flow.run_context.perfect_service_awarded and flow.run_context.reputation == 602, "Real perfect settlement restores one hundred")
	flow._enter_result(true, "duplicate")
	check(flow.run_context.reputation == 602, "Settlement cannot repeat perfect recovery")
	flow._enter_night_rest()
	check(flow.run_context.reputation == 602 and flow.progression_state.reputation_state.current == 602, "Night keeps the shared reputation balance")
	flow.progression_state.modifiers.resolved_global_day = 1
	flow._enter_order_group_select()
	check(flow.run_context.reputation == 602, "Opening difficulty selection does not refill reputation")
	flow._confirm_selected_group()
	check(flow.run_context.reputation == 602, "Confirming the next day does not refill reputation")
	var restored := Progression.new()
	restored.apply_snapshot(flow.progression_state.get_snapshot())
	check(restored.reputation_state.current == 602, "Snapshot roundtrip keeps reputation")
	restored.reset(0)
	check(restored.reputation_state.current == 1000, "New run clears previous reputation loss")
	restored.reputation_state.current = 80
	restored.apply_snapshot({"gold": 10})
	check(restored.reputation_state.current == 1000, "Older snapshot without reputation loads safely")
	# Failure protection prevents the deduction, never erases service failure.
	begin_service()
	flow.progression_state.events.daily_charm = true
	serve_one("before-charm", by_grade.drink1)
	flow._on_customer_queue_lost(99)
	check(flow.run_context.reputation == 502 and not flow.run_context.perfect_service, "Charm protects the balance but invalidates a perfect day")
	flow._begin_service_closing()
	flow._handle_wave_order_resolution()
	check(not flow.run_context.perfect_service_awarded and flow.run_context.reputation == 502, "Protected failure cannot earn perfect reward")
	begin_service()
	serve_one("before-queue-clear", by_grade.drink1)
	flow.customer_traffic.waiting_guests.append({"visit": 10})
	flow._begin_service_closing()
	flow._handle_wave_order_resolution()
	check(flow.run_context.reputation == 502 and not flow.run_context.perfect_service_awarded, "Closing with unserved queue grants no perfect reward or extra queue charge")
	begin_service()
	serve_one("before-untaken-close", by_grade.drink1)
	manager.add_orders([dish_order("untaken-close", by_grade.dish3)])
	flow._begin_service_closing()
	flow._handle_wave_order_resolution()
	check(flow.run_context.reputation == 502 and flow.run_context.state == Context.LevelState.WAVE_ACTIVE and manager.customers.size() == 1, "Untaken seated guest remains after closing without an artificial failure")
	manager._expire_customer("slot:1")
	check(flow.run_context.reputation == 472 and not flow.run_context.perfect_service_awarded, "Natural untaken guest timeout still costs thirty and prevents perfect reward")
	begin_service()
	flow._begin_service_closing()
	flow._handle_wave_order_resolution()
	check(flow.run_context.reputation == 500 and not flow.run_context.perfect_service_awarded, "Empty day gives no perfect recovery")
	begin_service(999)
	serve_one("capped", by_grade.dish3)
	flow._begin_service_closing()
	flow._handle_wave_order_resolution()
	check(flow.run_context.reputation == 1000 and flow.run_context.reputation_recovered == 1 and flow.run_context.perfect_reputation_recovered == 0, "Restoration clamps at one thousand and settlement reports actual recovery")
	# BOSS ordinary courses (zero XP) still recover; signature recovers twelve.
	begin_service()
	var boss_order := dish_order("boss-signature", Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID)
	flow._on_order_completed(boss_order)
	check(flow.run_context.reputation == 512, "BOSS signature restores twelve")
	var banquet_course := dish_order("boss-regular", by_grade.drink1)
	banquet_course.xp_reward = 0
	banquet_course.special_guest = true
	flow._on_order_completed(banquet_course)
	check(flow.run_context.reputation == 514, "Gold-only BOSS course still restores reputation")
	var ticks: Array[int] = []
	var record_tick := func(amount: int) -> void: ticks.append(amount)
	manager.special_guest_penalty_tick.connect(record_tick)
	manager.special_guest_active = true
	manager.special_guest_patience_duration = 180
	manager.special_guest_time_remaining = 0
	manager.special_guest_rage_triggered = true
	manager.special_guest_penalty_cooldown = 1
	manager._process_banquet_clock(0.9)
	check(ticks.is_empty(), "BOSS penalty waits one overdue second")
	manager._process_banquet_clock(0.1)
	check(ticks == [3] and flow.run_context.reputation == 511 and not flow.run_context.perfect_service, "BOSS first second costs three and invalidates perfect service")
	manager._process_banquet_clock(59.0)
	check(ticks.size() == 60 and ticks.back() == 14 and flow.run_context.reputation == 4, "Sixty cumulative overdue seconds still deduct 510 from the real shared balance")
	manager.special_guest_penalty_tick.disconnect(record_tick)
	begin_service(1000)
	flow.progression_state.events.apply_multiplier(&"reputation", 1.5)
	manager.special_guest_active = true
	manager.special_guest_patience_duration = 180.0
	manager.special_guest_time_remaining = 0.0
	manager.special_guest_rage_triggered = true
	manager._process_banquet_clock(1.0)
	check(flow.run_context.reputation == 995, "Modified reputation loss is deducted after the first overdue second")
	manager._process_banquet_clock(4.0)
	check(flow.run_context.reputation == 977, "Splitting the modified first five seconds still deducts twenty-three, avoiding repeated rounding")
	manager._process_banquet_clock(55.0)
	check(flow.run_context.reputation == 232, "One minute retains the original 768 loss with fifty percent increase")
	begin_service(1000)
	manager.special_guest_active = true
	manager.special_guest_patience_duration = 180.0
	manager.special_guest_time_remaining = 0.0
	manager.special_guest_rage_triggered = true
	manager._process_banquet_clock(90.0)
	check(flow.run_context.reputation == 0 and flow.run_context.state == Context.LevelState.LEVEL_FAILED, "Ninety overdue seconds can end a full-reputation run")
	for day in [3, 6]:
		begin_service()
		flow.progression_state.day_index = day
		flow._refresh_order_groups_for_current_day()
		var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
		flow.run_context.selected_order_group = group
		flow.run_context.service_closing = true
		flow.run_context.special_guest_arrived = true
		var expected := 600
		for order: Dictionary in group.boss_special_orders:
			expected += Reputation.serving_recovery(order)
		manager.begin_banquet(group.boss_special_orders, 5)
		var guard := 0
		while manager.special_guest_active and guard < 100:
			guard += 1
			for order: Dictionary in manager.get_active_orders():
				manager.complete_current_order(int(order.target_slot), true, String(order.order_id))
		check(guard < 100 and flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "Day %d actual banquet finishes normally" % (day + 1))
		check(flow.run_context.perfect_service_awarded and flow.run_context.reputation == mini(expected, 1000), "Day %d perfect banquet recovers each serving plus one hundred" % (day + 1))
	begin_service(299)
	serve_one("danger-recovery", by_grade.dish3)
	check(flow.run_context.reputation == 307 and not flow.run_context.danger_active, "Recovering above thirty percent clears the warning")
	begin_service(20)
	flow._on_customer_queue_lost(100)
	check(flow.run_context.reputation == 0 and flow.run_context.state == Context.LevelState.LEVEL_FAILED, "Zero reputation fails the run")
	await settle()
	main.free()
	print("PERSISTENT REPUTATION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
