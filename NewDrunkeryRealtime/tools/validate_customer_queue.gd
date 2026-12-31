extends SceneTree

const Traffic = preload("res://Scripts/Orders/CustomerArrivalTraffic.gd")
const Schedule = preload("res://Scripts/Orders/CustomerArrivalSchedule.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks: int = 0
var seats: Array[int] = []
var seat_open: bool = false
var boss_rewards: Array[Dictionary] = []

func collect_boss_reward(data: Dictionary) -> void:
	boss_rewards.append(data)

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func available() -> bool:
	return seat_open

func seat(guest: Dictionary) -> int:
	seats.append(int(guest.visit))
	return 1

func run() -> void:
	var traffic := Traffic.new()
	var schedule := Schedule.new()
	schedule.reset(3, 123)
	var events := traffic.tick(0, schedule, available, seat)
	check(events.size() == 1 and events[0].type == &"waiting" and traffic.snapshot().remaining == 75.0, "First queued guest receives ordinary waiting patience")
	check(schedule.remaining > 0.0, "A queued arrival consumes its deadline")
	traffic.tick(5, schedule, available, seat)
	schedule.remaining = 0
	traffic.tick(0, schedule, available, seat)
	check(traffic.waiting_guests.size() == 2 and traffic.waiting_guests[0].remaining == 70 and traffic.waiting_guests[1].remaining == 75, "Every arrival joins and keeps an independent clock")
	var saved_deadline := schedule.remaining
	seat_open = true
	traffic.tick(0, schedule, available, seat)
	check(seats == [1] and traffic.snapshot().visit == 2 and schedule.remaining == saved_deadline, "Oldest guest seats first without resetting arrivals")
	seat_open = false
	traffic.reset()
	schedule.reset(3, 123)
	for i: int in range(40):
		schedule.remaining = 0
		var arrivals := traffic.tick(0, schedule, available, seat)
		check(arrivals.size() == 1 and arrivals[0].type == &"waiting", "Even a large queue accepts each arrival")
	check(traffic.waiting_guests.size() == 40, "Queue has no guest-count cap")
	schedule.remaining = 1000
	events = traffic.tick(75, schedule, available, seat)
	check(events.size() == 40 and traffic.waiting_guests.is_empty(), "Every queued guest independently expires and reports loss")
	check(traffic.tick(1, schedule, available, seat).is_empty(), "Expired guests cannot be charged twice")
	traffic.reset()
	schedule.reset(3, 123)
	var lost := 0
	for frame: int in range(1800):
		for event: Dictionary in traffic.tick(0.1, schedule, available, seat):
			if event.type == &"lost": lost += 1
	var coarse := Traffic.new()
	var coarse_schedule := Schedule.new()
	coarse_schedule.reset(3, 123)
	var coarse_lost := 0
	for event: Dictionary in coarse.tick(180, coarse_schedule, available, seat):
		if event.type == &"lost": coarse_lost += 1
	check(coarse.visits == traffic.visits and coarse_lost == lost and coarse.waiting_guests.size() == traffic.waiting_guests.size() and is_equal_approx(coarse.snapshot().remaining, traffic.snapshot().remaining), "Coarse frames preserve all arrival and expiry deadlines")
	traffic.close()
	check(not traffic.snapshot().waiting, "Closing clears entire queue without manufacturing losses")
	traffic.reset()
	schedule.reset(3, 222)
	traffic.tick(0, schedule, available, seat, 100, 0.5)
	schedule.remaining = 1000
	traffic.tick(20, schedule, available, seat, 100, 0.5)
	check(traffic.snapshot().remaining == 90, "Queue respects patience duration and decay effects")
	schedule.remaining = 0
	seat_open = true
	seats.clear()
	traffic.tick(0, schedule, available, seat)
	check(seats == [1] and traffic.snapshot().visit == 2, "New arrivals cannot overtake a queued guest or seat two in one frame")
	seat_open = false
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	var manager: Node = main.get_node("OrderManager")
	var stock: Node = main.get_node("StorageManager")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.progression_state.day_index = 0
	flow._refresh_order_groups_for_current_day()
	var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	flow.run_context.initialize(group)
	flow._enter_prepare_phase()
	flow._start_wave_phase()
	for i: int in range(2):
		flow.customer_arrivals.remaining = 0
		flow._tick_customer_arrivals(0)
	check(manager.customers.size() == 3, "Real restaurant reaches its actual three-window cap")
	flow.customer_arrivals.remaining = 0
	flow._tick_customer_arrivals(0)
	check(flow.customer_queue_hud.visible and flow.customer_queue_hud.count_label.text == "×1" and flow.customer_queue_hud.count_label.tooltip_text.contains("1"), "Compact HUD shows exact queue size")
	check(flow.customer_queue_hud.patience.visible and flow.customer_queue_hud.patience.value == 100, "Compact HUD displays oldest guest patience")
	var clock_before: float = flow.day_time_remaining
	var queue_before: float = flow.customer_traffic.snapshot().remaining
	paused = true
	flow._process(15)
	check(flow.day_time_remaining == clock_before and flow.customer_traffic.snapshot().remaining == queue_before, "Pause freezes service and queue clocks")
	paused = false
	flow.customer_arrivals.remaining = 1000
	flow._tick_customer_arrivals(5)
	check(flow.customer_queue_hud.seconds_label.text == "70s", "Compact countdown tracks head guest")
	var reputation: int = flow.run_context.reputation
	flow.customer_arrivals.remaining = 0
	flow._tick_customer_arrivals(0)
	flow.customer_arrivals.remaining = 1000
	check(flow.customer_traffic.waiting_guests.size() == 2 and flow.run_context.reputation == reputation, "Full restaurant accepts another queued guest without instant penalty")
	check(flow.customer_queue_hud.count_label.text == "×2" and flow.customer_queue_hud.seconds_label.text == "70s", "Later arrival does not reset displayed head patience")
	var next_deadline: float = flow.customer_arrivals.remaining
	manager.clear_orders()
	flow._tick_customer_arrivals(0)
	check(manager.customers.size() == 1 and flow.customer_traffic.snapshot().visit == 5 and flow.customer_arrivals.remaining == next_deadline, "Free window admits oldest guest and retains the rest of queue")
	check(is_equal_approx(float(manager.get_first_unresolved_order().order_take_time_remaining), float(manager.get_first_unresolved_order().order_take_patience_duration)), "Seating starts independent full order-taking patience")
	flow._tick_customer_arrivals(0)
	check(manager.customers.size() == 2 and flow.customer_traffic.waiting_guests.is_empty(), "Remaining guest seats on following frame")
	check(not flow.customer_queue_hud.visible, "Empty queue hides compact HUD")
	while flow._get_flyer_slot() > 0:
		flow.customer_arrivals.remaining = 0
		flow._tick_customer_arrivals(0)
	flow.customer_arrivals.remaining = 0
	flow._tick_customer_arrivals(0)
	flow.customer_arrivals.remaining = 1000
	reputation = flow.run_context.reputation
	flow._tick_customer_arrivals(75)
	flow._tick_customer_arrivals(1)
	check(flow.run_context.reputation == reputation - Traffic.LOST_REPUTATION and flow.customer_traffic.waiting_guests.is_empty(), "Real timeout charges once")
	check(flow.customer_queue_hud.loss_label.text == "−30", "Loss notice uses a small numeric badge")
	flow.customer_queue_hud._process(3)
	flow._update_customer_queue_hud()
	check(not flow.customer_queue_hud.visible, "Loss badge clears")
	flow.progression_state.events.daily_charm = true
	reputation = flow.run_context.reputation
	flow._on_customer_queue_lost(1001)
	check(flow.run_context.reputation == reputation and flow.customer_queue_hud.loss_label.text == "◇", "Charm still protects a queued guest")
	flow._on_customer_queue_lost(1002)
	check(flow.run_context.reputation == reputation - Traffic.LOST_REPUTATION, "Charm cannot protect second guest")
	flow.progression_state.events.daily_charm = false
	flow.progression_state.events.begin_wager(flow.progression_state.day_index)
	flow.progression_state.events.apply_multiplier(&"reputation", 1.5)
	reputation = flow.run_context.reputation
	flow._on_customer_queue_lost(1004)
	check(flow.run_context.reputation == reputation - 45 and bool(flow.progression_state.events.wager.failed), "Modifiers and wager include queued guest failures")
	flow.progression_state.events.event_multipliers.erase(&"reputation")
	flow.progression_state.events.wager.clear()
	flow.customer_arrivals.remaining = 0
	flow._tick_customer_arrivals(0)
	reputation = flow.run_context.reputation
	for slot: int in range(1, flow._get_unlocked_serving_counter_count() + 1):
		manager.take_order_at_slot(slot)
	flow.day_time_remaining = 0.1
	flow._process(0.2)
	check(flow.run_context.state == Context.LevelState.WAVE_ACTIVE and flow.run_context.service_closing and flow.customer_traffic.waiting_guests.is_empty() and flow.run_context.reputation == reputation, "Closing releases unseated guests without penalty and keeps seated guests")
	paused = false
	stock.clear_all()
	stock.add_stock(Items.MEAT_WHITE_ID, 17, &"fresh")
	stock.add_stock(Items.MEAT_WHITE_ID, 9, &"frozen")
	stock.add_stock(Items.SANDWORM_CORE_ID, 3, &"fresh")
	flow._enter_result(true, "库存回归")
	check(stock.get_fresh_stock(Items.MEAT_WHITE_ID) == 17 and stock.get_frozen_stock(Items.MEAT_WHITE_ID) == 9 and stock.get_fresh_stock(Items.SANDWORM_CORE_ID) == 3, "Day settlement retains all fresh, frozen and Boss stock exactly")
	paused = false
	flow._enter_night_rest()
	check(stock.get_fresh_stock(Items.MEAT_WHITE_ID) == 17 and stock.get_frozen_stock(Items.MEAT_WHITE_ID) == 9, "Starting the next night neither halves nor refills previous inventory")
	check(not flow.customer_queue_hud.visible, "Night hides queue warning")
	paused = false
	flow.input_release_guard_active = false
	var boss_group: Dictionary = Groups.append_boss_special_orders(group, &"scarab")
	flow.run_context.initialize(boss_group)
	flow._enter_prepare_phase()
	flow._start_wave_phase()
	while flow._get_flyer_slot() > 0:
		flow.customer_arrivals.remaining = 0
		flow._tick_customer_arrivals(0)
	flow.customer_arrivals.remaining = 0
	flow._tick_customer_arrivals(0)
	check(not flow.customer_traffic.waiting_guests.is_empty(), "Boss day also supports a waiting visitor before closing")
	flow.day_time_remaining = 0.1
	flow._process(0.2)
	check(flow.run_context.special_guest_arrived and flow.run_context.state == Context.LevelState.WAVE_ACTIVE, "Boss day retains special-customer finale")
	check(not flow.customer_traffic.waiting_guests.is_empty(), "Legacy individual BOSS service preserves the regular waiting queue")
	check(main.get_node("BattleManager").wave_active, "Boss finale keeps enemy spawning active")
	var actor: Node = main.get_node("Player")
	actor.clear_held_item()
	var point: Node2D = load("res://Scenes/Forage/forage_point.tscn").instantiate()
	main.add_child(point)
	point.position = actor.position + Vector2(200, 0)
	point.set_process(false)
	check(point.storage_manager == stock and point.interact_with_player(actor), "Foraging remains available during Boss finale")
	var leaf_before: int = stock.get_fresh_stock(Items.VEG_LEAF_ID)
	point._select_option({"item_id": Items.VEG_LEAF_ID, "yield_amount": 3})
	check(stock.get_fresh_stock(Items.VEG_LEAF_ID) >= leaf_before + 3, "Boss finale forage supplies real fresh ingredients")
	var battle: Node = main.get_node("BattleManager")
	var drops_before: int = get_nodes_in_group("battle_drops").size()
	var enemy := Node2D.new()
	main.add_child(enemy)
	battle._on_enemy_defeated(enemy, Items.MEAT_WHITE_ID, 1, actor.position)
	check(get_nodes_in_group("battle_drops").size() > drops_before, "Defeated enemies still create drops during Boss finale")
	var drop: Node = get_nodes_in_group("battle_drops").back()
	var meat_before: int = stock.get_fresh_stock(Items.MEAT_WHITE_ID)
	drop._collect_into_storage()
	check(stock.get_fresh_stock(Items.MEAT_WHITE_ID) == meat_before + 1, "Boss finale drops still replenish stock")
	var before_visits: int = flow.customer_visit
	flow._tick_customer_arrivals(0)
	check(flow.customer_visit == before_visits and not flow.can_summon_flyer_customer(), "Last-call cutoff prevents flyer arrivals during legacy BOSS service too")
	for slot: int in range(2, flow._get_unlocked_serving_counter_count() + 1):
		manager.take_order_at_slot(slot)
	manager.take_order_at_slot(1)
	for course: int in range(3):
		manager.complete_current_order(1)
	check(flow.run_context.state == Context.LevelState.WAVE_ACTIVE, "Boss completion waits for remaining seated customers")
	for slot: int in range(2, flow._get_unlocked_serving_counter_count() + 1):
		if manager.customers.has("slot:%d" % slot):
			manager.take_order_at_slot(slot)
			while manager.has_active_order_for_slot(slot):
				manager.complete_current_order(slot)
	check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "Boss completion still settles the day")
	# Use a separate manager so reward tests cannot settle the live run early.
	var reward_manager: Node = load("res://Scripts/Orders/OrderManager.gd").new()
	root.add_child(reward_manager)
	reward_manager.set_process(false)
	reward_manager.order_completed.connect(collect_boss_reward)
	for ratio: float in [1.0, 0.5, 0.0]:
		boss_rewards.clear()
		reward_manager.set_orders(boss_group.boss_special_orders)
		reward_manager.take_order_at_slot(1)
		# Earlier courses restore patience. Isolate the completion-time ratio
		# immediately before the final course to test bonus scaling itself.
		for index: int in range(boss_group.boss_special_orders.size() - 1):
			reward_manager.complete_current_order(1)
			check(not boss_rewards.back().has("patience_bonus_gold_reward") and not boss_rewards.back().has("patience_bonus_xp_reward"), "Intermediate courses do not pay completion bonuses")
		reward_manager.special_guest_time_remaining = reward_manager.special_guest_patience_duration * ratio
		reward_manager.complete_current_order(1)
		var last: Dictionary = boss_rewards.back()
		var base_gold: int = int(boss_group.boss_special_orders.back().gold_reward)
		var base_xp: int = int(boss_group.boss_special_orders.back().xp_reward)
		var bonus_ratio: float = minf(ratio / Groups.BOSS_PATIENCE_BONUS_CAP_RATIO, 1.0) * Groups.BOSS_PATIENCE_BONUS_MAX
		base_xp = int(boss_group.boss_special_orders.back().get("boss_fixed_xp_reward", base_xp))
		check(last.gold_reward == base_gold + roundi(base_gold * bonus_ratio) and last.xp_reward == base_xp + roundi(base_xp * bonus_ratio), "Boss final course rewards scale with remaining patience: %s" % ratio)
		check(last.patience_bonus_gold == roundi(base_gold * bonus_ratio) and last.patience_bonus_xp == roundi(base_xp * bonus_ratio), "Completion bonus fields reflect final patience")
	reward_manager.queue_free()
	paused = false
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.run_context.reputation = 1
	flow._on_customer_queue_lost(1003)
	check(flow.run_context.state == Context.LevelState.LEVEL_FAILED, "Queue losses still fail the run at zero reputation")
	main.queue_free()
	await process_frame
	print("CUSTOMER QUEUE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
