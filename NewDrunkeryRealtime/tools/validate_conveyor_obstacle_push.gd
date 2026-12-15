extends "res://tools/validate_conveyor_auto_feed.gd"

func wall(at: Vector2, forward: Vector2, across: bool) -> StaticBody2D:
	var node := StaticBody2D.new()
	node.collision_layer = 16
	node.collision_mask = 0
	node.position = at
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(8, 160) if absf(forward.x) > .5 else Vector2(160, 8)
	if not across: box.size = Vector2(box.size.y, box.size.x)
	shape.shape = box
	node.add_child(shape)
	main.add_child(node)
	return node

func at_center(at: Vector2) -> Node2D:
	return loose(at + Vector2(0, 6), Items.PLATE_ID, &"", {"marker": 17})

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
	player.position = Vector2(3100, 1600)
	# Direct physics displacement isolates contact rules; fixtures never move
	# cargo on behalf of the production conveyor implementation.
	for turn in range(4):
		for sign_side in [-1, 1]:
			for blocked in range(4):
				clear_runtime()
				var line := belt(CENTRE, turn)
				var forward := Transport.direction(line)
				var side: Vector2 = forward.orthogonal() * sign_side
				var source := at_center(CENTRE + side * 31 - forward * 12)
				source.conveyor_transport_state["belt"] = weakref(line)
				var cargo := at_center(CENTRE + side * 70)
				var start: Vector2 = cargo.get_push_center()
				var walls: Array[Node] = []
				if blocked & 1: walls.append(wall(start + forward * 24.2, forward, true))
				if blocked & 2: walls.append(wall(start + side * 24.2, forward, false))
				await settle()
				# Several substeps reach real contact from a .9px initial gap.
				for i in range(3): source.apply_conveyor_motion(forward * 3.0)
				var moved: Vector2 = cargo.get_push_center() - start
				var label := "rotation %d side %d blocked %d" % [turn, sign_side, blocked]
				if blocked == 0:
					check(moved.dot(forward) > 1 and moved.dot(side) > 1, "Contact pushes diagonally outward: " + label)
				elif blocked == 1:
					check(absf(moved.dot(forward)) < .1 and moved.dot(side) > 1, "Blocked forward falls back to side: " + label)
				elif blocked == 2:
					check(moved.dot(forward) > 1 and absf(moved.dot(side)) < .1, "Blocked side falls back to forward: " + label)
				else:
					check(moved.length() < .1, "Both blocked stops cargo: " + label)
				check(cargo.velocity.length() < .01 and cargo.item_payload.get("marker") == 17, "No launch velocity or payload loss: " + label)
				for node: Node in walls: node.free()
				if blocked == 1 or blocked == 2:
					await settle()
					# Re-establish a real contact after the side escape. A ground
					# item that has separated must not keep receiving belt force.
					source.position += cargo.get_push_center() - source.get_push_center() - side * 39 - forward * 8
					var before: Vector2 = cargo.get_push_center()
					for i in range(3): source.apply_conveyor_motion(forward * 3.0)
					var resumed: Vector2 = cargo.get_push_center() - before
					check(resumed.dot(forward) > .1 and resumed.dot(side) > .1, "Removing obstruction restores diagonal movement: " + label)
	# No contact means no conveyor force on a nearby ground item.
	clear_runtime()
	var line := belt()
	var source := at_center(CENTRE + Vector2(0, 50))
	source.conveyor_transport_state["belt"] = weakref(line)
	var cargo := at_center(CENTRE + Vector2(55, 85))
	var start: Vector2 = cargo.position
	source.apply_conveyor_motion(Vector2(3, 0))
	check(cargo.position == start, "No pushing before physical contact")
	clear_runtime()
	line = belt()
	source = at_center(CENTRE)
	source.conveyor_transport_state["belt"] = weakref(line)
	cargo = at_center(CENTRE + Vector2(41, 0))
	start = cargo.position
	await settle()
	for i in range(50): source.apply_conveyor_motion(Vector2(3, 0))
	check(cargo.position == start, "Normal centreline queue is never ejected or propelled by conveyor cargo")
	clear_runtime()
	line = belt()
	source = at_center(CENTRE + Vector2(0, 31))
	source.conveyor_transport_state["belt"] = weakref(line)
	cargo = at_center(CENTRE + Vector2(12, 70))
	start = cargo.get_push_center()
	player.position = start + Vector2(0, 20 + player.collision_shape.shape.radius + .2) - player.collision_shape.position
	var player_start: Vector2 = player.position
	await settle()
	for i in range(3): source.apply_conveyor_motion(Vector2(3, 0))
	var beside_player: Vector2 = cargo.get_push_center() - start
	check(beside_player.x > 1 and absf(beside_player.y) < .1, "Side-blocking player makes obstacle advance without passing through player")
	check(player.position == player_start, "Automatic clearance never moves player")
	player.position = Vector2(3100, 1600)
	clear_runtime()
	# Objects already on another belt are transport cargo, not ground clutter.
	line = belt()
	belt(CENTRE + Vector2(0, 128), 1)
	source = at_center(CENTRE + Vector2(0, 31))
	source.conveyor_transport_state["belt"] = weakref(line)
	cargo = at_center(CENTRE + Vector2(12, 70))
	start = cargo.position
	await settle()
	for i in range(10): source.apply_conveyor_motion(Vector2(3, 0))
	check(cargo.position == start, "Cargo on adjacent perpendicular belt is never ejected")
	clear_runtime()
	line = belt()
	source = at_center(CENTRE + Vector2(0, 31))
	source.conveyor_transport_state["belt"] = weakref(line)
	cargo = at_center(CENTRE + Vector2(12, 70))
	start = cargo.position
	var divider := wall(CENTRE + Vector2(0, 51), Vector2.RIGHT, false)
	# A thin obstacle between tangent circles must block transmission of
	# conveyor force, even though the items' sweep radii nearly touch.
	divider.get_child(0).shape.size = Vector2(160, .2)
	await settle()
	for i in range(10): source.apply_conveyor_motion(Vector2(3, 0))
	check(cargo.position == start, "Conveyor cannot clear a ground item through an intervening wall")
	divider.free()
	clear_runtime()
	# Actual map edges must participate in the same directional fallback.
	var map: Node = main.get_node("PrototypeMap")
	for outward: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var bounds: Rect2 = map.get_kitchen_zone_bounds() if outward == Vector2.DOWN else map.get_region_bounds(&"top")
		var edge: Vector2 = bounds.get_center() + outward * (bounds.size * .5 - Vector2.ONE * 20.2)
		cargo = at_center(edge)
		await settle()
		var tangent := outward.orthogonal()
		check(not cargo.apply_conveyor_obstacle_motion((outward + tangent).normalized() * 3), "Diagonal into map edge is rejected atomically: %s" % outward)
		check(not cargo.apply_conveyor_obstacle_motion(outward * 3), "Outward fallback cannot leave map: %s" % outward)
		check(cargo.apply_conveyor_obstacle_motion(tangent * 3), "Along-edge fallback remains possible: %s" % outward)
		check(map.is_point_in_playable_area(cargo.get_push_center(), Vector2.ONE * cargo.collision_radius), "Obstacle clearance stays inside map: %s" % outward)
		cargo.free()
	# Live scheduler: both plates run their real update and collision paths.
	clear_runtime()
	line = belt()
	source = at_center(CENTRE + Vector2(0, 50))
	cargo = at_center(CENTRE + Vector2(38, 65))
	start = cargo.position
	source.set_physics_process(true)
	cargo.set_physics_process(true)
	for i in range(90): await physics_frame
	source.set_physics_process(false)
	cargo.set_physics_process(false)
	check(cargo.position.distance_to(start) > 1, "Live conveyor cargo clears an off-belt plate")
	check(get_nodes_in_group("loose_items").size() == 2 and cargo.item_payload.get("marker") == 17, "Live contact preserves both plates and payload")
	check(main.get_node("PrototypeMap").is_point_in_playable_area(cargo.get_push_center(), Vector2.ONE * cargo.collision_radius), "Live displacement stays in playable area")
	var released_at := cargo.position
	source.free()
	cargo.set_physics_process(true)
	for i in range(30): await physics_frame
	cargo.set_physics_process(false)
	check(cargo.position.distance_to(released_at) < .1, "Separated ground cargo stops without residual conveyor force")
	clear_runtime()
	main.queue_free()
	await process_frame
	print("CONVEYOR OBSTACLE PUSH: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
