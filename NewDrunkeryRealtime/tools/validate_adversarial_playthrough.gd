extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
var main: Node
var tutorial: Node
var actor: CharacterBody2D
var flow: Node
var failures: Array[String] = []
var chapter_results: Array[Dictionary] = []
var checks := 0
var chapter := ""
var test_seed: int = 20261126

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		var full := chapter + ": " + message
		failures.append(full)
		push_error(full)

func settle() -> void:
	await process_frame
	await physics_frame
	await physics_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func hold(id: StringName, state: StringName = &"") -> void:
	actor.clear_held_item()
	actor.pick_up_item(id, Items.get_item_texture(id), state)

func drop_and_retake() -> void:
	var id: StringName = actor.get_held_item_id()
	var payload: Dictionary = actor.get_held_item_payload()
	var state: StringName = actor.get_held_item_process_state()
	if id == Items.SEASONING_BOX_ID or Items.is_ingredient(id) and not Items.is_raw_state(state):
		var loose_before := get_nodes_in_group("loose_items").size()
		actor.interaction_controller._drop_held_item_on_ground(Vector2.RIGHT)
		check(actor.get_held_item_id() == id and actor.get_held_item_process_state() == state and actor.get_held_item_payload() == payload, "Prepared ingredient floor rejection preserves held food")
		check(get_nodes_in_group("loose_items").size() == loose_before, "Prepared ingredient floor rejection creates no loose item")
		return
	actor.interaction_controller._drop_held_item_on_ground(Vector2.RIGHT)
	check(not actor.is_holding_item(), "Dropping releases hands")
	var found: Node
	for loose: Node in get_nodes_in_group("loose_items"):
		if not loose.is_queued_for_deletion() and loose.item_id == id:
			found = loose
	check(found != null and found.take_item_to_player(actor), "Dropped item can be recovered")
	check(actor.get_held_item_id() == id and actor.get_held_item_payload() == payload, "Drop preserves item and plate payload")

func assert_walkable() -> void:
	var origin := actor.global_position
	var escaped := false
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		actor.global_position = origin
		actor.push_controller.move_with_axis_separation(direction * 128, direction * 200, 200, false)
		if actor.global_position.distance_to(origin) > 48: escaped = true
	actor.global_position = origin
	check(actor._is_player_position_safe_after_facility_place(origin), "Player body is outside all fixtures")
	check(escaped, "Player can walk away after chapter spawn/reset")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="): test_seed = argument.trim_prefix("--seed=").to_int()
	seed(test_seed)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 0})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	paused = false
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	for lesson: int in range(12):
		chapter = "%02d %s" % [lesson + 1, tutorial.TITLES[lesson]]
		var before_checks := checks
		var before_failures := failures.size()
		tutorial.step = lesson
		tutorial._reset_practice()
		await settle()
		stop_ticks(main)
		# Incorrect inputs cannot advance a fresh exercise.
		tutorial.advance()
		check(tutorial.step == lesson, "Advance rejects incomplete objective")
		# Occupy each newly revealed facility's intended cell during setup.
		for key: String in tutorial.LAYOUTS[lesson]:
			var fixture: Node2D = main.get_node_or_null(key)
			if not fixture.is_in_group("movable_facilities") and not fixture.is_in_group("assembly_stations"): continue
			actor.global_position = fixture.global_position - actor.get_node("CollisionShape2D").position
			tutorial._build_lesson_map()
			# Production resolves overlaps after all chapter actors are built.
			tutorial._ensure_spawn_escape()
			await settle()
			assert_walkable()
		actor.global_position = Vector2(576, 1088)
		var counter: Node = main.get_node_or_null("TestServingCounter")
		match lesson:
			0:
				var station: Node = main.get_node("CuttingStation")
				hold(Items.VEG_LEAF_ID)
				check(station.receive_item_from_player(actor), "Ingredient accepts before guide")
				check(station.take_item_to_player(actor), "Unfinished cutting can be withdrawn")
				check(station.receive_item_from_player(actor), "Withdrawn raw food can be returned")
				for tap in range(30): station.interact_with_player(actor)
				station.take_item_to_player(actor)
				drop_and_retake()
				var assembly: Node = main.get_node("AssemblyStation")
				assembly.receive_item_from_player(actor)
				check(not assembly.interact_with_player(actor), "Early tutorial blocks combining an incomplete recipe")
				check(assembly.stored_items.size() == 1 and assembly.stored_items[0].item_id == Items.VEG_LEAF_ID and tutorial.lesson_body.text.contains("两份"), "Blocked combination preserves ingredient and explains required portions")
				tutorial._reset_practice()
				check(assembly.stored_items.is_empty() and not actor.is_holding_item(), "Reset recovers from wrong recipe")
				# Make the correct dish, then pick it up before the guide advances.
				for portion in range(2):
					hold(Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
					assembly.receive_item_from_player(actor)
				assembly.interact_with_player(actor)
				actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
				check(assembly.take_item_to_player(actor), "Early plating is a legal world interaction")
				tutorial._update_objectives()
				check(tutorial.ready_to_advance, "First lesson remembers completed dish after player picks it up")
				tutorial.advance()
				check(tutorial.step == 1 and actor.get_held_item_id() == Items.DISH_CRISP_PLATE_ID, "Early plated dish survives transition to guest lesson")
				check(assembly.stored_items.is_empty(), "Transition does not duplicate a dish already held by player")
				actor.interaction_controller._drop_held_item_on_ground(Vector2.RIGHT)
				tutorial.info_page = 2
				flow.order_manager.take_order_at_slot(1, actor)
				tutorial._update_objectives()
				var loose_dish: Node = tutorial._find_dish_target(Items.DISH_CRISP_PLATE_ID, "AssemblyStation")
				check(loose_dish.is_in_group("loose_items") and tutorial.highlight_nodes.has(loose_dish), "Guest lesson guide follows previously dropped dish")
				tutorial.step = lesson
			1, 3, 4, 5:
				counter.focused_slot_index = 0
				var id: StringName = Items.DRINK_OASIS_WINE_ID if lesson == 3 else Items.DISH_CRISP_PLATE_ID
				var prepared: Dictionary = tutorial._prepared_dish(id)
				actor.pick_up_item(id, Items.get_item_texture(id), &"", prepared.recipe_signature, {} if Items.is_drink(id) else {"uses_plate": true})
				check(not counter.receive_item_from_player(actor) and actor.get_held_item_id() == id, "Premature serving preserves held dish")
				drop_and_retake()
				flow.order_manager.take_order_at_slot(1, actor)
				hold(Items.DISH_ROYAL_ROAST_PLATE_ID)
				var active_before: int = flow.order_manager.get_active_orders().size()
				for repeat in range(10):
					check(not counter.receive_item_from_player(actor), "Wrong dish is rejected safely")
				check(actor.get_held_item_id() == Items.DISH_ROYAL_ROAST_PLATE_ID and flow.order_manager.get_active_orders().size() == active_before, "Wrong serving consumes neither item nor order")
				actor.clear_held_item()
				if lesson == 5:
					main.get_node("TutorialMainTable").take_item_to_player(actor)
					check(not counter.receive_item_from_player(actor), "Future elite course cannot skip wine and side")
					drop_and_retake()
					main.get_node("TutorialMainTable").receive_item_from_player(actor)
			2:
				var roast: Node = main.get_node("BakeCooker")
				hold(Items.RICE_ID)
				roast.receive_item_from_player(actor)
				for frame in range(1000): roast._process(0.1)
				check(roast.item_process_state == Items.PROCESS_STATE_BURNT and roast.take_item_to_player(actor), "Overcooking is recoverable and not an input lock")
				drop_and_retake()
			6:
				main.get_node("NightMerchant").interact_with_player(actor)
				check(paused, "Shop pauses world")
				for page: int in range(4):
					flow.night_shop_controller.selected_shop_category_index = page
					tutorial._process(0.01)
				flow._close_night_shop_overlay()
				check(not paused and tutorial.visited.size() == 4, "Browsing and cancellation restore tutorial control")
			7:
				var forage: Node = tutorial.forage
				actor.global_position = forage.global_position + Vector2(0, 80)
				for repeat in range(10):
					check(forage.interact_with_player(actor), "Interrupted forage restarts")
					forage.process_hold_interaction(actor, 0.5)
					forage.cancel_interaction(actor)
					check(not forage.should_lock_player_movement(actor) and not forage.is_queued_for_deletion(), "Cancel releases player without consuming point")
				forage.interact_with_player(actor)
				forage.process_hold_interaction(actor, 4)
				var options: int = forage.active_options.size()
				forage._process(90)
				check(forage.active_options.size() == options and options > 0, "Harvest choice has no hidden timeout")
				forage.cancel_interaction(actor)
			8:
				actor.combat_controller.current_health = 1
				actor.take_damage(99999)
				tutorial._reset_practice()
				check(not actor.is_downed() and actor.combat_controller.current_health == actor.get_current_max_health(), "Reset during knockdown restores control and health")
			9:
				actor.fill_ultimate_energy()
				check(actor.skill_controller.try_activate_big(), "Out-of-order ultimate activation is safe")
				tutorial._reset_practice()
				check(not actor.skill_controller.is_big_skill_buff_active() and not tutorial.ready_to_advance, "Reset clears early ultimate and objectives")
			10, 11:
				check(not tutorial.ready_to_advance, "Night/Boss explanations require reading pages")
		# Rotation followed by retry must release the carried fixture and restore collisions.
		actor.clear_held_item()
		var movable: Node2D = main.get_node("CuttingStation")
		check(actor.facility_carry_controller.pick_up(movable), "Tutorial fixture can be carried")
		for turn in range(4): actor.facility_carry_controller.rotate_carried_facility()
		tutorial._reset_practice()
		check(not actor.is_carrying_facility() and movable.visible and not movable.has_meta("facility_carrier"), "Retry while carrying restores fixture")
		await settle()
		stop_ticks(main)
		assert_walkable()
		chapter_results.append({"chapter": chapter, "checks": checks - before_checks, "failures": failures.size() - before_failures})
		print("ADVERSARIAL CHAPTER ", chapter_results.back())
	main.queue_free()
	await process_frame
	# An actual run after tutorial must not inherit tutorial inventory or skills.
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	paused = false
	flow = main.get_node("LevelFlowController")
	actor = main.get_node("Player")
	chapter = "actual service"
	check(not flow.tutorial_mode and flow.progression_state.gold == 12, "Tutorial does not contaminate actual run")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.progression_state.day_index = 0
	flow._refresh_order_groups_for_current_day()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	flow._enter_prepare_phase()
	flow._start_wave_phase()
	# Seeded off-guide actions at kitchen edges: movement, interact, pickup and rotation.
	var rng := RandomNumberGenerator.new()
	rng.seed = test_seed
	var bounds: Rect2 = main.get_node("PrototypeMap").get_kitchen_zone_bounds()
	var points: Array[Vector2] = [bounds.position + Vector2(24,24), Vector2(bounds.end.x - 24,bounds.position.y + 24), bounds.end - Vector2(24,24), Vector2(bounds.position.x + 24,bounds.end.y - 24)]
	for i: int in range(400):
		if i % 40 == 0:
			actor.global_position = points[(i / 40) % points.size()] - actor.get_node("CollisionShape2D").position
		var direction := Vector2.RIGHT.rotated(rng.randi_range(0, 7) * PI / 4)
		actor.aim_direction = direction
		actor.push_controller.move_with_axis_separation(direction * 8, direction * 200, 200, false)
		actor.interaction_controller.update_current_interaction_target(actor.get_interaction_origin_world(), direction, actor.interaction_radius, actor.interaction_angle_degrees, actor.floor_interaction_radius)
		match rng.randi_range(0, 3):
			0: actor.interaction_controller.handle_pickup_drop(direction)
			1: actor.interaction_controller.handle_interact()
			2: actor.facility_carry_controller.rotate_carried_facility()
			3:
				if actor.is_carrying_facility(): actor.facility_carry_controller.cancel_carry()
		check(bounds.grow(128).has_point(actor.get_sort_origin()), "Edge inputs stay within kitchen world bounds")
		if i % 20 == 0: await physics_frame
	if actor.is_carrying_facility(): actor.facility_carry_controller.cancel_carry()
	var output := FileAccess.open("res://_artifact_work/adversarial_playthrough_%d.json" % test_seed, FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks": checks, "failures": failures, "chapters": chapter_results}, "\t"))
	print("ADVERSARIAL PLAYTHROUGH: ", checks, " checks, ", failures.size(), " failures")
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
