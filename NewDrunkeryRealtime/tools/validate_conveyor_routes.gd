extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Transport = preload("res://Scripts/Facilities/ConveyorTransport.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var main: Node
var player: Node
var belts: Array[Node2D] = []
var failures: Array[String] = []
var checks := 0
func _initialize() -> void: call_deferred("run")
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
	for frame in range(4):
		await physics_frame
		await process_frame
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
func belt(at: Vector2, turns: int) -> Node2D:
	var node: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	node.position = at
	node.direction_quarter_turn = turns
	main.add_child(node)
	stop(node)
	belts.append(node)
	return node
func clear_belts() -> void:
	for node: Node in belts: node.free()
	belts.clear()
	player.conveyor_transport_state.clear()
func item(at: Vector2) -> Node2D:
	var node: Node2D = load("res://Scenes/Restaurant/loose_item.tscn").instantiate()
	node.position = at
	main.add_child(node)
	node.setup_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	stop(node)
	return node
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
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations"):
		if is_instance_valid(node): node.free()
	player.teleport_to_safe_position(Vector2(3100,1500))
	# Straight joins and both corner directions, rotated through all axes.
	for turns in range(4):
		for corner in [-1,0,1]:
			clear_belts()
			var forward := Vector2.RIGHT.rotated(turns * PI * .5).round()
			var next_direction := Vector2.RIGHT.rotated((turns + corner) * PI * .5).round()
			var start := Vector2(2304,1152)
			var a := belt(start, turns)
			var next_at := start + forward * (256 if corner == 0 else 192) + next_direction * (0 if corner == 0 else 64)
			var b := belt(next_at, posmod(turns + corner,4))
			check(Transport.successor(a,belts) == b, "Connection resolves direction %d corner %d" % [turns,corner])
			var cargo := item(start - forward * 80)
			await settle()
			for frame in range(150): cargo._physics_process(1.0/60)
			check((cargo.global_position-next_at).dot(next_direction) > 100 and (cargo.global_position-next_at).dot(next_direction) < 110, "Item passes seam and waits at outlet %d/%d: %s" % [turns,corner,cargo.global_position])
			check(absf((cargo.global_position-next_at).dot(next_direction.orthogonal())) < 3, "Corner keeps item on centre line %d/%d" % [turns,corner])
			cargo.free()
			player.global_position = start - forward * 80 - player.collision_shape.position
			player.push_controller.last_playable_position = player.global_position
			player.conveyor_transport_state.clear()
			for frame in range(150): player._physics_process(1.0/60)
			check((player.get_sort_origin()-next_at).dot(next_direction) > 125, "Idle player rides through connection %d/%d" % [turns,corner])
	clear_belts()
	var a := belt(Vector2(2048,1152),0)
	var b := belt(Vector2(2304,1152),0)
	var c := belt(Vector2(2560,1152),0)
	var cargo := item(Vector2(1990,1152))
	await settle()
	for frame in range(60): cargo._physics_process(1.0/60)
	check(absf(cargo.position.x - 2220) < 1, "Joined belts preserve 230px/s without double movement")
	cargo.free()
	# Real player movement opposing belt force must remain monotonic at seams
	# and at the final edge, including entering from outside the outlet.
	player.global_position = Vector2(2710,1152) - player.collision_shape.position
	player.push_controller.last_playable_position = player.global_position
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	Input.action_press("move_left")
	var max_backstep := 0.0
	for frame in range(440):
		var before: float = player.position.x
		player._physics_process(1.0/60)
		max_backstep = maxf(max_backstep,player.position.x-before)
	Input.action_release("move_left")
	check(player.position.x < 1920 and max_backstep <= .01, "Reverse walking passes outlet and every seam without jitter")
	# Carrying makes the player slower than the belt. Entering against its
	# outlet may oppose progress, but cannot alternate direction every tick.
	var saved_speed: float = player.move_speed
	player.move_speed = saved_speed * .45
	player.global_position = Vector2(2690,1152) - player.collision_shape.position
	player.push_controller.last_playable_position = player.global_position
	player.conveyor_transport_state.clear()
	Input.action_press("move_left")
	var reversals := 0
	var last_sign := 0
	for frame in range(180):
		var before: float = player.position.x
		player._physics_process(1.0/60)
		var movement: float = player.position.x - before
		var next_sign := signi(roundi(movement * 10000))
		if last_sign != 0 and next_sign != 0 and last_sign != next_sign: reversals += 1
		if next_sign != 0: last_sign = next_sign
	Input.action_release("move_left")
	check(reversals <= 1, "Slow reverse movement settles at outlet without oscillation")
	player.move_speed = saved_speed
	# A blocked outlet never embeds the player or cargo; stepping sideways
	# remains possible after resting against the obstacle for many ticks.
	var table: Node2D = load("res://Scenes/Restaurant/test_table.tscn").instantiate()
	table.position = Vector2(2752,1152)
	table.scale = Vector2.ONE * .21
	main.add_child(table)
	stop(table)
	preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(table)
	player.global_position = Vector2(2560,1152) - player.collision_shape.position
	player.push_controller.last_playable_position = player.global_position
	player.conveyor_transport_state.clear()
	await settle()
	for frame in range(160): player._physics_process(1.0/60)
	var blocked: Vector2 = player.global_position
	check(blocked.x < 2680 and not player.test_move(player.global_transform,Vector2.ZERO), "Player stops outside endpoint facility collision")
	Input.action_press("move_down")
	for frame in range(40): player._physics_process(1.0/60)
	Input.action_release("move_down")
	check(player.position.y > blocked.y + 100, "Player can escape sideways from a blocked outlet")
	player.global_position = Vector2(3100,1500)
	cargo = item(Vector2(2560,1152))
	await settle()
	for frame in range(160): cargo._physics_process(1.0/60)
	check(cargo.is_queued_for_deletion() and table.has_item, "Cargo is inserted into the empty endpoint table without entering collision")
	table.reset_state()
	# Nearby table must win interaction over the floor conveyor underfoot.
	player.clear_held_item()
	player.global_position = Vector2(2660,1152) - player.collision_shape.position
	player.aim_direction = Vector2.RIGHT
	cargo.free()
	await settle()
	player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(), player.aim_direction,player.interaction_radius,player.interaction_angle_degrees,player.floor_interaction_radius)
	check(player.interaction_controller.get_current_interaction_target() == table, "Standing on belt targets facing table instead of floor")
	player._handle_pickup_drop()
	check(table.has_item and not player.is_holding_item(), "J puts ingredient on adjacent table while standing on belt")
	player._handle_pickup_drop()
	check(player.is_holding_item(), "J retrieves ingredient from table while standing on belt")
	await tap(&"pickup_drop")
	check(not player.is_holding_item() and table.has_item, "Real J key places food while on belt")
	await tap(&"pickup_drop")
	check(player.is_holding_item() and not table.has_item, "Real J key retrieves food while on belt")
	player.clear_held_item()
	await tap(&"interact")
	check(player.get_carried_facility_node() == table, "Real K lifts facing table instead of floor belt")
	if player.is_carrying_facility(): player.facility_carry_controller.cancel_carry()
	table.free()
	player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(),player.aim_direction,player.interaction_radius,player.interaction_angle_degrees,player.floor_interaction_radius)
	check(player.interaction_controller.get_current_interaction_target() == c, "Belt remains available as a carry fallback")
	# Run the actual physics scheduler while reversing on connected belts.
	player.global_position = Vector2(2690,1152) - player.collision_shape.position
	player.push_controller.last_playable_position = player.global_position
	player.conveyor_transport_state.clear()
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	Input.action_press("move_left")
	player.set_physics_process(true)
	var initial: Vector2 = player.global_position
	for frame in range(50): await physics_frame
	Input.action_release("move_left")
	player.set_physics_process(false)
	check(player.position.x < initial.x - 70, "Live physics ticks reverse across the outlet without trapping player")
	clear_belts()
	main.free()
	print("CONVEYOR ROUTES: %d checks, %d failures" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
