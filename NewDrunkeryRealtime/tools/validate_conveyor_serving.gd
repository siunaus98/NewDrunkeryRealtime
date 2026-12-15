extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Cargo = preload("res://Scripts/Facilities/FacilityItems.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var flow: Node
var manager: Node
var player: Node
var results: Array[Dictionary] = []
var fixture_nodes: Array[Node] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error(text)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop(child)

func settle() -> void:
	for frame in range(3):
		await physics_frame
		await process_frame

func clear() -> void:
	player.interaction_controller._set_current_interaction_target(null)
	for node: Node in fixture_nodes:
		if is_instance_valid(node): node.free()
	fixture_nodes.clear()
	manager.clear_orders()
	player.clear_held_item()
	results.clear()
	flow.run_context.service_closing = false
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 100
	paused = false

func make_belt(at: Vector2, forward: Vector2) -> Node2D:
	var belt: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	belt.position = at
	belt.direction_quarter_turn = (roundi(forward.angle() / (PI * 0.5)) + 4) % 4
	main.add_child(belt)
	fixture_nodes.append(belt)
	stop(belt)
	return belt

func dish(at: Vector2, id: StringName, signature: String = "", uses_plate: bool = true) -> Node2D:
	var payload := {"uses_plate": uses_plate, "serving_player_id": player.get_instance_id()}
	var node := Cargo.drop(main, at, {"item_id": id, "recipe_signature": signature, "payload": payload})
	fixture_nodes.append(node)
	stop(node)
	return node

func simulate(node: Node, ticks: int = 100) -> void:
	for frame in range(ticks):
		if not is_instance_valid(node) or node.is_queued_for_deletion(): break
		node._physics_process(1.0 / 60.0)

func order(slot: int, id: StringName = Items.DISH_CRISP_PLATE_ID) -> Dictionary:
	manager.add_orders([Groups._order("belt_%d_%d" % [slot, checks], slot, id, 200)])
	return manager.get_waiting_order_for_slot(slot)

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	player = main.get_node("Player")
	flow.progression_state.increment_stat_purchase_count(&"facility_upgrade_conveyor_auto")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.progression_state.day_index = 0
	flow._refresh_order_groups_for_current_day()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	manager.order_completed.connect(func(data: Dictionary) -> void: results.append(data))
	# Use the left/centre/right tables in the actual lower serving row;
	# remove unrelated movable fixtures from the belt approach.
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations"):
		if is_instance_valid(node): node.free()
	player.position = Vector2(2400, 1450)
	for name: String in ["TestServingCounter", "TestServingCounter2", "TestServingCounter3", "TestServingCounter4", "TestServingCounter5", "TestServingCounter6", "TestServingCounter7"]:
		clear()
		var counter: Node2D = main.get_node(name)
		counter.show()
		var slot: int = counter.slot_number_offset + 1
		var forward := counter.global_transform.y.normalized()
		var rect: Rect2 = counter.get_conveyor_input_rect_global()
		var edge: Vector2 = rect.get_center() - forward * (rect.size.x if forward.x != 0 else rect.size.y) * 0.5
		var belt := make_belt(edge - forward * 192, forward)
		var pending := order(slot)
		var signature := Items.get_recipe_signature(pending.recipe_items)
		var food := dish(belt.position, Items.DISH_CRISP_PLATE_ID, signature)
		await settle()
		simulate(food)
		check(not food.is_queued_for_deletion() and not results.size(), "A full-cell gap cannot serve remotely: " + name)
		belt.position += forward * 64
		food.position = belt.position
		await settle()
		simulate(food)
		check(not food.is_queued_for_deletion() and manager.has_waiting_order_for_slot(slot), "Conveyor never accepts orders for player: " + name)
		manager.take_order_at_slot(slot)
		counter.focused_slot_index = -1
		paused = true
		check(not counter.receive_conveyor_item(food, edge + forward * 2), "Pause prevents automatic serving")
		paused = false
		simulate(food)
		check(food.is_queued_for_deletion() and results.size() == 1, "Terminal belt serves only its actual table: " + name)
		check(manager.get_table_dirty_plates(slot) == 1 and not manager.is_slot_available(slot), "Dirty plate reserves completed table: " + name)
		check(counter.get_node_or_null("DirtyPlateLayer/DirtyPlates_%d" % slot) != null, "Table renders dirty plate and count: " + name)
		check(results.size() == 1 and results[0].get("serving_player_id", 0) == player.get_instance_id(), "Serving actor attribution survives automatic delivery")
		if OS.get_cmdline_user_args().has("--capture") and slot == 3 and DisplayServer.get_name() != "headless":
			flow.overlay_controller.set_transition_visible(false)
			flow.overlay_controller.set_overlay_visible(false)
			flow.overlay_controller.hide_toast()
			player.position = Vector2(1728, 1600)
			main.get_node("Camera2D").position = player.position
			await settle()
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work/conveyor_serving"))
			root.get_texture().get_image().save_png("res://_artifact_work/conveyor_serving/dirty_table.png")
		if is_instance_valid(food): simulate(food)
		check(results.size() == 1, "Automatic serving cannot double-pay")
		# Collect through the same J path used by normal player interaction.
		player.interaction_controller._set_current_interaction_target(counter, {"slot_index": 0})
		player.interaction_controller.handle_pickup_drop(Vector2.DOWN)
		check(player.get_held_item_id() == Items.DIRTY_PLATE_ID and manager.is_slot_available(slot), "J collects plates and releases exactly that table")
	# Multiple plated courses and dessert can leave several plates while the
	# same guest remains seated; stack them in one trip, then wash separately.
	clear()
	var counter: Node = main.get_node("TestServingCounter3")
	counter.show()
	var slot := 3
	var elite: Array[Dictionary] = []
	for index in range(2):
		var entry := Groups._order("elite_belt_%d" % index, slot, Items.DISH_CRISP_PLATE_ID, 200)
		entry["elite_customer"] = true
		entry["customer_order_index"] = index
		entry["customer_order_total"] = 2
		elite.append(entry)
	manager.add_orders(elite)
	manager.take_order_at_slot(slot)
	var input_at: Vector2 = counter.global_position + Vector2(0, -62)
	var plate := dish(input_at, Items.DISH_CRISP_PLATE_ID, Items.get_recipe_signature(manager.get_active_order_for_slot(slot).recipe_items))
	plate.item_payload["uses_plate"] = false
	check(not counter.receive_conveyor_item(plate, input_at), "Automatic serving requires a plate for plated food")
	plate.item_payload["uses_plate"] = true
	check(counter.receive_conveyor_item(plate, input_at) and manager.customers.has("slot:3") and manager.get_table_dirty_plates(slot) == 1, "First elite course leaves dirty plate without blocking later courses")
	var dessert_id := Items.DISH_QINGMEI_SWEET_BOWL_ID
	var dessert := dish(input_at, dessert_id, Items.get_recipe_signature(Items.get_recipe_for_dish(dessert_id)))
	check(counter.receive_conveyor_item(dessert, input_at) and manager.get_table_dirty_plates(slot) == 2, "Directed conveyor may serve dessert to intended guest")
	var water := dish(input_at, &"ice_water", "", false)
	check(counter.receive_conveyor_item(water, input_at) and manager.get_table_dirty_plates(slot) == 2, "Ice water serves without producing a plate")
	var final_course := dish(input_at, Items.DISH_CRISP_PLATE_ID, Items.get_recipe_signature(manager.get_active_order_for_slot(slot).recipe_items))
	check(counter.receive_conveyor_item(final_course, input_at) and manager.get_table_dirty_plates(slot) == 3 and not manager.customers.has("slot:3"), "Final elite course leaves table occupied by dirty plates")
	flow.progression_state.day_index = 0
	# Reserve the other slots too. Flyer/natural seating must both honor plates.
	manager.add_table_dirty_plate(1)
	manager.add_table_dirty_plate(2)
	check(flow._get_flyer_slot() == -1, "Dirty empty tables count as occupied for arrivals")
	check(flow.summon_flyer_customer() and not flow.customer_traffic.waiting_guests.is_empty() and manager.customers.is_empty(), "Flyer visitor queues instead of seating at dirty tables")
	manager.add_orders([Groups._order("blocked", slot, Items.DISH_CRISP_PLATE_ID, 200)])
	check(manager.customers.is_empty(), "Direct seating also refuses dirty tables")
	player.pick_up_item(Items.DIRTY_PLATE_ID, Items.get_item_texture(Items.DIRTY_PLATE_ID), &"", "", {"dirty_plate_count": 2})
	player.interaction_controller._set_current_interaction_target(counter, {"slot_index": 0})
	player.interaction_controller.handle_pickup_drop(Vector2.DOWN)
	check(player.get_held_item_payload().get("dirty_plate_count", 0) == 5 and manager.is_slot_available(slot), "Holding dirty plates allows collecting and stacking whole table")
	flow.customer_arrivals.remaining = 1000
	flow._tick_customer_arrivals(0)
	check(manager.customers.has("slot:3"), "Clearing plates admits an already waiting visitor")
	var sink: Node = load("res://Scripts/Kitchen/PlateSink.gd").new()
	main.add_child(sink)
	fixture_nodes.append(sink)
	check(sink.receive_item_from_player(player) and sink.dirty_plates == 5 and not player.is_holding_item(), "Sink accepts the entire stack without losing plates")
	player.global_position = sink.global_position + sink.WASH_OFFSET
	for index in range(5):
		await process_frame
		sink.process_hold_interaction(player, 5)
	check(sink.clean_plates == 5 and sink.dirty_plates == 0, "Each stacked plate still requires and yields its own wash")
	clear()
	# A wrong dish for the addressed table never searches another table.
	var one := order(3, Items.DRINK_GOLD_ALE_ID)
	manager.take_order_at_slot(3)
	var other := order(2)
	manager.take_order_at_slot(2)
	var wrong := dish(input_at, Items.DISH_CRISP_PLATE_ID, Items.get_recipe_signature(other.recipe_items))
	check(not counter.receive_conveyor_item(wrong, input_at) and wrong.is_holding_item() and results.is_empty(), "Wrong dish waits; another table is never used as fallback")
	var drink := dish(input_at, Items.DRINK_GOLD_ALE_ID, "", false)
	check(counter.receive_conveyor_item(drink, input_at) and manager.get_table_dirty_plates(3) == 0 and manager.is_slot_available(3), "Drinks release the table immediately without dirty plates")
	clear()
	# Manual serving retains direct dirty plate return; stacking works on loose
	# ground items as well as table collection.
	var manual := order(3)
	manager.take_order_at_slot(3)
	player.pick_up_item(Items.DISH_CRISP_PLATE_ID, Items.get_item_texture(Items.DISH_CRISP_PLATE_ID), &"", Items.get_recipe_signature(manual.recipe_items), {"uses_plate": true})
	counter.focused_slot_index = 0
	check(counter.receive_item_from_player(player) and player.get_held_item_id() == Items.DIRTY_PLATE_ID and manager.get_table_dirty_plates(3) == 0, "Manual serving still returns plate directly to player")
	var dropped := Cargo.drop(main, player.position, {"item_id": Items.DIRTY_PLATE_ID, "payload": {"dirty_plate_count": 3}})
	fixture_nodes.append(dropped)
	player.interaction_controller._set_current_interaction_target(dropped)
	player.interaction_controller.handle_pickup_drop(Vector2.RIGHT)
	check(player.get_held_item_payload().get("dirty_plate_count", 0) == 4 and dropped.is_queued_for_deletion(), "J stacks dirty plates picked up from ground")
	clear()
	var roasted_dish := Items.DISH_GOLDEN_FLATBREAD_ID
	var mature := order(3, roasted_dish)
	manager.take_order_at_slot(3)
	var recipe: Array = mature.recipe_items.duplicate(true)
	for ingredient: Dictionary in recipe:
		if Items.get_process_family(StringName(ingredient.process_state)) == &"roast":
			ingredient.process_state = Items.PROCESS_STATE_ROAST_WELL if StringName(ingredient.process_state) != Items.PROCESS_STATE_ROAST_WELL else Items.PROCESS_STATE_ROAST_RARE
			ingredient.erase("accepted_process_states")
	var imperfect := dish(input_at, roasted_dish, Items.get_recipe_signature(recipe))
	var base_reward: int = mature.gold_reward
	check(counter.receive_conveyor_item(imperfect, input_at), "Automatic serving accepts correct food with different maturity")
	check(not results.is_empty() and results.back().get("quality_multiplier", 1.0) == 0.75 and results.back().gold_reward == roundi(base_reward * 0.75), "Maturity mismatch retains the normal seventy-five-percent reward")
	clear()
	# Real second player: machine transfers preserve delivery ownership, and a
	# later player's physical deposit replaces it without affecting teammates.
	var second: Node = player.duplicate()
	second.name = "ServingPlayerTwo"
	main.add_child(second)
	stop(second)
	fixture_nodes.append(second)
	second.global_position = Vector2(2800, 1450)
	player.set_small_skill_variant(&"working_rush")
	second.set_small_skill_variant(&"working_rush")
	player.skill_controller.small.cooldown_remaining = 10
	second.skill_controller.small.cooldown_remaining = 10
	var blessing_id := preload("res://Scripts/Progression/BlessingDefs.gd").get_id_by_title("满足笑容")
	player.blessing_controller.apply_blessing(blessing_id)
	second.blessing_controller.apply_blessing(blessing_id)
	player.blessing_controller.timers.clear()
	second.blessing_controller.timers.clear()
	var assigned := order(3)
	manager.take_order_at_slot(3)
	second.pick_up_item(Items.DISH_CRISP_PLATE_ID, Items.get_item_texture(Items.DISH_CRISP_PLATE_ID), &"", Items.get_recipe_signature(assigned.recipe_items), {"uses_plate": true, "serving_player_id": player.get_instance_id()})
	var source := Cargo.held(second)
	check(source.payload.serving_player_id == second.get_instance_id(), "Last player deposit replaces old delivery owner")
	var transport := Cargo.drop(main, input_at, source)
	fixture_nodes.append(transport)
	stop(transport)
	check(transport.get_held_item_payload().serving_player_id == second.get_instance_id(), "Machine transfer preserves delivery owner")
	check(counter.receive_conveyor_item(transport, input_at), "Second player's cargo serves successfully")
	check(second.skill_controller.small.cooldown_remaining == 0 and player.skill_controller.small.cooldown_remaining == 10, "Only attributed player receives serve-triggered cooldown reset")
	check(second.blessing_controller.timers.get("serve_move", 0) > 0 and player.blessing_controller.timers.get("serve_move", 0) == 0, "Only attributed player receives personal serving blessing")
	clear()
	# Boss sequence is not special-cased: only its current accepted course may
	# travel into that table; dirty plates accumulate through the same visit.
	var boss_counter: Node = main.get_node("TestServingCounter")
	manager.add_orders(Groups.get_boss_special_orders(&"scarab"))
	manager.take_order_at_slot(1)
	var boss_input: Vector2 = boss_counter.position + Vector2(62, 0)
	var future: Dictionary = Groups.get_boss_special_orders(&"scarab").back()
	var premature := dish(boss_input, future.dish_item_id, Items.get_recipe_signature(future.recipe_items))
	check(not boss_counter.receive_conveyor_item(premature, boss_input), "A future Boss course waits for its turn")
	for course: int in range(3):
		var current: Dictionary = manager.get_active_order_for_slot(1)
		var meal := dish(boss_input, current.dish_item_id, Items.get_recipe_signature(current.recipe_items), not Items.is_drink(current.dish_item_id))
		check(boss_counter.receive_conveyor_item(meal, boss_input), "Conveyor serves accepted Boss course %d" % course)
	check(not manager.special_guest_active and manager.get_table_dirty_plates(1) == 2 and not manager.is_slot_available(1), "Boss leaves its plated courses occupying the table")
	# Closing depends on guests, not washing; dirty tables alone do not force an
	# extra task after the last guest has left.
	flow.run_context.selected_order_group.erase("boss_special_guest")
	flow.day_time_remaining = 0
	flow._process(0)
	check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "Dirty plates alone do not prevent closing after guests leave")
	manager.clear_orders()
	check(manager.table_dirty_plates.is_empty(), "Day reset clears table occupancy from dirty plates")
	main.queue_free()
	await process_frame
	print("CONVEYOR SERVING: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
