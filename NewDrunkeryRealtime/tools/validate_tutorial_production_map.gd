extends "res://tools/validate_tutorial_walk_routes.gd"

const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Map = preload("res://Scripts/Core/PrototypeMap.gd")

func walk_grid() -> Dictionary:
	var map: Node = main.get_node("PrototypeMap")
	var kitchen: Rect2 = map.get_region_bounds(&"kitchen")
	var near: Rect2 = map.get_region_bounds(&"near")
	# Full kitchen and the main gate approach, at player-scale resolution.
	var bounds := kitchen.merge(Rect2(near.get_center().x - 192, near.get_center().y, 384, kitchen.position.y - near.get_center().y))
	var safe: Dictionary = {}
	var original := actor.global_position
	for y in range(int(bounds.position.y) + 24, int(bounds.end.y) - 16, 32):
		for x in range(int(bounds.position.x) + 24, int(bounds.end.x) - 16, 32):
			var at := Vector2(x,y)
			# Candidate safety clamps relative to the live player's region. Test
			# locally; a distant straight segment can cross a dune despite a valid
			# walking route through its gate. Edges are checked by connected().
			actor.global_position = at
			if actor._is_player_position_safe_after_facility_place(at): safe[Vector2i(at)] = true
	actor.global_position = original
	return safe

func connected(safe: Dictionary, source: Vector2) -> Dictionary:
	var nearest := INF
	var start := Vector2i.ZERO
	for at: Vector2i in safe:
		var distance := Vector2(at).distance_squared_to(source)
		if distance < nearest:
			nearest = distance
			start = at
	var parents: Dictionary = {start:start}
	var frontier: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < frontier.size():
		var at := frontier[cursor]
		cursor += 1
		for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var next: Vector2i = at + direction * 32
			if parents.has(next) or not safe.has(next): continue
			var transform := actor.global_transform
			transform.origin = Vector2(at)
			if actor.test_move(transform, Vector2(direction * 32)): continue
			if not actor.push_controller._clamp_position_to_map_from(Vector2(next),Vector2(at)).is_equal_approx(Vector2(next)): continue
			parents[next] = at
			frontier.append(next)
	return parents

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial":true})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	var map: Node2D = main.get_node("PrototypeMap")
	var reference := Map.new()
	reference.position = Vector2(0,-256)
	reference._rebuild_regions()
	reference._rebuild_dune_walls()
	check(map.position == reference.position and map.scale == Vector2.ONE, "Tutorial retains production map transform at 1:1 scale")
	check(map.map_regions == reference.map_regions and map.dune_wall_rects == reference.dune_wall_rects, "All five regions and dune walls exactly match production")
	check(map.environment_art != null and not map.environment_art.environment_decorations.is_empty(), "Production desert scenery is present")
	check(main.get_node("Camera2D").zoom == Vector2.ONE * .84, "Tutorial uses production gameplay camera scale")
	reference.free()
	for chapter in range(12):
		tutorial.step = chapter
		tutorial._reset_practice()
		await settle()
		stop_ticks(main)
		check(tutorial.lesson_bounds == map.get_world_bounds(), "Chapter retains shared full map " + str(chapter))
		check(actor._is_player_position_safe_after_facility_place(actor.global_position), "Chapter spawn is collision-free " + str(chapter))
		var kitchen: Rect2 = map.get_region_bounds(&"kitchen")
		for fixture: Node2D in tutorial.lesson_nodes:
			if fixture.name in ["NightMerchant","FixedBarrelLeftA","TestServingCounter"]: continue
			check(kitchen.encloses(Rect2(fixture.global_position - Vector2(Geometry.footprint(fixture)) * 64, Vector2(Geometry.footprint(fixture)) * 128)), "Fixture footprint stays inside production kitchen: " + String(fixture.name))
		var start := actor.global_position
		actor.global_position = tutorial.LESSON_SPAWNS[0]
		var floor_positions := connected(walk_grid(), actor.global_position)
		check(floor_positions.keys().any(func(at) -> bool: return at.y < kitchen.position.y - 120), "Kitchen reaches battle gate without moving fixtures " + str(chapter))
		for fixture: Node2D in tutorial.lesson_nodes:
			if fixture.name in ["NightMerchant","FixedBarrelLeftA"]: continue
			check(interaction_point(fixture, floor_positions) != Vector2.INF, "Connected route reaches " + String(fixture.name) + " in chapter " + str(chapter))
		if main.has_node("PlateSink"): check(interaction_point(main.get_node("PlateSink").rack, floor_positions) != Vector2.INF, "Connected route reaches clean plate rack")
		actor.global_position = start
		if chapter == 0:
			var destination := interaction_point(main.get_node("CuttingStation"), floor_positions)
			actor.global_position = tutorial.LESSON_SPAWNS[0]
			if destination != Vector2.INF: await walk_path(floor_positions, destination)
		if chapter in [0,7,11] and OS.get_cmdline_user_args().has("--capture"):
			tutorial._update_objectives()
			var camera: Camera2D = main.get_node("Camera2D")
			camera.position = map.get_world_bounds().get_center() if chapter == 7 else kitchen.get_center()
			camera.zoom = Vector2.ONE * (.27 if chapter == 7 else .65)
			camera.reset_smoothing(); camera.force_update_scroll()
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/tutorial_production_map/"))
			root.get_texture().get_image().save_png("res://../_artifact_work/tutorial_production_map/chapter_%d.png" % chapter)
	main.free()
	await process_frame
	print("TUTORIAL PRODUCTION MAP: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
