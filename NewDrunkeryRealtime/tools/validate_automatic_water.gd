extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks := 0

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
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	var manager: Node = main.get_node("OrderManager")
	var player: Node = main.get_node("Player")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.magic_current = 10
	manager.clear_orders()
	manager.add_orders([
		Groups._order("water-a", 1, Items.DISH_CRISP_PLATE_ID, 0),
		Groups._order("water-b", 2, Items.DISH_WHITE_PLATE_ID, 0)
	])
	check(manager.take_order_at_slot(1) and manager.take_order_at_slot(2), "Two ordinary guests accept orders")
	manager.customers["slot:1"].patience_duration = 100.0
	manager.customers["slot:2"].patience_duration = 100.0
	manager.customers["slot:1"].time_remaining = 80.0
	manager.customers["slot:2"].time_remaining = 20.0
	check(manager.get_automatic_water_target() == "slot:2", "Water targets the accepted guest with lowest patience percentage")
	var water: Node2D = load("res://Scripts/Facilities/FacilityCatalog.gd").create(&"water_dispenser")
	main.add_child(water)
	var counter: Node2D = main.get_node("TestServingCounter2")
	water.global_position = counter.get_slot_world_position(0)
	check(water.take_item_to_player(player), "Empty water dispenser interaction launches automatic water")
	check(flow.magic_current == 7 and water.water_delivery_sprite != null, "Automatic delivery costs three mana and creates a visible flight")
	water._process(0.2)
	check(is_equal_approx(float(manager.customers["slot:2"].time_remaining), 60.0) and bool(manager.customers["slot:2"].water_received), "Water restores half the lost patience on arrival")
	var mana_after_delivery: int = flow.magic_current
	check(not water.take_item_to_player(player) and flow.magic_current == mana_after_delivery, "Short cooldown blocks another delivery without spending mana")
	check(not manager.can_offer_water_customer("slot:2"), "Each guest receives water only once")
	manager.add_orders([Groups._order("boss-water", 3, Items.DISH_CRISP_PLATE_ID, 0)])
	manager.take_order_at_slot(3)
	manager.customers["slot:3"]["special_guest"] = true
	check(not manager.can_offer_water_customer("slot:3"), "BOSS guests are excluded from water delivery")
	water._process(12.0)
	manager.clear_orders()
	manager.add_orders([Groups._order("water-replaced", 2, Items.DISH_CRISP_PLATE_ID, 0)])
	manager.take_order_at_slot(2)
	manager.customers["slot:2"].patience_duration = 100.0
	manager.customers["slot:2"].time_remaining = 10.0
	check(water.take_item_to_player(player), "A later customer can receive a new water delivery after cooldown")
	manager.customers["slot:2"]["day_customer_index"] += 1
	water._process(5.0)
	check(is_equal_approx(float(manager.customers["slot:2"].time_remaining), 10.0) and not bool(manager.customers["slot:2"].get("water_received", false)), "In-flight water cannot restore patience to a replacement guest at the same table")
	paused = false
	main.queue_free()
	await process_frame
	print("AUTOMATIC WATER: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
