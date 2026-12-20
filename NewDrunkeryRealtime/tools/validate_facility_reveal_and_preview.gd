extends "res://tools/validate_conveyor_auto_feed.gd"

func capture_hint() -> void:
	if DisplayServer.get_name() == "headless": return
	var camera: Camera2D = main.get_node("Camera2D")
	camera.global_position = player.global_position
	camera.reset_physics_interpolation()
	for frame in range(3): await process_frame
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../_artifact_work/batch3_highlight.png"))

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	player = main.get_node("Player")
	var map: Node2D = main.get_node("PrototypeMap")
	var statue: Node2D = main.get_node("BlessingStatue")
	# Retain the real statue, removing unrelated fixtures for exact cell tests.
	for fixture: Node in get_nodes_in_group("pickup_drop_targets"):
		if fixture != statue and is_instance_valid(fixture): fixture.free()
	var statue_origin := Vector2(2496, 832)
	statue.global_position = statue_origin
	statue._refresh_scene_visuals()
	Geometry.refresh_footprint(statue)
	player.global_position = Vector2(3100, 1600)
	await settle()
	var cutter := facility("cooking_station", CENTRE + Vector2(-384, 256), .17)
	check(player.facility_carry_controller.pick_up(cutter), "Pick up cutter for statue adjacency test")
	for turns in range(4):
		statue.rotation = turns * PI / 2
		statue.set_meta("facility_quarter_turn", turns)
		statue._refresh_scene_visuals()
		Geometry.refresh_footprint(statue)
		await settle()
		for direction: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
			var target := statue_origin + direction * 128
			var target_rect := Rect2(target - Vector2(64, 64), Vector2(128, 128))
			check(preload("res://Scripts/Player/FacilityPlacementQuery.gd")._is_facility_placement_clear(player, cutter, target_rect), "Statue permits adjacent cell %s rotation %d" % [direction, turns])
		var own := Rect2(statue_origin - Vector2(64, 64), Vector2(128, 128))
		check(not preload("res://Scripts/Player/FacilityPlacementQuery.gd")._is_facility_placement_clear(player, cutter, own), "Statue own cell still blocks rotation %d" % turns)
	player.facility_carry_controller.cancel_carry()
	# Actually place and walk away from a cooker in the cell below the statue.
	player.global_position = statue_origin + Vector2(0, 256) - player.collision_shape.position
	player.aim_direction = Vector2.UP
	player.facility_carry_controller.pick_up(cutter)
	check(player.facility_carry_controller.calculate_placement().valid, "Real grid preview below statue is valid")
	check(player.facility_carry_controller.try_place(true) == cutter and cutter.global_position == statue_origin + Vector2(0, 128), "Real placement below statue commits at displayed cell")
	check(player._has_facility_escape_space(player.global_position, cutter, cutter.global_position), "Placement below statue leaves a walkable exit")
	clear_runtime()

	# Keep the original geometry and textures frozen through all rotations.
	for scene: String in ["test_table", "cooking_station"]:
		var fixture := facility(scene, CENTRE, .21 if scene == "test_table" else .17)
		check(player.facility_carry_controller.pick_up(fixture), "Pick up split-art fixture %s" % scene)
		var carry: RefCounted = player.facility_carry_controller
		var original: Array = carry.get_original_sprite_previews().duplicate(true)
		for turns in range(4):
			carry.rotate_carried_facility()
			check(carry.get_original_sprite_previews() == original, "Original art remains frozen %s/%d" % [scene, turns])
			check(carry.get_original_footprint() == Vector2i.ONE, "Original footprint remains frozen %s/%d" % [scene, turns])
			if turns == 0 and not original.is_empty():
				check(carry.get_sprite_previews()[0].transform != original[0].transform, "Placement preview rotates independently %s" % scene)
		carry.cancel_carry()
		check(carry.get_original_sprite_previews().is_empty() and carry.get_sprite_previews().is_empty(), "Both preview snapshots clear after carry %s" % scene)
		fixture.free()
	var conveyor := belt(CENTRE)
	player.facility_carry_controller.pick_up(conveyor)
	var carry: RefCounted = player.facility_carry_controller
	var original: Array = carry.get_original_sprite_previews().duplicate(true)
	carry.rotate_carried_facility()
	check(carry.get_original_footprint() == Vector2i(2, 1) and Geometry.footprint(conveyor) == Vector2i(1, 2), "Rotated belt retains original two-cell orientation")
	check(carry.get_original_sprite_previews() == original and carry.get_sprite_previews() != original, "Rotated belt changes destination only")
	carry.cancel_carry()
	clear_runtime()
	var fallback := belt(CENTRE)
	fallback.art_sprite.hide()
	carry.pick_up(fallback)
	var fallback_data: Dictionary = carry.get_original_fallback_data().duplicate(true)
	carry.rotate_carried_facility()
	carry.rotate_carried_facility()
	check(carry.get_original_fallback_data() == fallback_data and fallback_data.conveyor_direction == 1 and fallback.conveyor_direction == -1, "Geometry-only origin preview retains its original arrow and dimensions")
	carry.cancel_carry()
	clear_runtime()

	# Two hidden unlocked boxes must not reuse occupied originals or the same
	# free cell, even without a physics-frame gap between their reveals.
	var reveal := preload("res://Scripts/Kitchen/CabinetRevealController.gd").new()
	main.add_child(reveal)
	stop(reveal)
	var box_a := facility("ingredient_storage_cabinet", CENTRE, 1)
	var box_b := facility("ingredient_storage_cabinet", CENTRE, 1)
	box_a.stored_item_id = Items.VEG_LEAF_ID
	box_b.stored_item_id = Items.RICE_ID
	reveal.sync(flow, [])
	var blocking_belt := belt(CENTRE)
	var table := facility("test_table", CENTRE + Vector2(0, 128), .21)
	player.global_position = CENTRE + Vector2(0, -128) - player.collision_shape.position
	await settle()
	var ids: Array[StringName] = [Items.VEG_LEAF_ID, Items.RICE_ID]
	reveal.sync(flow, ids)
	check(box_a.visible and box_b.visible, "Both newly unlocked boxes appear")
	check(box_a.global_position != CENTRE and box_b.global_position != CENTRE and box_a.global_position != box_b.global_position, "Reveal avoids walkable belt and same-frame duplicate reservation")
	check(not Geometry.walk_rect(box_a).intersects(Geometry.walk_rect(table)) and not Geometry.walk_rect(box_b).intersects(Geometry.walk_rect(table)), "Revealed boxes do not overlap another fixture")
	check(player._has_facility_escape_space(player.global_position, box_a, box_a.global_position) and player._has_facility_escape_space(player.global_position, box_b, box_b.global_position), "Reveals leave player a route out")
	check(box_a.has_node("NewCabinetHighlight") and box_b.has_node("NewCabinetHighlight"), "Each newly unlocked box gets highlight")
	await capture_hint()
	var hint: Node = box_a.get_node("NewCabinetHighlight")
	hint._process(3)
	var elapsed: float = hint.elapsed
	var before_a := box_a.global_position
	reveal.sync(flow, ids)
	check(box_a.global_position == before_a and hint.elapsed == elapsed, "Repeated menu sync does not move box or restart its highlight")
	box_a.rotation = PI / 2
	box_a.global_position += Vector2(128, 0)
	hint._process(.1)
	check(hint.global_rotation == 0 and hint.global_position == box_a.global_position, "Highlight follows moved box while staying upright")
	hint._process(600)
	check(not hint.is_queued_for_deletion() and hint.visible, "New-box highlight persists regardless of elapsed time")
	check(player.facility_carry_controller.pick_up(box_a), "Player can lift highlighted cabinet")
	check(hint.is_queued_for_deletion() and not hint.visible, "Lifting immediately removes new-box highlight")
	player.facility_carry_controller.cancel_carry()
	await settle()
	reveal.sync(flow, ids)
	check(not box_a.has_node("NewCabinetHighlight"), "Cancelling carry and resync do not restore acknowledged highlight")
	var untouched_hint: Node = box_b.get_node("NewCabinetHighlight")
	check(not untouched_hint.is_queued_for_deletion(), "Unlifted cabinet remains highlighted on the same day")
	flow.progression_state.day_index += 1
	reveal.sync(flow, ids)
	check(untouched_hint.is_queued_for_deletion() and not untouched_hint.visible, "Next-day sync removes unlifted cabinet highlight immediately")
	await settle()
	reveal.sync(flow, ids)
	check(not box_b.has_node("NewCabinetHighlight"), "Next-day resync does not recreate expired highlight")
	clear_runtime()
	reveal.free()
	await settle()

	# A temporarily full kitchen defers the reveal. It never forces overlap
	# or forgets the box, and retries once a safe place becomes available.
	var deferred := preload("res://Scripts/Kitchen/CabinetRevealController.gd").new()
	main.add_child(deferred)
	stop(deferred)
	var box := facility("ingredient_storage_cabinet", CENTRE, 1)
	box.stored_item_id = Items.VEG_LEAF_ID
	deferred.sync(flow, [])
	var wall := StaticBody2D.new()
	wall.collision_layer = 4
	var wall_shape := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = map.get_kitchen_zone_bounds().size + Vector2(128, 128)
	wall.position = map.get_kitchen_zone_bounds().get_center()
	wall_shape.shape = shape
	wall.add_child(wall_shape)
	main.add_child(wall)
	await settle()
	deferred.sync(flow, [Items.VEG_LEAF_ID])
	check(not box.visible and deferred.pending.size() == 1, "No safe cell defers instead of overlaps")
	wall.free()
	player.global_position = Vector2(3100, 1600)
	await settle()
	for attempt in range(64):
		if deferred.pending.is_empty(): break
		deferred.retry_pending()
	check(box.visible and deferred.pending.is_empty() and box.has_node("NewCabinetHighlight"), "Pending reveal retries safely and highlights after space frees")
	check(preload("res://Scripts/Facilities/FacilitySpawnQuery.gd").is_clear(box, map, box.global_position), "Revealed box position passes shared spawn query")
	clear_runtime()
	deferred.free()
	await settle()
	# Empty is not enough: a cell that seals the player's last exit must be
	# rejected even though neither player nor neighbouring walls overlap it.
	var spawn = preload("res://Scripts/Facilities/FacilitySpawnQuery.gd")
	var pocket_box := facility("ingredient_storage_cabinet", CENTRE + Vector2(512, 0), 1)
	flow._set_runtime_facility_visible(pocket_box, false)
	var walls: Array[Node] = []
	for offset: Vector2 in [Vector2(-128, 0), Vector2(128, 0), Vector2(0, -128)]:
		walls.append(facility("test_table", CENTRE + offset, .21))
	player.global_position = CENTRE - player.collision_shape.position
	await settle()
	check(spawn.is_clear(pocket_box, map, CENTRE + Vector2(0, 128)), "Spawn accepts a clear nearby cell even when the player currently occupies its escape route")
	var safe := spawn.find_position(pocket_box, map, CENTRE + Vector2(0, 128))
	check(safe != Vector2.INF, "Search finds a nearby or fallback cell for the fixture")
	clear_runtime()

	# Validate the actual LevelFlow menu-unlock hook, not just the component.
	var first_box := facility("ingredient_storage_cabinet", Vector2(2496, 1088), 1)
	first_box.stored_item_id = Items.SUN_SEED_ID
	flow._sync_storage_cabinets_to_current_menu()
	check(not first_box.visible, "Actual menu sync hides an ingredient absent from menu")
	var original_box_position := first_box.global_position
	var occupied := belt(original_box_position)
	flow.progression_state.menu_non_drink_ids.append(Items.DISH_ROYAL_ROAST_PLATE_ID)
	await settle()
	flow._sync_storage_cabinets_to_current_menu()
	for attempt in range(64):
		if first_box.visible and not flow.get_node("CabinetRevealController").pending.has(first_box.get_instance_id()): break
		flow.get_node("CabinetRevealController").retry_pending()
	check(first_box.visible and first_box.global_position != occupied.global_position and first_box.has_node("NewCabinetHighlight"), "Actual menu unlock relocates occupied cabinet and highlights it")
	var unlocked_position := first_box.global_position
	flow._sync_storage_cabinets_to_current_menu()
	check(first_box.global_position == unlocked_position, "Day resync retains player kitchen layout")
	player.global_position = unlocked_position + Vector2(0, 128)
	player.facility_carry_controller.pick_up(first_box)
	flow._sync_storage_cabinets_to_current_menu()
	check(player.is_carrying_facility() and not first_box.visible and first_box.collision_shape.disabled, "Menu sync does not resurrect a box currently being carried")
	player.facility_carry_controller.cancel_carry()
	clear_runtime()
	main.free()
	print("FACILITY REVEAL/PREVIEW: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
