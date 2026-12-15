extends SceneTree

const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")
var main: Node
var tutorial: Node
var actor: CharacterBody2D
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

func settle() -> void:
	for frame in range(3): await physics_frame

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	tutorial._update_tutorial_camera()
	tutorial._update_highlights()
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/tutorial_layout_revision"))
	root.get_texture().get_image().save_png("res://../_artifact_work/tutorial_layout_revision/" + name + ".png")

func walk_grid() -> Dictionary:
	var safe: Dictionary = {}
	for y in range(152, 1905, 16):
		for x in range(152, 2417, 16):
			var at := Vector2(x, y)
			if actor._is_player_position_safe_after_facility_place(at): safe[Vector2i(x, y)] = true
	return safe

func connected(safe: Dictionary, source: Vector2) -> Dictionary:
	var start := Vector2i.ZERO
	var nearest := INF
	for at: Vector2i in safe:
		var distance := Vector2(at).distance_squared_to(source)
		if distance < nearest:
			nearest = distance
			start = at
	var visited: Dictionary = {start: start}
	var frontier: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < frontier.size():
		var at := frontier[cursor]
		cursor += 1
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + direction * 16
			if visited.has(next) or not safe.has(next): continue
			var transform := actor.global_transform
			transform.origin = Vector2(at)
			if actor.test_move(transform, Vector2(direction * 16)): continue
			if not actor.push_controller._clamp_position_to_map_from(Vector2(next), Vector2(at)).is_equal_approx(Vector2(next)): continue
			visited[next] = at
			frontier.append(next)
	return visited

func interaction_point(target: Node2D, positions: Dictionary) -> Vector2:
	var old := actor.global_position
	for at: Vector2i in positions:
		if Vector2(at).distance_to(target.global_position) > 400: continue
		actor.global_position = Vector2(at)
		var origin: Vector2 = actor.get_interaction_origin_world()
		for aim in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var hit: Dictionary = target.evaluate_pickup_drop_focus(actor, origin, aim, target.get_player_interaction_radius(), deg_to_rad(32)) if target.is_in_group("serving_counters") else Focus._evaluate_rect_interaction_candidate(actor, target, origin, aim, actor.interaction_radius, deg_to_rad(32))
			if hit.get("valid", false):
				actor.global_position = old
				return Vector2(at)
	actor.global_position = old
	return Vector2.INF

func walk_path(parents: Dictionary, destination: Vector2) -> void:
	var path: Array[Vector2] = []
	var at := Vector2i(destination)
	while parents[at] != at:
		path.push_front(Vector2(at))
		at = parents[at]
	# Only the test's initial position is authored; travel follows WASD with
	# the real player physics loop, without teleporting along the route.
	actor.window_input_focused = true
	actor.set_physics_process(true)
	var stalled := 0
	for waypoint: Vector2 in path:
		for frame in range(40):
			var offset := waypoint - actor.global_position
			# The graph checks exact grid edges. Loose corner tolerances can
			# cut inside a neighbouring cactus despite a valid planned route.
			if offset.length() < 3: break
			var action: StringName = (&"move_right" if offset.x > 0 else &"move_left") if absf(offset.x) > absf(offset.y) else (&"move_down" if offset.y > 0 else &"move_up")
			Input.action_press(action)
			await physics_frame
			Input.action_release(action)
		if actor.global_position.distance_to(waypoint) >= 12:
			print("ROUTE STALL: actor=", actor.global_position, " waypoint=", waypoint, " destination=", destination, " blocked=", actor.input_gate.blocked_actions, " focused=", actor.window_input_focused)
			stalled += 1
			break
	actor.set_physics_process(false)
	check(stalled == 0 and actor.global_position.distance_to(destination) < 12, "Real WASD reaches highlighted prep table from screenshot's sink-side position")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 1})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	tutorial = main.get_node("TutorialController")
	# Screenshot reproduction: finish washing above the basin, then reveal
	# the third lesson without changing the player's position.
	actor.global_position = Vector2(256, 992)
	tutorial._skip_to_next()
	await settle()
	stop_ticks(main)
	var safe := walk_grid()
	var connected_floor := connected(safe, actor.global_position)
	check(connected_floor.size() == safe.size(), "Third lesson has no isolated walkable pockets")
	var original_layout: Dictionary = {}
	for facility: Node2D in tutorial.lesson_nodes: original_layout[facility.name] = facility.transform
	var destination := interaction_point(main.get_node("TutorialPrepTableA"), connected_floor)
	check(destination != Vector2.INF, "Screenshot's sink-side position can reach the highlighted table without moving fixtures")
	await capture("sink_to_table_start")
	if destination != Vector2.INF: await walk_path(connected_floor, destination)
	for facility: Node2D in tutorial.lesson_nodes:
		check(facility.transform == original_layout[facility.name], "Screenshot route does not move " + String(facility.name))
	await capture("sink_to_table_arrived")
	for chapter in range(12):
		tutorial.step = chapter
		tutorial._reset_practice()
		await settle()
		stop_ticks(main)
		safe = walk_grid()
		connected_floor = connected(safe, actor.global_position)
		# The worm's moving combat body has enclosed space inside its coil.
		# Check the entire kitchen floor, plus the route into the battle area;
		# this assertion concerns facility layout rather than enemy interiors.
		var kitchen_floor: Array = safe.keys().filter(func(at) -> bool: return at.y >= 640)
		check(kitchen_floor.all(func(at) -> bool: return connected_floor.has(at)), "Chapter %d has no isolated kitchen floor" % (chapter + 1))
		check(connected_floor.keys().any(func(at) -> bool: return at.y < 512), "Chapter %d reaches battle area without moving facilities" % (chapter + 1))
		var targets: Array = tutorial.lesson_nodes.duplicate()
		if is_instance_valid(main.get_node_or_null("PlateSink")): targets.append(main.get_node("PlateSink").rack)
		for target: Node2D in targets:
			check(interaction_point(target, connected_floor) != Vector2.INF, "Chapter %d route reaches %s" % [chapter + 1, target.name])
		if chapter == tutorial.NIGHT: await capture("late_lesson_layout")
		if chapter < 11:
			# Continue from the current goal's reachable location, rather than
			# silently substituting the following chapter's authored spawn.
			var next_start: Vector2 = interaction_point(tutorial.highlight_nodes[0], connected_floor) if not tutorial.highlight_nodes.is_empty() else actor.global_position
			if next_start != Vector2.INF: actor.global_position = next_start
			tutorial._skip_to_next()
			await settle()
			stop_ticks(main)
			var next_floor := connected(walk_grid(), actor.global_position)
			for target: Node2D in tutorial.highlight_nodes:
				check(interaction_point(target, next_floor) != Vector2.INF, "Transition %d -> %d preserves a route to the next target" % [chapter + 1, chapter + 2])
	print("TUTORIAL WALK ROUTES: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)
