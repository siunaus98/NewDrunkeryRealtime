extends "res://tools/validate_conveyor_auto_feed.gd"

const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")

func movement(action: StringName, frames: int) -> void:
	for name: StringName in InputMap.get_actions(): Input.action_release(name)
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	Input.action_press(action)
	player.set_physics_process(true)
	for i in range(frames): await physics_frame
	Input.action_release(action)
	player.set_physics_process(false)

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
	var map: Node = main.get_node("PrototypeMap")
	# Fixtures establish the scene only; movement uses real input and live physics.
	for x in [-256, 0, 256]: belt(CENTRE + Vector2(x, 0))
	player.global_position = CENTRE + Vector2(90, 0) - player.collision_shape.position
	player.push_controller.last_playable_position = player.position
	player.conveyor_transport_state.clear()
	var cargo := loose(CENTRE + Vector2(-120, 6), Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT, {"marker": 7})
	cargo.set_physics_process(true)
	await settle()
	var player_before: Vector2 = player.get_sort_origin()
	var cargo_before := cargo.position
	await movement(&"move_left", 8)
	var reverse_distance: float = player_before.x - player.get_sort_origin().x
	var plain_distance: float = player.get_current_move_speed() * 8.0 / 60.0
	check(reverse_distance > 2 and reverse_distance < plain_distance - 5, "Against belt input slows player while still moving upstream")
	check(cargo.position.x > cargo_before.x + 10, "Cargo independently moves downstream before contact")
	# Walk into the moving cargo for long enough to exercise physical pushing.
	await movement(&"move_left", 90)
	check(not player.is_holding_item() and get_nodes_in_group("loose_items").size() == 1, "Counterflow contact never auto-picks, duplicates or destroys cargo")
	check(cargo.item_process_state == Items.PROCESS_STATE_CUT and cargo.item_recipe_signature == "signature" and cargo.item_payload.get("marker") == 7, "Counterflow pushing preserves process and payload")
	check(player.get_sort_origin().distance_to(cargo.get_push_center()) >= player.collision_shape.shape.radius + cargo.collision_radius - 2, "Player cannot pass through cargo on contact")
	check(map.is_point_in_playable_area(cargo.get_push_center(), Vector2.ONE * cargo.collision_radius), "Counterflow cargo remains inside playable map")
	print("COUNTERFLOW: reverse movement over first 8 ticks = ", reverse_distance, " px; unobstructed ground = ", plain_distance, " px")
	cargo.set_physics_process(false)
	clear_runtime()
	# A fixed obstruction behind cargo makes pushing impossible; sideways escape
	# remains available, rather than putting player in an overlap or input lock.
	belt()
	var table := facility("test_table", CENTRE + Vector2(-192, 0), .21)
	player.global_position = CENTRE + Vector2(80, 0) - player.collision_shape.position
	player.push_controller.last_playable_position = player.position
	player.conveyor_transport_state.clear()
	cargo = loose(CENTRE + Vector2(-70, 6), Items.PLATE_ID)
	cargo.set_physics_process(true)
	await settle()
	await movement(&"move_left", 120)
	check(player.get_sort_origin().x > cargo.get_push_center().x + 30, "Blocked cargo keeps reverse-walking player on its near side")
	check(not table.has_item and is_instance_valid(cargo), "Manual contact cannot force cargo through the back of a station")
	var blocked_at: Vector2 = player.get_sort_origin()
	await movement(&"move_up", 35)
	check(player.get_sort_origin().y < blocked_at.y - 90, "Player can step sideways off belt after meeting blocked cargo")
	check(not player.is_holding_item() and get_nodes_in_group("loose_items").size() == 1, "Escape preserves the waiting cargo")
	cargo.set_physics_process(false)
	clear_runtime()
	# Free-space placement works at every belt rotation, without creating a
	# rigid single slot or pushing a blocking player/cargo out of the way.
	for turn in range(4):
		clear_runtime()
		var rotated := belt(CENTRE, turn)
		var forward := Transport.direction(rotated)
		player.global_position = CENTRE + forward.orthogonal() * 96 - player.collision_shape.position
		player.aim_direction = -forward.orthogonal()
		player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID), Items.PROCESS_STATE_CUT)
		await settle()
		var first: Dictionary = rotated._cargo_position(player)
		check(first.has("position"), "Rotated belt exposes usable surface %d" % turn)
		if first.has("position"):
			var occupied := loose(first.position, Items.MEAT_RED_ID)
			await settle()
			var original := occupied.position
			check(rotated.receive_item_from_player(player) and get_nodes_in_group("loose_items").size() == 2, "Rotated loaded belt accepts a second item %d" % turn)
			check(occupied.position == original, "Rotated deposit does not displace cargo %d" % turn)
	clear_runtime()
	# Loaded-belt selection must never bypass unrelated walls.
	var line := belt()
	cargo = loose(CENTRE, Items.VEG_LEAF_ID)
	player.global_position = CENTRE + Vector2(0, -55)
	player.aim_direction = Vector2.DOWN
	await settle()
	var origin: Vector2 = player.get_interaction_origin_world()
	var candidates: Array = [line, cargo]
	check(Focus.select_target(player, candidates, false, origin, Vector2.DOWN, player.interaction_radius, deg_to_rad(player.interaction_angle_degrees / 2)).get("target") == cargo, "Loaded belt yields empty-handed focus to reachable item")
	check(Focus.select_target(player, [line], false, origin, Vector2.DOWN, player.interaction_radius, deg_to_rad(player.interaction_angle_degrees / 2)).is_empty(), "Loaded belt alone is not empty-handed focusable")
	player.pick_up_item(Items.MEAT_RED_ID, Items.get_item_texture(Items.MEAT_RED_ID))
	check(Focus.select_target(player, [line], true, origin, Vector2.DOWN, player.interaction_radius, deg_to_rad(player.interaction_angle_degrees / 2)).get("target") == line, "Held food can still focus a loaded belt")
	player.clear_held_item()
	var wall := StaticBody2D.new()
	wall.collision_layer = 4
	wall.position = CENTRE + Vector2(0, -40)
	var collider := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(160, 8)
	collider.shape = box
	wall.add_child(collider)
	main.add_child(wall)
	await settle()
	check(Focus.select_target(player, candidates, false, origin, Vector2.DOWN, player.interaction_radius, deg_to_rad(player.interaction_angle_degrees / 2)).is_empty(), "Cargo on belt cannot be selected through a wall")
	wall.free()
	clear_runtime()
	main.queue_free()
	await process_frame
	print("CONVEYOR COUNTERFLOW: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
