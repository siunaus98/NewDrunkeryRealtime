extends SceneTree

const Arrivals = preload("res://Scripts/Orders/CustomerArrivalController.gd")
const Manager = preload("res://Scripts/Orders/OrderManager.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func make_manager() -> Node:
	var manager: Node = Manager.new()
	root.add_child(manager)
	manager.set_process(false)
	return manager

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func _run() -> void:
	var arrivals: Arrivals = Arrivals.new()
	var manager: Node = make_manager()
	var context: Context = Context.new()
	context.state = Context.LevelState.WAVE_ACTIVE
	context.selected_order_group = {"regular_menu_dish_ids": [Items.DISH_CRISP_PLATE_ID, Items.DISH_QINGMEI_SWEET_BOWL_ID]}
	var progression: Progression = Progression.new()
	arrivals.reset_day(3.0, 20261130)
	var events: Array[Dictionary] = arrivals.tick(0, manager, context, progression, 1, 60, 1.0, 1.0)
	check(manager.customers.size() == 1 and arrivals.visits == 1 and events.is_empty(), "First scheduled guest seats immediately")
	check(manager.get_first_unresolved_order().dish_item_id == Items.DISH_CRISP_PLATE_ID, "Regular menu filters desserts")
	check(arrivals.get_free_slot(manager, context, 1) == -1, "Locked windows do not seat extra guests")
	arrivals.schedule.remaining = 0
	events = arrivals.tick(0, manager, context, progression, 1, 60, 2.0, 1.0)
	check(events.size() == 1 and events[0].type == &"waiting", "Full restaurant emits a waiting event")
	check(is_equal_approx(float(arrivals.traffic.waiting_guests[0].duration), 150.0), "Queue duration uses current patience multiplier")
	arrivals.schedule.remaining = 100
	arrivals.tick(5, manager, context, progression, 1, 60, 2.0, 2.0)
	check(is_equal_approx(float(arrivals.traffic.waiting_guests[0].remaining), 140.0), "Queue decay uses current decay multiplier")
	manager.clear_orders()
	arrivals.tick(0, manager, context, progression, 1, 60, 2.0, 2.0)
	var queued_order: Dictionary = manager.get_first_unresolved_order()
	check(is_equal_approx(float(queued_order.order_take_time_remaining), float(queued_order.order_take_patience_duration)), "Seating starts a fresh order-taking clock independent of queue patience")
	check(arrivals.visits == 2 and arrivals.traffic.waiting_guests.is_empty(), "Queue admission increments seated visits once")
	manager.clear_orders()
	arrivals.reset_day(3.0, 13)
	progression.menu_non_drink_ids.assign([Items.DISH_CRISP_PLATE_ID])
	progression.menu_drink_ids.clear()
	check(arrivals.summon_flyer(manager, context, progression, 1, 60) == Arrivals.FlyerResult.SEATED, "Flyer immediately seats when room exists")
	check(is_equal_approx(float(manager.get_first_unresolved_order().facility_reward_multiplier), 1.10), "Immediate flyer keeps reward multiplier")
	check(arrivals.summon_flyer(manager, context, progression, 1, 60) == Arrivals.FlyerResult.QUEUED, "Flyer joins queue when full")
	manager.clear_orders()
	check(arrivals.summon_flyer(manager, context, progression, 1, 60) == Arrivals.FlyerResult.QUEUED, "New flyer cannot overtake waiting flyer despite free slot")
	arrivals.schedule.remaining = 100
	arrivals.tick(0, manager, context, progression, 1, 60, 1.0, 1.0)
	check(arrivals.traffic.waiting_guests.size() == 1 and is_equal_approx(float(manager.get_first_unresolved_order().facility_reward_multiplier), 1.10), "Queued flyer retains reward multiplier and one admission per tick")
	var counts: int = manager.customers.size()
	check(arrivals.summon_flyer(manager, context, progression, 1, 0) == Arrivals.FlyerResult.REJECTED, "Flyer rejects after closing")
	context.state = Context.LevelState.NIGHT_REST
	check(arrivals.summon_flyer(manager, context, progression, 1, 60) == Arrivals.FlyerResult.REJECTED, "Flyer rejects at night")
	check(manager.customers.size() == counts, "Rejected flyers do not add orders")
	context.state = Context.LevelState.WAVE_ACTIVE
	context.service_closing = true
	check(arrivals.tick(10, manager, context, progression, 1, 60, 1.0, 1.0).is_empty() and arrivals.traffic.waiting_guests.is_empty(), "Closing clears queue without lost events")
	context.service_closing = false
	context.selected_order_group.boss_special_orders = Groups.get_boss_special_orders(&"scarab")
	manager.clear_orders()
	var boss_slot := arrivals.get_free_slot(manager, context, 3)
	check(boss_slot in [2, 3], "Boss day reserves window one and chooses another table")
	check(arrivals.get_free_slot(manager, context, 1) == -1, "Reserved Boss window cannot be used when all other windows locked")
	context.selected_order_group = {"regular_menu_dish_ids": [Items.DISH_QINGMEI_SWEET_BOWL_ID]}
	arrivals.seat_customer({"remaining": 1.0, "duration": 0.0}, manager, context, progression, 1)
	check(manager.get_first_unresolved_order().dish_item_id == Items.DISH_RED_ID, "Empty valid regular menu uses existing fallback dish")
	check(is_finite(float(manager.get_first_unresolved_order().order_take_time_remaining)), "Zero queue duration is safe")
	arrivals.traffic.waiting_guests.append({"remaining": 2.0, "duration": 5.0})
	arrivals.reset_day(6.0, 42)
	check(arrivals.visits == 0 and arrivals.previous_dish == &"" and arrivals.traffic.waiting_guests.is_empty(), "New day clears visits, previous dish and queue")
	check(is_equal_approx(arrivals.schedule.mean_interval, 10.0) and is_zero_approx(arrivals.schedule.remaining), "New day uses changed arrival rate")
	var replacement_manager: Node = make_manager()
	var replacement_context: Context = Context.new()
	replacement_context.state = Context.LevelState.WAVE_ACTIVE
	replacement_context.selected_order_group = {"regular_menu_dish_ids": [Items.DISH_GOLDEN_FLATBREAD_ID]}
	var replacement_progression: Progression = Progression.new()
	arrivals.tick(0, replacement_manager, replacement_context, replacement_progression, 1, 60, 1.0, 1.0)
	check(replacement_manager.get_first_unresolved_order().dish_item_id == Items.DISH_GOLDEN_FLATBREAD_ID, "Replacement context and manager are used immediately")
	check(manager.get_first_unresolved_order().dish_item_id == Items.DISH_RED_ID, "Old manager is no longer updated")
	check(arrivals.tick(0, null, replacement_context, replacement_progression, 1, 60, 1.0, 1.0).is_empty(), "Missing manager is safe")
	# Replay the original selection call with a separate seeded RNG to prove
	# the extraction preserves its random stream and previous-dish tracking.
	var seeded_menu: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_RED_ID]
	replacement_context.selected_order_group = {"regular_menu_dish_ids": seeded_menu}
	replacement_progression.day_index = 2
	arrivals.reset_day(3.0, 731)
	var original_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	original_rng.seed = 731
	var previous: StringName = &""
	var previous_courses := 1
	for visit: int in range(1, 41):
		replacement_manager.clear_orders()
		var expected: Array[Dictionary] = Groups.create_arriving_customer(seeded_menu, 2, 1, visit, original_rng, previous, previous_courses < 3)
		arrivals.seat_customer({"remaining": 75.0, "duration": 75.0}, replacement_manager, replacement_context, replacement_progression, 1)
		var actual: Array = replacement_manager.get_waiting_orders()
		check(actual.size() == expected.size(), "Seeded guest retains course count")
		for index: int in range(mini(expected.size(), actual.size())):
			check(actual[index].dish_item_id == expected[index].dish_item_id and actual[index].customer_name == expected[index].customer_name, "Seeded guest retains menu and name")
		previous = StringName(expected.back().dish_item_id)
		previous_courses = expected.size()
	check(arrivals.previous_dish == previous and arrivals.schedule.rng.state == original_rng.state, "Extraction preserves seeded RNG state and previous dish")
	manager.queue_free()
	replacement_manager.queue_free()
	await process_frame
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	check(flow.customer_arrivals == flow.customer_arrival_controller.schedule and flow.customer_traffic == flow.customer_arrival_controller.traffic, "Existing public queries share controller's single schedule and queue")
	flow.customer_visit = 17
	flow.previous_customer_dish = Items.DISH_RED_ID
	check(flow.customer_arrival_controller.visits == 17 and flow.customer_arrival_controller.previous_dish == Items.DISH_RED_ID, "Compatibility setters update authoritative controller state")
	flow.run_context.initialize({"regular_menu_dish_ids": [Items.DISH_CRISP_PLATE_ID], "customers_per_minute": 6.0})
	flow._enter_prepare_phase()
	check(flow.customer_visit == 0 and flow.previous_customer_dish == &"" and is_equal_approx(flow.customer_arrivals.mean_interval, 10.0), "Real preparation resets controller state and rate")
	main.queue_free()
	await process_frame
	print("CUSTOMER ARRIVAL CONTROLLER: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
