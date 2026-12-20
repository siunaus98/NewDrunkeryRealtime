extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Arrivals = preload("res://Scripts/Orders/CustomerArrivalController.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(5): await process_frame
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	var manager: Node = main.get_node("OrderManager")
	flow.day_transition_active = false
	flow.input_release_guard_active = false
	for mechanism: StringName in [&"scarab", &"monitor"]:
		flow.progression_state.day_index = 3 if mechanism == &"scarab" else 6
		flow._sync_serving_counters_to_day()
		var group: Dictionary = Groups.append_boss_special_orders({"waves": [{"orders": []}], "regular_menu_dish_ids": [Items.DRINK_GOLD_ALE_ID]}, mechanism, [Items.DISH_CRISP_PLATE_ID, Items.DRINK_GOLD_ALE_ID, Items.DISH_WHITE_PLATE_ID])
		flow.run_context.initialize(group)
		flow.run_context.state = Context.LevelState.WAVE_ACTIVE
		manager.clear_orders()
		flow.customer_arrival_controller.reset_day(3.0, 271)
		flow.customer_traffic.waiting_guests.append({"visit": 1, "duration": 75.0, "remaining": 75.0})
		flow.customer_arrivals.remaining = 100.0
		flow.day_time_remaining = 0.1
		flow._process(0.2)
		check(flow.run_context.special_guest_arrived and manager.special_guest_active, "%s: clock introduces BOSS" % mechanism)
		check(not flow.run_context.service_closing and not manager.closing_active, "%s: BOSS arrival does not start closing pressure" % mechanism)
		check(flow.customer_visit == 1, "%s: queue survives BOSS arrival and seats normally" % mechanism)
		var visits: int = flow.customer_visit
		flow.customer_arrivals.remaining = 0.0
		flow._process(0.1)
		check(flow.customer_visit == visits + 1, "%s: new ordinary guests enter after clock reaches zero" % mechanism)
		check(flow.can_summon_flyer_customer() and flow.summon_flyer_customer(), "%s: flyers work during BOSS service" % mechanism)
		# Preserve an accepted ordinary customer through final BOSS service.
		manager.take_order_at_slot(2)
		flow.customer_traffic.waiting_guests.append({"visit": 99, "duration": 75.0, "remaining": 75.0})
		var queue_hud: Node = flow.customer_queue_hud
		flow._update_customer_queue_hud()
		check(queue_hud.visible, "%s: queue HUD remains visible after scheduled hours" % mechanism)
		manager.take_order_at_slot(1)
		for course: int in range(3):
			manager.complete_current_order(1)
			check(manager.special_guest_active and not flow.run_context.service_closing, "%s: partial BOSS delivery keeps arrivals open" % mechanism)
		var reputation: int = flow.run_context.reputation
		manager.complete_current_order(1)
		check(not manager.special_guest_active and flow.run_context.service_closing and manager.closing_active, "%s: final BOSS course starts closing" % mechanism)
		check(flow.customer_traffic.waiting_guests.is_empty() and manager.customers.size() == 1 and manager.customers.has("slot:2"), "%s: closing clears queue and untaken orders but keeps accepted ordinary guest" % mechanism)
		check(flow.run_context.reputation == reputation, "%s: untaken guests leaving costs no reputation" % mechanism)
		check(not flow.can_summon_flyer_customer() and not flow.summon_flyer_customer(), "%s: flyer stops after BOSS completion" % mechanism)
		visits = flow.customer_visit
		flow.customer_arrivals.remaining = 0.0
		flow._process(0.1)
		check(flow.customer_visit == visits and flow.run_context.state == Context.LevelState.WAVE_ACTIVE, "%s: accepted guest must finish without new arrivals" % mechanism)
		manager.complete_current_order(2)
		check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "%s: last accepted guest completes BOSS day" % mechanism)
		paused = false
	main.queue_free()
	await process_frame
	print("BOSS EXTENDED SERVICE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
