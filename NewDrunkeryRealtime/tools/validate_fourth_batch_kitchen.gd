extends "res://tools/validate_tutorial_walk_routes.gd"

const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	var flow: Node = main.get_node("LevelFlowController")
	flow.overlay_controller.set_transition_visible(false)
	flow._set_overlay_visible(false)
	flow.battle_manager.reset_runtime_state()
	var map: Node2D = main.get_node("PrototypeMap")
	var kitchen: Rect2 = map.get_region_bounds(&"kitchen")
	var assembly: Node2D = main.get_node("AssemblyStation")
	check(assembly.get_layout_footprint() == Vector2i(3, 2), "Production combination station occupies three by two cells")
	var tile: Vector2 = map.get_tile_size()
	var top_left_cell: Vector2 = map.to_local(assembly.global_position) / tile - Vector2(assembly.get_layout_footprint()) * 0.5
	check(top_left_cell.is_equal_approx(top_left_cell.round()), "Production island edges align with floor grid lines")
	var last_cell: Vector2 = (top_left_cell + Vector2(assembly.get_layout_footprint())).ceil()
	var occupied: Vector2 = last_cell - top_left_cell.floor()
	check(occupied == Vector2(3, 2), "Production island covers exactly six floor cells")
	var initial_facilities: Array[Node2D] = []
	for node: Node in main.get_children():
		if node is Node2D and node.has_method("get_layout_footprint") and kitchen.has_point(node.global_position):
			initial_facilities.append(node)
			Geometry.refresh_footprint(node)
	for a: Node2D in initial_facilities:
		var a_rect := Rect2(a.global_position - Vector2(Geometry.footprint(a)) * 64, Vector2(Geometry.footprint(a)) * 128)
		check(kitchen.encloses(a_rect), "Authored footprint stays in kitchen: " + String(a.name))
		for b: Node2D in initial_facilities:
			if a.get_instance_id() >= b.get_instance_id(): continue
			var b_rect := Rect2(b.global_position - Vector2(Geometry.footprint(b)) * 64, Vector2(Geometry.footprint(b)) * 128)
			check(not a_rect.intersects(b_rect), "Production initial footprints do not overlap: %s / %s" % [a.name, b.name])
	# Include future cabinets in the worst-case route audit.
	for facility: Node2D in initial_facilities: facility.show(); Geometry.refresh_footprint(facility)
	await settle()
	check(actor._is_player_position_safe_after_facility_place(actor.global_position), "Production player spawn clears expanded island")
	var safe: Dictionary = {}
	for y in range(int(kitchen.position.y) + 24, int(kitchen.end.y) - 16, 16):
		for x in range(int(kitchen.position.x) + 24, int(kitchen.end.x) - 16, 16):
			var at := Vector2(x, y)
			if actor._is_player_position_safe_after_facility_place(at): safe[Vector2i(at)] = true
	var floor_positions := connected(safe, actor.global_position)
	check(floor_positions.size() == safe.size(), "Production kitchen has no isolated walkable pocket")
	for facility: Node2D in initial_facilities:
		check(interaction_point(facility, floor_positions) != Vector2.INF, "Production connected floor reaches " + String(facility.name))
	check(interaction_point(main.get_node("PlateSink").rack, floor_positions) != Vector2.INF, "Production connected floor reaches clean-plate rack")
	for counter: Node2D in get_nodes_in_group("serving_counters"):
		check(interaction_point(counter, floor_positions) != Vector2.INF, "Production kitchen can reach customer table " + String(counter.name))
	for side in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		actor.global_position = assembly.global_position + side * (Vector2(192, 128) + Vector2.ONE * 24) - actor.get_node("CollisionShape2D").position
		actor.aim_direction = -side
		actor.interaction_controller.update_current_interaction_target(actor.get_interaction_origin_world(), -side, actor.interaction_radius, actor.interaction_angle_degrees, actor.floor_interaction_radius)
		check(actor.interaction_controller.get_current_interaction_target() == assembly, "Actual focus reaches expanded island from " + str(side))
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position = kitchen.get_center()
	camera.zoom = Vector2.ONE * .67
	camera.reset_smoothing()
	await save_image("production_kitchen")
	main.free()
	await process_frame
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 7})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	map = main.get_node("PrototypeMap")
	check(map.get_region_bounds(&"kitchen").size == kitchen.size, "Tutorial kitchen matches production dimensions")
	check(map.map_regions.size() == 5 and tutorial.lesson_body.text.contains("左区第三天") and tutorial.lesson_body.text.contains("右区第五天"), "Forage introduces all three battle areas in unlock order")
	camera = main.get_node("Camera2D")
	camera.position = Vector2(1280, 900)
	camera.zoom = Vector2.ONE * .52
	camera.reset_smoothing()
	await save_image("tutorial_overview")
	print("FOURTH BATCH KITCHEN: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)

func save_image(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for frame in range(4): await process_frame
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	var out := "res://../_artifact_work/batch4_visuals/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.get_texture().get_image().save_png(out + name + ".png")
