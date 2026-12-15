extends "res://tools/validate_tutorial_production_map.gd"

func screen_point(at: Vector2) -> Vector2:
	return root.canvas_transform * at

func visible_goal(target: Node2D, label: String) -> void:
	var point := screen_point(target.global_position)
	var available := Rect2(48, 100, 1824, tutorial.panel.get_global_rect().position.y - 160)
	check(available.has_point(point), label + " stays visible above the dialogue: " + str(point))
	check(not tutorial.actions.get_global_rect().grow(24).has_point(point), label + " avoids the toolbar")

func capture_view(label: String) -> void:
	tutorial._update_objectives()
	tutorial._update_tutorial_camera()
	main.get_node("Camera2D").reset_smoothing()
	main.get_node("Camera2D").force_update_scroll()
	tutorial._process(0)
	tutorial.queue_redraw()
	await process_frame
	await capture(label)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	var audio: Node = root.get_node("AudioManager")
	var music_slot: int = audio.music_slot
	check(audio.current_music == &"tutorial", "Tutorial starts its dedicated music")
	var kitchen: Rect2 = main.get_node("PrototypeMap").get_region_bounds(&"kitchen")
	check(main.get_node("AssemblyStation").global_position == kitchen.get_center() + Vector2(0,192), "Assembly uses the centred production island home")
	await capture_view("opening")
	for id in ["StorageCabinetCrispSprout", "TestCooker", "AssemblyStation", "TrashBin"]: visible_goal(main.get_node(id), "Opening " + id)
	check(not tutorial.target_label.visible and not tutorial.route_active, "On-screen ingredient box uses the circle alone")
	# Authored finish positions are representative actual interaction sides,
	# not the following chapter's retry spawn. Advancing must preserve them.
	var endpoints := [Vector2(2020,1344), Vector2(2020,1344), Vector2(2368,1688), Vector2(2020,1344), Vector2(1200,960), Vector2(1200,960), Vector2(2304,224), Vector2(2432,348), Vector2(2432,348), Vector2(2112,872), Vector2(2368,832)]
	var next_props := [["PlateSink"], ["TutorialPrepTableA", "TutorialPrepTableB", "StorageCabinetGoldenWheat", "BakeCooker", "StorageCabinetSunnyBerry", "GrindCooker"], [], ["TestTable", "TutorialDishTable"], ["TutorialMainTable"], [], [], [], [], ["BlessingStatue"], []]
	for chapter in range(11):
		actor.global_position = endpoints[chapter]
		var before := actor.global_position
		tutorial._skip_to_next()
		await settle()
		stop_ticks(main)
		check(actor.global_position.is_equal_approx(before), "Transition %d preserves the previous finish position %s -> %s" % [chapter, before, actor.global_position])
		check(not main.has_node("RecipeBook"), "No redundant recipe-book prop at chapter " + str(chapter + 1))
		check(audio.current_music == &"tutorial" and audio.music_slot == music_slot, "Forward chapter keeps the same music player " + str(chapter + 1))
		await capture_view("transition_%02d" % (chapter + 1))
		for id: String in next_props[chapter]: visible_goal(main.get_node(id), "Transition %d new %s" % [chapter + 1, id])
		if chapter == 2:
			check(get_nodes_in_group("drink_barrels").size() == 1 and main.get_node("FixedBarrelLeftA").global_position == Vector2(2560,576), "Exactly one barrel occupies the production upper-right barrel bay")
		if chapter == 6: visible_goal(tutorial.forage, "New forage near merchant")
		if chapter == 7: visible_goal(tutorial.enemy, "New enemy near gathering")
		if chapter == 9:
			var visitor: Node2D = tutorial.flow.night_event_controller.npcs.get(&"furnace")
			check(is_instance_valid(visitor) and visitor.global_position.distance_to(main.get_node("BlessingStatue").global_position) <= 400, "Night visitor stays near the blessing lesson")
		# The current objective, or its intermediate route marker, stays on
		# screen even when a retained facility is farther along the circuit.
		tutorial._update_route_target()
		if tutorial.route_active:
			check(tutorial.target_label.visible and not tutorial.target_label.text.contains("通道"), "Off-screen target uses a directional arrow without a walking task " + str(chapter + 1))
	# Night -> skills and shop -> forage keep the same uninterrupted track.
	tutorial.step = tutorial.NIGHT
	tutorial._reset_practice()
	tutorial._previous_lesson()
	await settle()
	stop_ticks(main)
	check(audio.current_music == &"tutorial" and audio.music_slot == music_slot, "Returning from night to day does not restart or replace the music")
	tutorial.step = tutorial.SHOP
	tutorial._reset_practice()
	tutorial._skip_to_next()
	await settle()
	stop_ticks(main)
	check(audio.current_music == &"tutorial" and audio.music_slot == music_slot, "Shop to gathering keeps the tutorial music")
	# K opens recipes on the actual assembly even with a finished dish left on it.
	tutorial.step = 3
	tutorial._reset_practice()
	tutorial.events[&"courses"] = 1
	var assembly: Node = main.get_node("AssemblyStation")
	check(assembly.interact_with_player(actor) and main.codex_controller.is_open(), "Assembly K opens tutorial recipes")
	main.codex_controller._close()
	tutorial._update_objectives()
	check(tutorial.ready_to_advance, "Returning from assembly recipes completes the wine lesson")
	tutorial.step = tutorial.BOSS
	tutorial._reset_practice()
	await settle()
	stop_ticks(main)
	var arena: Rect2 = main.get_node("PrototypeMap").get_region_bounds(&"top")
	check(arena.has_point(tutorial.enemy.global_position) and tutorial.enemy.get_movement_bounds() == arena, "Illusion boss spawns and stays in the fourth battle region")
	await capture_view("boss_before_teleport")
	var statue: Node = main.get_node("BlessingStatue")
	check(statue.take_item_to_player(actor) and arena.has_point(actor.global_position), "Statue reaches the fourth-region boss")
	await capture_view("boss_fourth_region")
	# Walk both crossings using actual movement, including the dune gate.
	tutorial.step = tutorial.FORAGE
	tutorial._reset_practice()
	await settle()
	stop_ticks(main)
	actor.global_position = Vector2(2304,704)
	var floor_positions := connected(walk_grid(), actor.global_position)
	var destination := interaction_point(tutorial.forage, floor_positions)
	check(destination != Vector2.INF, "Gathering can be reached from the kitchen through the dune gate")
	if destination != Vector2.INF: await walk_path(floor_positions, destination)
	var returning := connected(walk_grid(), actor.global_position)
	var closest := Vector2.INF
	for at: Vector2i in returning:
		if closest == Vector2.INF or Vector2(at).distance_to(Vector2(1920,704)) < closest.distance_to(Vector2(1920,704)): closest = Vector2(at)
	if closest != Vector2.INF: await walk_path(returning, closest)
	check(actor.global_position.distance_to(Vector2(1920,704)) <= 128, "Real WASD returns to kitchen without a tutorial walking checkpoint")
	print("TUTORIAL CONTINUITY: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)
