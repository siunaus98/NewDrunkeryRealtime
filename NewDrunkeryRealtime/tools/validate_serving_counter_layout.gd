extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func _stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		_stop_ticks(child)

func _run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	_stop_ticks(main)
	var map: Node = main.get_node("PrototypeMap")
	var kitchen: Rect2 = map.get_kitchen_zone_bounds()
	var tables: Array = get_nodes_in_group("serving_counters")
	_check(tables.size() == 7, "Exactly seven serving tables are authored.")
	var distribution := [0, 0, 0]
	for node: Node2D in tables:
		if node.global_position.x < kitchen.position.x: distribution[0] += 1
		elif node.global_position.x > kitchen.end.x: distribution[2] += 1
		else: distribution[1] += 1
		var collision: CollisionShape2D = node.get_node("CollisionShape2D")
		var collision_rect: Rect2 = collision.global_transform * collision.shape.get_rect()
		_check(not kitchen.intersects(collision_rect), "Customer table collision must not intrude into the kitchen floor.")
	_check(distribution == [2, 3, 2], "Two left, three bottom, two right.")
	var actor: CharacterBody2D = main.get_node("Player")
	# Move a real player body past every bottom table at the lowest legal row.
	# Include the body offset, not just the root point's map constraint.
	for side: float in [-1.0, 1.0]:
		actor.global_position = Vector2(1450 if side > 0 else 3180, kitchen.end.y - actor.push_controller.edge_padding.y - .1)
		var start := actor.global_position
		for frame in range(360):
			actor.push_controller.move_with_axis_separation(Vector2(side * 5, 0), Vector2(side * 300, 0), 300, false)
			actor.push_controller.clamp_to_map_bounds()
		_check((actor.global_position - start).x * side > 1700, "Player crosses all bottom tables in both directions without getting caught at map edge.")
	for table: Node2D in tables:
		var forward := table.global_transform.y.normalized()
		var bounds: Rect2 = table.get_conveyor_input_rect_global()
		var half := bounds.size.x * 0.5 if absf(forward.x) > 0.5 else bounds.size.y * 0.5
		actor.global_position = table.global_position - forward * (half + 24.1)
		var hit: Dictionary = table.evaluate_pickup_drop_focus(actor, actor.get_interaction_origin_world(), forward, table.get_player_interaction_radius(), deg_to_rad(32))
		_check(hit.get("valid", false), "Shorter bottom table remains reachable for ordering and serving from kitchen edge.")
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: seven serving tables form a 2/3/2 layout, remain reachable, and preserve the bottom walking lane.")
	quit(0 if failures.is_empty() else 1)
