extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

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

func _run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(5):
		await process_frame
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	var manager: Node = main.get_node("OrderManager")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.progression_state.day_index = 0
	flow._refresh_order_groups_for_current_day()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	manager.set_orders([
		{"order_id": "accepted", "target_slot": 1, "dish_item_id": Items.DISH_CRISP_PLATE_ID, "patience_duration": 300},
		{"order_id": "not_accepted", "target_slot": 2, "dish_item_id": Items.DISH_CRISP_PLATE_ID, "patience_duration": 300}
	])
	manager.take_order_at_slot(1, flow.player)
	var reputation: int = flow.run_context.reputation
	manager.begin_closing()
	check(manager.customers.size() == 1 and manager.customers.has("slot:1"), "Closing keeps accepted customer and removes unaccepted customer")
	check(manager.get_waiting_order_for_slot(2).is_empty(), "Departing customer order is removed")
	check(flow.run_context.reputation == reputation - 30 and not flow.run_context.perfect_service, "Unaccepted departure costs thirty and prevents perfect service")
	check(manager.closing_active, "Accepted orders enter closing service")
	var before: float = manager.customers["slot:1"].time_remaining
	manager._process(5)
	var first_loss := before - float(manager.customers["slot:1"].time_remaining)
	before = manager.customers["slot:1"].time_remaining
	manager._process(5)
	var second_loss := before - float(manager.customers["slot:1"].time_remaining)
	check(first_loss > 5 and second_loss > first_loss, "Accepted customer patience decays progressively faster")
	manager.clear_orders()
	check(not manager.closing_active and is_zero_approx(manager.closing_elapsed), "Next service reset clears closing pressure")
	main.queue_free()
	await process_frame
	print("SERVICE CLOSING: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
