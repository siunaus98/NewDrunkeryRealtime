extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Transport = preload("res://Scripts/Facilities/ConveyorTransport.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const CENTRE := Vector2(2304, 1152)
var main: Node
var player: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func settle() -> void:
	for i in range(3):
		await physics_frame
		await process_frame

func belt(at: Vector2 = CENTRE, turns: int = 0) -> Node2D:
	# This suite exercises upgraded automatic inputs; baseline belts only transport.
	var state: RefCounted = main.get_node("LevelFlowController").progression_state
	if state.get_stat_purchase_count(&"facility_upgrade_conveyor_auto") == 0:
		state.increment_stat_purchase_count(&"facility_upgrade_conveyor_auto")
	var node: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	node.position = at
	node.direction_quarter_turn = turns
	main.add_child(node)
	stop(node)
	return node

func loose(at: Vector2, id: StringName, state: StringName = Items.PROCESS_STATE_NONE, payload: Dictionary = {}) -> Node2D:
	var node: Node2D = load("res://Scenes/Restaurant/loose_item.tscn").instantiate()
	node.position = at
	main.add_child(node)
	node.setup_item(id, Items.get_item_texture(id), state, "signature", payload)
	stop(node)
	return node

func facility(scene: String, at: Vector2, factor: float) -> Node2D:
	var node: Node2D = load("res://Scenes/Restaurant/%s.tscn" % scene).instantiate()
	node.position = at
	node.scale = Vector2.ONE * factor
	main.add_child(node)
	stop(node)
	Geometry.refresh_footprint(node)
	return node

func simulate(cargo: Node2D, frames: int = 120) -> void:
	for i in range(frames):
		if not is_instance_valid(cargo) or cargo.is_queued_for_deletion(): break
		cargo._physics_process(1.0 / 60.0)

func clear_runtime() -> void:
	player.interaction_controller._set_current_interaction_target(null)
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations") + get_nodes_in_group("loose_items"):
		if is_instance_valid(node): node.free()
	player.clear_held_item()

func tap(action: StringName) -> void:
	for name: StringName in InputMap.get_actions(): Input.action_release(name)
	player.window_input_focused = true
	player.movement_input_direction = Vector2.ZERO
	player.input_gate.blocked_actions.clear()
	player.interaction_input_suppressed_frame = -100
	player.set_process(true)
	await settle()
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	Input.action_press(action)
	await settle()
	Input.action_release(action)
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await settle()
	player.set_process(false)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	main.get_node("LevelFlowController").run_context.state = Context.LevelState.PREPARE_PHASE
	player = main.get_node("Player")
	clear_runtime()
	player.global_position = Vector2(3100, 1600)
	var energy_before: float = player.skill_controller.ultimate_energy

	# Real cargo movement into every side of an empty cooker.
	for turns in range(4):
		clear_runtime()
		var forward := Vector2.RIGHT.rotated(turns * PI / 2).round()
		belt(CENTRE, turns)
		var cooker := facility("cooking_station", CENTRE + forward * 192, .17)
		var cargo := loose(CENTRE - forward * 70, Items.VEG_LEAF_ID)
		await settle()
		simulate(cargo)
		check(cooker.has_item and cooker.item_id == Items.VEG_LEAF_ID, "Raw ingredient enters cooker direction %d" % turns)
		check(cargo.is_queued_for_deletion(), "Accepted cargo removed exactly once direction %d" % turns)
		cargo.free()
		var blocked := loose(CENTRE, Items.MEAT_RED_ID)
		await settle()
		simulate(blocked, 160)
		check(blocked.is_transportable_item() and not blocked.is_queued_for_deletion(), "Occupied cooker keeps cargo direction %d" % turns)
		check((blocked.position - CENTRE).dot(forward) <= 112, "Blocked cargo remains on belt direction %d" % turns)
		cooker._clear_item()
		simulate(blocked)
		check(cooker.has_item and cooker.item_id == Items.MEAT_RED_ID and blocked.is_queued_for_deletion(), "Clearing receiver resumes delivery direction %d" % turns)
	check(player.skill_controller.ultimate_energy == energy_before, "Automatic transporting and inserting grants no action energy")

	clear_runtime()
	belt()
	var assembly := facility("assembly_station", CENTRE + Vector2(320, 0), .52)
	var prepared := loose(CENTRE, Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT, {"process_energy_rewarded": true})
	await settle()
	simulate(prepared)
	check(assembly.stored_items.size() == 1 and prepared.is_queued_for_deletion(), "Prepared food enters assembly")
	if not assembly.stored_items.is_empty():
		check(assembly.stored_items[0].process_state == Items.PROCESS_STATE_CUT and assembly.stored_items[0].recipe_signature == "signature" and assembly.stored_items[0].payload.get("process_energy_rewarded", false), "State, signature and reward marker survive transport")
	prepared.free()
	var raw_assembly := loose(CENTRE, Items.MEAT_RED_ID)
	await settle()
	simulate(raw_assembly)
	check(raw_assembly.is_queued_for_deletion() and assembly.stored_items.size() == 2, "Assembly accepts manually legal raw ingredients too")
	raw_assembly.free()
	assembly.stored_items.clear()
	for i in range(4):
		var cargo := loose(CENTRE, Items.MEAT_RED_ID, Items.PROCESS_STATE_ROAST_MEDIUM)
		await settle()
		simulate(cargo)
		check(cargo.is_queued_for_deletion(), "Fill assembly slot %d" % i)
		cargo.free()
	var excess := loose(CENTRE, Items.MEAT_RED_ID, Items.PROCESS_STATE_ROAST_MEDIUM)
	await settle()
	simulate(excess, 180)
	check(assembly.stored_items.size() == 4 and excess.is_transportable_item(), "Full side bays never consume or overwrite ordinary cargo")
	assembly.stored_items.pop_back()
	simulate(excess)
	check(assembly.stored_items.size() == 4 and excess.is_queued_for_deletion(), "Assembly resumes after freeing one side slot")
	excess.free()
	assembly.stored_items.clear()
	var box := loose(CENTRE, Items.SEASONING_BOX_ID, &"", {"item_id": Items.EGG_ID, "process_state": Items.PROCESS_STATE_GRIND_FINE, "servings": 4})
	await settle()
	simulate(box, 160)
	check(assembly.stored_items.size() == 4 and box.is_queued_for_deletion(), "Seasoning batch splits into exactly four portions without loss")
	box.free()
	assembly.stored_items.clear()
	var near_full_box := loose(CENTRE, Items.SEASONING_BOX_ID, &"", {"item_id": Items.EGG_ID, "process_state": Items.PROCESS_STATE_GRIND_FINE, "servings": 4})
	for i in range(3): assembly.stored_items.append({"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_CUT})
	await settle()
	simulate(near_full_box)
	check(assembly.stored_items.size() == 4 and near_full_box.item_payload.get("servings", 0) == 3, "Partially accepted seasoning preserves remaining portions on belt")
	assembly.stored_items.clear()
	simulate(near_full_box)
	check(assembly.stored_items.size() == 3 and near_full_box.is_queued_for_deletion(), "Remaining seasoning delivers after capacity frees")
	near_full_box.free()
	var plated := loose(CENTRE, Items.PLATE_ID, &"", {"items": [{"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_CUT}]})
	await settle()
	simulate(plated)
	check(plated.is_transportable_item() and assembly.clean_plates == 3, "Plate with contents is not silently stored as an empty plate")
	plated.free()
	var clean := loose(CENTRE, Items.PLATE_ID)
	await settle()
	simulate(clean)
	check(assembly.clean_plates == 4 and clean.is_queued_for_deletion(), "Empty clean plate enters assembly plate storage")
	clear_runtime()

	# Basin and rack are separate cells, including when rotated.
	for turns in range(4):
		clear_runtime()
		var sink := preload("res://Scripts/Kitchen/PlateSink.gd").new()
		sink.position = CENTRE + Vector2(256, 0)
		sink.rotation = turns * PI / 2
		main.add_child(sink)
		stop(sink)
		var sink_cell: Vector2 = sink.to_global(sink.WASH_OFFSET)
		var forward := Vector2.DOWN.rotated(turns * PI / 2).round()
		belt(sink_cell - forward * 192, posmod(turns + 1, 4))
		var dirty := loose(sink_cell - forward * 250, Items.DIRTY_PLATE_ID)
		await settle()
		simulate(dirty)
		check(sink.dirty_plates == 1 and dirty.is_queued_for_deletion(), "Dirty plate enters correct basin cell rotation %d" % turns)
	clear_runtime()
	var rack_sink := preload("res://Scripts/Kitchen/PlateSink.gd").new()
	rack_sink.position = CENTRE + Vector2(256, 0)
	main.add_child(rack_sink)
	stop(rack_sink)
	belt()
	var clean_rack := loose(CENTRE, Items.PLATE_ID)
	await settle()
	simulate(clean_rack)
	check(rack_sink.clean_plates == 1 and clean_rack.is_queued_for_deletion(), "Clean plate enters clean rack cell")
	clean_rack.free()
	var wrong_rack := loose(CENTRE, Items.DIRTY_PLATE_ID)
	await settle()
	simulate(wrong_rack)
	check(wrong_rack.is_transportable_item() and rack_sink.dirty_plates == 0, "Dirty plate cannot jump rack cell into basin")

	clear_runtime()
	belt()
	var cabinet := facility("ingredient_storage_cabinet", CENTRE + Vector2(192, 0), 1)
	cabinet.stored_item_id = Items.VEG_LEAF_ID
	var before: int = cabinet.storage_manager.get_stock(Items.VEG_LEAF_ID)
	var cargo := loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo)
	check(cabinet.storage_manager.get_stock(Items.VEG_LEAF_ID) == before + 1 and cargo.is_queued_for_deletion(), "Matching raw ingredient returns to storage")
	cargo.free()
	for data: Dictionary in [{"id": Items.MEAT_RED_ID, "state": &""}, {"id": Items.VEG_LEAF_ID, "state": Items.PROCESS_STATE_CUT}]:
		cargo = loose(CENTRE, data.id, data.state)
		await settle()
		simulate(cargo)
		check(cargo.is_transportable_item() and cabinet.storage_manager.get_stock(Items.VEG_LEAF_ID) == before + 1, "Wrong type or processed ingredient cannot enter raw storage")
		cargo.free()
	clear_runtime()

	# A gap and a facility to the side must never capture the cargo.
	belt()
	var side := facility("cooking_station", CENTRE + Vector2(0, 128), .17)
	var gap := facility("cooking_station", CENTRE + Vector2(320, 0), .17)
	cargo = loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo, 180)
	check(not side.has_item and not gap.has_item and cargo.is_transportable_item(), "No sideways transfer or jumping an empty cell")
	check(cargo.position.x <= CENTRE.x + 107 and cargo.position.x >= CENTRE.x + 100, "Unconnected outlet keeps cargo on belt")
	clear_runtime()

	# Corner connection into a receiver, using the real movement path.
	belt(CENTRE)
	belt(CENTRE + Vector2(192, 64), 1)
	var endpoint := facility("cooking_station", CENTRE + Vector2(192, 256), .17)
	cargo = loose(CENTRE - Vector2(80, 0), Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo, 180)
	check(endpoint.has_item and cargo.is_queued_for_deletion(), "Corner chain delivers to terminal cooker")
	clear_runtime()

	# Stacking storage accepts identical processing, preserving its cap.
	belt()
	var stack := preload("res://Scripts/Facilities/StackFacility.gd").new()
	stack.configure(&"stack_table", "Stack")
	stack.position = CENTRE + Vector2(192, 0)
	main.add_child(stack)
	stop(stack)
	for i in range(5):
		cargo = loose(CENTRE, Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
		await settle()
		simulate(cargo)
		check(cargo.is_queued_for_deletion() and stack.count == i + 1, "Stack receives matching processed item %d" % i)
		cargo.free()
	cargo = loose(CENTRE, Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
	await settle()
	simulate(cargo)
	check(stack.count == 5 and cargo.is_transportable_item(), "Full stack leaves excess cargo on belt")
	clear_runtime()

	# Moved, carried, hidden and disabled receivers cannot consume cargo.
	belt()
	var moved := facility("cooking_station", CENTRE + Vector2(192, 0), .17)
	cargo = loose(CENTRE, Items.VEG_LEAF_ID)
	moved.set_meta("facility_carrier", weakref(player))
	await settle()
	simulate(cargo)
	check(not moved.has_item and cargo.is_transportable_item(), "Carried receiver cannot accept cargo")
	moved.remove_meta("facility_carrier")
	moved.hide()
	simulate(cargo)
	check(not moved.has_item and cargo.is_transportable_item(), "Hidden receiver cannot accept cargo")
	moved.show()
	moved.position.y += 256
	Geometry.refresh_footprint(moved)
	await settle()
	simulate(cargo)
	check(not moved.has_item and cargo.is_transportable_item(), "Moved receiver is no longer targeted at old position")
	moved.position.y -= 256
	Geometry.refresh_footprint(moved)
	var shutdown := preload("res://Scripts/Facilities/FacilityWorkPause.gd").new()
	shutdown.name = "FacilityWorkPause"
	shutdown.deep = true
	moved.add_child(shutdown)
	stop(shutdown)
	await settle()
	simulate(cargo)
	check(not moved.has_item and cargo.is_transportable_item(), "Shutdown receiver cannot accept cargo")
	shutdown.free()
	simulate(cargo)
	check(moved.has_item and cargo.is_queued_for_deletion(), "Repairing receiver resumes automatic insertion")
	clear_runtime()

	# Multiple incoming items must queue rather than overwrite occupied stations.
	belt()
	var queue_table := facility("test_table", CENTRE + Vector2(192, 0), .21)
	var queue: Array[Node2D] = []
	for distance in [72, 16, -40]: queue.append(loose(CENTRE + Vector2(distance, 0), Items.VEG_LEAF_ID))
	await settle()
	for i in range(100):
		for box_item: Node2D in queue: simulate(box_item, 1)
	var accepted_count := 0
	for box_item: Node2D in queue:
		if box_item.is_queued_for_deletion(): accepted_count += 1
	check(queue_table.has_item and accepted_count == 1, "Queue inserts only one item into occupied table")
	for box_item: Node2D in queue:
		if not box_item.is_queued_for_deletion(): check(box_item.position.x < CENTRE.x + 128, "Queued item stays outside receiver")
	for box_item: Node2D in queue:
		if box_item.is_queued_for_deletion(): box_item.free()
	for serving in range(2):
		queue_table.reset_state()
		for i in range(100):
			for box_item: Node2D in queue:
				if is_instance_valid(box_item): simulate(box_item, 1)
		check(queue_table.has_item, "Queue resumes one item at a time %d" % serving)
		for box_item: Node2D in queue:
			if is_instance_valid(box_item) and box_item.is_queued_for_deletion(): box_item.free()
	clear_runtime()

	# An automatic roast survives deletion of its incoming carrier.
	belt()
	var oven := facility("bake_cooker", CENTRE + Vector2(192, 0), .17)
	cargo = loose(CENTRE, Items.MEAT_RED_ID)
	await settle()
	simulate(cargo)
	check(oven.has_item and oven.last_processing_player == null, "Autonomous cooker does not retain freed carrier as a player")
	cargo.free()
	oven._process(oven.auto_process_duration + .1)
	check(oven.has_item and not Items.is_raw_state(oven.item_process_state), "Oven processes automatic input after carrier is freed")
	clear_runtime()

	# J can put down and retrieve a prepared ingredient; ground drop stays forbidden.
	var line := belt()
	player.global_position = CENTRE + Vector2(0, -100) - player.collision_shape.position
	player.aim_direction = Vector2.DOWN
	player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID), Items.PROCESS_STATE_CUT, "preserved", {"process_energy_rewarded": true})
	await settle()
	player.interaction_controller._set_current_interaction_target(line)
	player._handle_pickup_drop()
	check(not player.is_holding_item(), "J places prepared ingredient on belt")
	var dropped: Node = get_nodes_in_group("loose_items").back() if not get_nodes_in_group("loose_items").is_empty() else null
	if dropped != null:
		stop(dropped)
		check(dropped.item_process_state == Items.PROCESS_STATE_CUT and dropped.item_recipe_signature == "preserved", "Manual belt placement keeps item metadata")
		player.interaction_controller._set_current_interaction_target(dropped)
		player._handle_pickup_drop()
		check(player.is_holding_item() and player.get_held_item_process_state() == Items.PROCESS_STATE_CUT, "J retrieves prepared ingredient from belt")
	player.interaction_controller._set_current_interaction_target(null)
	player._handle_pickup_drop()
	check(player.is_holding_item(), "Prepared ingredient still cannot be dropped on bare floor")
	await settle()
	# Occupancy is local to cargo, not a one-item limit for the whole belt.
	var placement: Dictionary = line._cargo_position(player)
	check(placement.has("position"), "Held item can target an empty belt")
	var obstacle: Node2D = loose(placement.position, Items.MEAT_RED_ID)
	await settle()
	var obstacle_at := obstacle.global_position
	var alternative: Dictionary = line._cargo_position(player)
	check(alternative.has("position") and alternative.position.distance_to(obstacle_at) >= 44.0, "Occupied point finds another free position on the same belt")
	var count_before := get_nodes_in_group("loose_items").size()
	player.interaction_controller._set_current_interaction_target(line)
	player._handle_pickup_drop()
	check(not player.is_holding_item() and get_nodes_in_group("loose_items").size() == count_before + 1, "Manual deposit permits multiple cargo on one belt")
	check(obstacle.global_position == obstacle_at, "Manual deposit does not shove old cargo to make space")
	for item: Node in get_nodes_in_group("loose_items"): item.free()
	player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID), Items.PROCESS_STATE_CUT, "preserved", {"process_energy_rewarded": true})
	# Fill both sides and the full length, not just a nominal drop slot.
	var belt_rect: Rect2 = Transport.rect(line).grow(-24.0)
	for y in range(int(belt_rect.position.y), int(belt_rect.end.y) + 1, 32):
		for x in range(int(belt_rect.position.x), int(belt_rect.end.x) + 1, 32):
			loose(Vector2(x, y), Items.MEAT_RED_ID)
	await settle()
	count_before = get_nodes_in_group("loose_items").size()
	check(not line.can_receive_item(player), "Truly full belt has no drop prompt")
	player.interaction_controller._set_current_interaction_target(line)
	player._handle_pickup_drop()
	check(player.is_holding_item() and get_nodes_in_group("loose_items").size() == count_before, "Full belt retains held food without creating cargo")
	for item: Node in get_nodes_in_group("loose_items"): item.free()
	await settle()
	await tap(&"pickup_drop")
	check(not player.is_holding_item(), "Real J key places prepared ingredient on belt")
	var retrieved_item: Node2D = null
	for candidate: Node2D in get_nodes_in_group("loose_items"):
		if not candidate.is_queued_for_deletion():
			stop(candidate)
			retrieved_item = candidate
	check(is_instance_valid(retrieved_item), "Real J placement creates a retrievable item")
	if is_instance_valid(retrieved_item):
		# Stand within the existing range, measured from the interaction origin.
		player.global_position = retrieved_item.global_position + Vector2(0, -55)
		player.aim_direction = Vector2.DOWN
		player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(), Vector2.DOWN, player.interaction_radius, player.interaction_angle_degrees, player.floor_interaction_radius)
		check(player.interaction_controller.get_current_interaction_target() == retrieved_item, "Empty hands focus cargo instead of its loaded belt")
		await tap(&"pickup_drop")
		check(player.is_holding_item() and player.get_held_item_process_state() == Items.PROCESS_STATE_CUT and player.get_held_item_recipe_signature() == "preserved", "Real J key retrieves belt cargo with metadata intact")

	clear_runtime()
	player.global_position = Vector2(3100, 1600)
	belt()
	var live_cooker := facility("cooking_station", CENTRE + Vector2(192, 0), .17)
	var live_item := loose(CENTRE + Vector2(50, 0), Items.VEG_LEAF_ID)
	live_item.set_physics_process(true)
	for i in range(50): await physics_frame
	check(live_cooker.has_item and not is_instance_valid(live_item), "Live physics scheduler moves, delivers and frees cargo")
	clear_runtime()
	main.free()
	print("CONVEYOR AUTO FEED: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
