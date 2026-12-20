extends SceneTree

const Layout = preload("res://Scripts/Tutorial/TutorialFacilityLayout.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var main: Node
var tutorial: Node
var actor: Node2D
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(4): await physics_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func test_chains() -> void:
	var a: Node2D = main.get_node("StorageCabinetCrispSprout")
	var b: Node2D = main.get_node("CuttingStation")
	var sink: Node2D = main.get_node("PlateSink")
	var barrel: Node2D = main.get_node("FixedBarrelLeftA")
	a.position = tutorial.CONTINUOUS_LAYOUT.CuttingStation
	a.rotation = PI / 2
	a.set_meta("facility_quarter_turn", 1)
	b.position = tutorial.CONTINUOUS_LAYOUT.TestTable
	actor.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	check(b.receive_item_from_player(actor), "Fixture holds ingredient before being returned home")
	sink.position = tutorial.CONTINUOUS_LAYOUT.TutorialDishTable
	sink.rotation = PI / 2
	sink.set_meta("facility_quarter_turn", 1)
	barrel.position = Vector2(3008, 1088)
	var barrel_before := barrel.position
	# Simulate the player standing at a returning fixture's home as well.
	actor.global_position = tutorial.CONTINUOUS_LAYOUT.StorageCabinetCrispSprout - actor.collision_shape.position
	tutorial._skip_to_next()
	await settle()
	stop_ticks(main)
	check(tutorial.step == 4, "Dessert chapter reveals its fixed tables")
	check(a.position == tutorial.CONTINUOUS_LAYOUT.StorageCabinetCrispSprout and b.position == tutorial.CONTINUOUS_LAYOUT.CuttingStation, "A on B home and B on new C home both return home")
	check(is_zero_approx(a.rotation) and int(a.get_meta("facility_quarter_turn")) == 0, "Chain return restores initial orientation")
	check(b.has_item and b.item_id == Items.VEG_LEAF_ID, "Returned facility retains its stored ingredient")
	check(sink.position == tutorial.CONTINUOUS_LAYOUT.PlateSink and is_zero_approx(sink.rotation), "Rotated two-cell sink is restored before a table appears")
	check(barrel.position == barrel_before, "Unrelated player placement survives normal progression")
	check(main.get_node("TestTable").position == tutorial.CONTINUOUS_LAYOUT.TestTable and main.get_node("TutorialDishTable").position == tutorial.CONTINUOUS_LAYOUT.TutorialDishTable, "New facilities use authored homes")
	check(actor._is_player_position_safe_after_facility_place(actor.global_position), "Returning fixtures eject an overlapping player to safety")
	actor.pick_up_item(Items.DIRTY_PLATE_ID, Items.get_item_texture(Items.DIRTY_PLATE_ID))
	check(sink.get_interaction_button_prompt(actor) == "J 放入", "Dirty plate insertion prompt has two characters")
	actor.clear_held_item()
	sink.dirty_plates = 1
	check(sink.get_interaction_button_prompt(actor) == "J 净化 / K 搬起", "Washing prompt has two characters")
	# A swap must terminate and resolve each fixture exactly once.
	a.position = tutorial.CONTINUOUS_LAYOUT.CuttingStation
	b.position = tutorial.CONTINUOUS_LAYOUT.StorageCabinetCrispSprout
	var affected := Layout.clear_spawn(Layout.footprint_rect(a), tutorial.lesson_nodes, tutorial.CONTINUOUS_LAYOUT)
	check(affected.size() == 2 and a.position == tutorial.CONTINUOUS_LAYOUT.StorageCabinetCrispSprout and b.position == tutorial.CONTINUOUS_LAYOUT.CuttingStation, "Cyclic home occupancy resolves without duplicate moves")
	var player_before: Vector2 = actor.global_position
	tutorial.previous_button.pressed.emit()
	check(tutorial.step == 3 and barrel.position == barrel_before, "Previous button moves back one chapter while retaining layout")
	check(actor.global_position == player_before, "Backward navigation preserves a safe player position")
	tutorial._skip_to_next()
	check(main.get_node("TestTable").name == &"TestTable" and tutorial.lesson_nodes.size() == tutorial.built_lesson_names.size(), "Returning forward does not duplicate fixtures")
	var flow: Node = main.get_node("LevelFlowController")
	check(flow.purchase_support_facility({"facility_type": &"prep_table"}), "Tutorial can purchase a prep table with a reserved safe home")
	tutorial._register_purchased_facilities(0)
	check(tutorial.purchased_facilities.size() == 1, "Purchased facility receives its own recorded home")
	if not tutorial.purchased_facilities.is_empty():
		var purchased: Node2D = tutorial.purchased_facilities[0]
		check(tutorial.is_purchase_home_clear(Layout.footprint_rect(purchased)) == false, "Purchased homes remain reserved for later returns")
		purchased.position = tutorial.CONTINUOUS_LAYOUT.BlessingStatue
		while tutorial.step < tutorial.NIGHT: tutorial._skip_to_next()
		check(purchased.position == tutorial.purchased_homes[String(purchased.name)], "Purchased blocker returns home when a future fixture appears")

func reachable_positions() -> Array[Vector2]:
	# Query the real player collision shape and masks, not visual bounds or
	# cell occupancy. Sample edge midpoints too, to prevent jumping a wall.
	var safe: Dictionary = {}
	var original := actor.global_position
	for y in range(152, 1777, 16):
		for x in range(1176, 3441, 16):
			var at := Vector2(x, y)
			actor.global_position = at
			if actor._is_player_position_safe_after_facility_place(at): safe[Vector2i(x, y)] = true
	actor.global_position = original
	var start := Vector2i.ZERO
	var distance := INF
	for at: Vector2i in safe:
		var next_distance: float = Vector2(at).distance_squared_to(actor.global_position)
		if next_distance < distance:
			distance = next_distance
			start = at
	check(distance < 32.0 * 32.0, "Route flood starts next to the actual lesson spawn")
	var frontier: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var cursor := 0
	while cursor < frontier.size():
		var at := frontier[cursor]
		cursor += 1
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + direction * 16
			if visited.has(next) or not safe.has(next): continue
			actor.global_position = Vector2(at)
			if not actor._is_player_position_safe_after_facility_place(Vector2(at + direction * 8)): continue
			if not actor.push_controller._clamp_position_to_map_from(Vector2(next), Vector2(at)).is_equal_approx(Vector2(next)): continue
			visited[next] = true
			frontier.append(next)
	var result: Array[Vector2] = []
	for at: Vector2i in frontier: result.append(Vector2(at))
	actor.global_position = original
	return result

func test_default_routes() -> void:
	tutorial.step = tutorial.NIGHT
	tutorial._reset_practice()
	await settle()
	stop_ticks(main)
	actor.clear_held_item()
	var facilities: Array = tutorial.lesson_nodes + tutorial.purchased_facilities
	for a: Node2D in facilities:
		if a.is_in_group("serving_counters"): continue
		var home_rect := Layout.footprint_rect(a, a.global_position, true)
		check(is_zero_approx(fposmod(home_rect.position.x, 128)) and is_zero_approx(fposmod(home_rect.position.y, 128)), "Home footprint aligns to grid: " + String(a.name))
		for b: Node2D in facilities:
			if a.get_instance_id() >= b.get_instance_id() or b.is_in_group("serving_counters"): continue
			check(not Layout.footprint_rect(a, a.global_position, true).intersects(Layout.footprint_rect(b, b.global_position, true)), "Homes do not overlap: %s / %s" % [a.name, b.name])
	var positions := reachable_positions()
	check(positions.any(func(at: Vector2) -> bool: return at.y < 512), "Kitchen spawn has a continuous collision-free route into battle area")
	for chapter: int in tutorial.LESSON_SPAWNS:
		var spawn: Vector2 = tutorial.LESSON_SPAWNS[chapter]
		var original := actor.global_position
		actor.global_position = spawn
		check(actor._is_player_position_safe_after_facility_place(spawn) and positions.any(func(at: Vector2) -> bool: return at.distance_to(spawn) < 24), "Lesson %d spawn belongs to connected safe floor" % (chapter + 1))
		actor.global_position = original
	var origin_before: Vector2 = actor.global_position
	var targets: Array = facilities.duplicate()
	targets.append(main.get_node("PlateSink").rack)
	for target: Node2D in targets:
		var reached := false
		for at: Vector2 in positions:
			if at.distance_to(target.global_position) > 400: continue
			actor.global_position = at
			var origin: Vector2 = actor.get_interaction_origin_world()
			for aim in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var hit: Dictionary
				if target.is_in_group("serving_counters"):
					hit = target.evaluate_pickup_drop_focus(actor, origin, aim, target.get_player_interaction_radius(), deg_to_rad(actor.interaction_angle_degrees * .5))
				else:
					hit = Focus._evaluate_rect_interaction_candidate(actor, target, origin, aim, actor.interaction_radius, deg_to_rad(actor.interaction_angle_degrees * .5))
				if hit.get("valid", false):
					reached = true
					break
			if reached: break
		check(reached, "Default layout has a reachable cardinal interaction for " + String(target.name))
	actor.global_position = origin_before
	tutorial.step = 0
	tutorial._reset_practice()
	check(tutorial.previous_button.disabled, "Previous lesson is disabled at first chapter")
	var sink: Node = main.get_node_or_null("PlateSink")
	check(sink == null, "Explicit reset removes props outside current chapter")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 3})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	tutorial = main.get_node("TutorialController")
	await test_chains()
	await test_default_routes()
	print("TUTORIAL SPAWN CHAINS AND ROUTES: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)





