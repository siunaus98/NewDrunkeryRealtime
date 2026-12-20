extends SceneTree

const Transport = preload("res://Scripts/Facilities/ConveyorTransport.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var main: Node
var player: Node
var map: Node
var failures: Array[String] = []
var checks := 0
var belts: Array[Node2D] = []
var cargoes: Array[Node2D] = []

func _initialize() -> void:
	_run.call_deferred()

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
	for frame in range(3):
		await physics_frame
		await process_frame

func belt(at: Vector2, turns: int) -> Node2D:
	var node: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	node.position = at
	node.direction_quarter_turn = turns
	main.add_child(node)
	stop(node)
	belts.append(node)
	return node

func cargo(at: Vector2) -> Node2D:
	var node: Node2D = preload("res://Scripts/Facilities/FacilityItems.gd").drop(main, at, {"item_id": Items.PLATE_ID, "payload": {"items": []}})
	stop(node)
	cargoes.append(node)
	return node

func clear() -> void:
	for item: Node in cargoes:
		if is_instance_valid(item): item.free()
	cargoes.clear()
	for node: Node in belts: node.free()
	belts.clear()

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	map = main.get_node("PrototypeMap")
	player.position = Vector2(3100, 1600)
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations"):
		if is_instance_valid(node) and not node.is_in_group("plate_sinks"): node.free()
	main.get_node("PlateSink").position = Vector2(3000, 1500)
	preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(main.get_node("PlateSink"))
	# Exact five-belt ring from the screenshot, including all four side-entry
	# corners and the straight connection across the bottom row.
	var origin: Vector2 = map.get_kitchen_zone_bounds().get_center()
	var offsets: Array[Vector2] = [Vector2(0, 64), Vector2(192, 0), Vector2(384, 64), Vector2(320, 256), Vector2(64, 256)]
	var directions: Array[int] = [3, 0, 1, 2, 2]
	for rotation in range(4):
		clear()
		for index in range(offsets.size()):
			belt(origin + offsets[index].rotated(rotation * PI * .5), posmod(directions[index] + rotation, 4))
		for index in range(belts.size()):
			check(Transport.successor(belts[index], belts) == belts[(index + 1) % belts.size()], "Screenshot ring connection %d rotated %d" % [index, rotation])
		var item := cargo(belts[0].position)
		await settle()
		var visits: Dictionary = {}
		var circuits := 0
		var previous_belt: Node
		var stable := true
		var no_launch := true
		for frame in range(2400):
			var before := item.position
			item._physics_process(1.0 / 60)
			no_launch = no_launch and item.position.distance_to(before) <= 4.0
			var reference: WeakRef = item.conveyor_transport_state.get("belt")
			var current: Node = reference.get_ref() if reference != null else null
			if current != null:
				visits[current.get_instance_id()] = true
				if current == belts[0] and previous_belt == belts.back(): circuits += 1
			previous_belt = current
			stable = stable and map.is_point_in_playable_area(item.get_push_center(), Vector2.ONE * item.collision_radius)
		check(visits.size() == 5 and circuits >= 3, "Cargo completes multiple circuits, rotation %d (circuits %d)" % [rotation, circuits])
		check(no_launch and stable, "No position jump or map escape while looping, rotation %d" % rotation)
		if rotation == 0:
			# Several objects must keep their spacing around the same ring.
			for index in range(1, 4): cargo(belts[index].position)
			await settle()
			var moving := true
			for frame in range(1200):
				for other: Node2D in cargoes:
					var before := other.position
					other._physics_process(1.0 / 60)
					moving = moving and other.position.distance_to(before) < 5.0
			check(moving, "Multiple loop cargos move without impulse jumps")
			belts[1].set_facility_carried(true)
			check(Transport.successor(belts[0], belts) == null, "Carried connector immediately breaks the loop")
			belts[1].set_facility_carried(false)
			check(Transport.successor(belts[0], belts) == belts[1], "Replacing connector restores the loop")
	# A queue presses into an unconnected endpoint for a long time. It cannot
	# gain free forward impulse or escape the footprint from another belt push.
	clear()
	var terminal := belt(Vector2(2240, 1216), 0)
	for index in range(4): cargo(terminal.position + Vector2(100 - index * 42, 0))
	await settle()
	for frame in range(1000):
		for item: Node2D in cargoes: item._physics_process(1.0 / 60)
	var queue_safe := true
	for item: Node2D in cargoes:
		queue_safe = queue_safe and Transport.rect(terminal).grow(-item.collision_radius).has_point(item.position) and item.velocity.length() < 0.1
	check(queue_safe, "Full endpoint queues all items on the belt without inherited shove velocity")
	var blocked_at: Vector2 = cargoes[1].position
	cargoes[0].free()
	cargoes.remove_at(0)
	for frame in range(120):
		for item: Node2D in cargoes: item._physics_process(1.0 / 60)
	check(cargoes[0].position.x > blocked_at.x + 20, "Removing first queued item resumes the following item")
	clear()
	var a := belt(Vector2(2240, 1216), 0)
	var b := belt(Vector2(2496, 1216), 2)
	check(Transport.successor(a, belts) == null, "Opposing belts never form an automatic connection")
	b.position = a.position + Vector2(192, 192)
	b.direction_quarter_turn = 1
	b._apply_shape()
	check(Transport.successor(a, belts) == null, "A one-cell gap is not treated as a diagonal corner")
	# Test the kitchen's edge rather than only the global rectangular bounds,
	# which include empty space between the desert regions.
	for turns in range(4):
		clear()
		var kitchen: Rect2 = map.get_kitchen_zone_bounds()
		var at: Vector2 = kitchen.get_center()
		if turns == 0: at.x = kitchen.end.x - 128
		elif turns == 1: at.y = kitchen.end.y - 128
		elif turns == 2: at.x = kitchen.position.x + 128
		else:
			var arena: Rect2 = map.get_region_bounds(&"top")
			at = Vector2(arena.get_center().x, arena.position.y + 128)
		var terminal_edge := belt(at, turns)
		var item := cargo(at)
		await settle()
		var safe := true
		for frame in range(300):
			item._physics_process(1.0 / 60)
			safe = safe and map.is_point_in_playable_area(item.get_push_center(), Vector2.ONE * item.collision_radius)
		check(safe, "Outward belt respects actual playable boundary direction %d" % turns)
	clear()
	var sink: Node = main.get_node("PlateSink")
	check(not sink.status_label.z_as_relative and sink.status_label.z_index > 10, "Dirty plate count renders above nearby facilities")
	check(not sink.rack.status_label.z_as_relative and sink.rack.status_label.z_index > 10, "Clean plate count renders above nearby facilities")
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless":
		for index in range(offsets.size()): belt(origin + offsets[index], directions[index])
		cargo(belts[0].position)
		sink.global_position = origin + Vector2(640, 128)
		sink.clean_plates = 6
		sink.dirty_plates = 4
		sink._refresh()
		var table: Node2D = load("res://Scenes/Restaurant/prep_table.tscn").instantiate()
		table.position = sink.position + Vector2(0, 128)
		table.scale = Vector2.ONE * 0.21
		main.add_child(table)
		stop(table)
		player.position = origin + Vector2(400, 340)
		main.get_node("Camera2D").position = origin + Vector2(260, 150)
		var flow: Node = main.get_node("LevelFlowController")
		flow.overlay_controller.set_overlay_visible(false)
		flow.overlay_controller.set_transition_visible(false)
		flow.overlay_controller.hide_toast()
		await settle()
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work/conveyor_loops"))
		root.get_texture().get_image().save_png("res://_artifact_work/conveyor_loops/loop_and_plate_counts.png")
	main.queue_free()
	await process_frame
	print("CONVEYOR LOOPS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
