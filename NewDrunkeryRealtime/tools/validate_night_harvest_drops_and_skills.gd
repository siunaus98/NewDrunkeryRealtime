extends "res://tools/validate_conveyor_auto_feed.gd"

const Drops := preload("res://Scripts/Battle/DropSpawnPlacement.gd")
const Catalog := preload("res://Scripts/Facilities/FacilityCatalog.gd")

func press(action: StringName, down: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if down: Input.action_press(action)
	else: Input.action_release(action)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	clear_runtime()
	var flow: Node = main.get_node("LevelFlowController")
	var storage: Node = main.get_node("StorageManager")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	var culture: Node2D = Catalog.create(&"culture")
	culture.position = CENTRE
	main.add_child(culture)
	stop(culture)
	culture.seed = Items.RICE_ID
	culture.stock = 3
	culture.growth = 12.0
	culture._process(80.0)
	check(culture.stock == 3 and is_equal_approx(culture.growth, 12.0), "Night does not grow produce even over multiple growth intervals")
	var before: int = storage.get_stock(Items.RICE_ID)
	player.clear_held_item()
	for i in range(200):
		await process_frame
		if culture.process_hold_interaction(player, 1.0 / 60.0): break
	check(storage.get_stock(Items.RICE_ID) == before + 3 and culture.stock == 0, "Mature night harvest transfers every portion into inventory")
	check(not culture.can_work_now(), "Empty night culture cannot harvest or manufacture produce")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	culture.work_requires_release = false
	culture._process(13.0)
	check(culture.stock == 1, "Existing partial growth resumes normally by day")

	# Real keyboard action path while J remains held: never invoke skills
	# directly, which would miss the former input early-return bug.
	culture.stock = 12
	culture.work_progress = 0.0
	culture.work_requires_release = false
	player.position = CENTRE + Vector2(0, 110)
	player.aim_direction = Vector2.UP
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	player.set_process(true)
	flow.magic_current = 10
	player.skill_controller.small.reset_temporary_state()
	press(&"pickup_drop", true)
	for i in range(12):
		await physics_frame
		await process_frame
	check(culture.work_progress > 0.0, "J actually starts collection through the live focus and input controllers")
	var progress: float = culture.work_progress
	press(&"skill_small", true)
	await settle()
	press(&"skill_small", false)
	check(flow.magic_current == 7 and player.skill_controller.small.buff_remaining > 0.0, "Small skill activates and costs magic during a held interaction")
	check(culture.work_progress > progress, "Casting does not interrupt the held collection progress")
	player.skill_controller.ultimate_energy = 400.0
	press(&"skill_big", true)
	await settle()
	press(&"skill_big", false)
	check(player.skill_controller.big.remaining > 0.0 and player.skill_controller.ultimate_energy < 1.0, "Ultimate activates and consumes energy while interacting")
	press(&"pickup_drop", false)
	await settle()
	player.set_process(false)
	culture.work_progress = 0.0
	check(player.facility_carry_controller.pick_up(culture), "Pick up a real facility for skill input regression")
	flow.magic_current = 10
	player.skill_controller.small.reset_temporary_state()
	await tap(&"skill_small")
	check(flow.magic_current == 7 and player.is_carrying_facility(), "Small skill works while carrying without putting the facility down")
	player.skill_controller.big.reset_temporary_state()
	player.skill_controller.ultimate_energy = 400.0
	await tap(&"skill_big")
	check(player.skill_controller.big.remaining > 0.0 and player.is_carrying_facility(), "Ultimate works without changing carried facility")
	player.facility_carry_controller.cancel_carry()
	player.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	flow.magic_current = 10
	player.skill_controller.small.reset_temporary_state()
	await tap(&"skill_small")
	check(player.get_held_item_id() == Items.PLATE_ID and flow.magic_current == 7, "Casting while holding a plate preserves the item and pays its normal cost")
	player.skill_controller.small.reset_temporary_state()
	flow.magic_current = 0
	await tap(&"skill_small")
	check(player.skill_controller.small.buff_remaining <= 0.0 and flow.magic_current == 0, "Held item does not bypass insufficient magic")
	player.clear_held_item()
	clear_runtime()
	player.position = CENTRE
	await settle()
	var scarabs: Node = main.get_node("ScarabMechanismController")
	var stolen: Array[StringName] = [Items.RICE_ID, Items.EGG_ID, Items.RICE_ID, Items.EGG_ID, Items.RICE_ID, Items.EGG_ID]
	var rice_before: int = scarabs.storage_manager.get_stock(Items.RICE_ID)
	var egg_before: int = scarabs.storage_manager.get_stock(Items.EGG_ID)
	scarabs._spawn_stolen_items(stolen, CENTRE)
	await settle()
	check(get_nodes_in_group("loose_items").is_empty(), "Recovered ingredients do not create pushable piles on scarab defeat")
	check(scarabs.storage_manager.get_stock(Items.RICE_ID) == rice_before + 3 and scarabs.storage_manager.get_stock(Items.EGG_ID) == egg_before + 3, "Scarab returns every stolen portion directly to inventory")
	check(get_nodes_in_group("ingredient_return_flyouts").size() == 2, "Ingredient recovery shows one flying return effect per ingredient type")
	# Legacy exact overlaps must recover, including a pair next to a wall.
	clear_runtime()
	player.position = Vector2(3100, 1600)
	var a := loose(CENTRE + Vector2(0, 6), Items.PLATE_ID)
	var b := loose(CENTRE + Vector2(0, 6), Items.PLATE_ID)
	await settle()
	a._resolve_overlaps()
	b._resolve_overlaps()
	check(a.get_push_center().distance_to(b.get_push_center()) >= 40.0, "Coincident legacy drops separate rather than deadlock their sweeps")
	var start: Vector2 = a.position
	var outward: Vector2 = (a.get_push_center() - b.get_push_center()).normalized()
	a.apply_player_push(outward, 80.0, outward * 336.0, outward * 8.0)
	check(a.position.distance_to(start) > 1.0, "Recovered pile remains pushable")
	clear_runtime()
	var battle: Node = main.get_node("BattleManager")
	battle._spawn_boss_ingredient_drops(Items.SCORPION_CLAW_ID, 3, CENTRE)
	await settle()
	check(get_nodes_in_group("loose_items").size() == 3, "BOSS loose ingredient batch preserves its full quantity")
	clear_runtime()
	# Physically coincident items close to a thin wall need a tangential
	# escape instead of pushing through the wall or into the player.
	var side_wall := StaticBody2D.new()
	side_wall.collision_layer = 16
	side_wall.collision_mask = 0
	side_wall.position = CENTRE + Vector2(-25, 0)
	var side_shape := CollisionShape2D.new()
	var side_box := RectangleShape2D.new()
	side_box.size = Vector2(8, 200)
	side_shape.shape = side_box
	side_wall.add_child(side_shape)
	main.add_child(side_wall)
	a = loose(CENTRE + Vector2(0, 6), Items.PLATE_ID)
	b = loose(CENTRE + Vector2(0, 6), Items.PLATE_ID)
	await settle()
	a._resolve_overlaps()
	b._resolve_overlaps()
	check(a.get_push_center().distance_to(b.get_push_center()) >= 40.0, "Overlapping pair beside a wall has a safe separation route")
	check(a.get_push_center().x >= CENTRE.x - 1.0 and b.get_push_center().x >= CENTRE.x - 1.0, "Overlap recovery does not cross the thin wall")
	side_wall.free()
	clear_runtime()
	var map: Node = main.get_node("PrototypeMap")
	var kitchen: Rect2 = map.get_kitchen_zone_bounds()
	var edge := Vector2(kitchen.position.x + 24.0, kitchen.end.y - 24.0)
	rice_before = scarabs.storage_manager.get_stock(Items.RICE_ID)
	egg_before = scarabs.storage_manager.get_stock(Items.EGG_ID)
	scarabs._spawn_stolen_items(stolen, edge)
	await settle()
	check(get_nodes_in_group("loose_items").is_empty(), "Scarab corner recovery creates no loose pile")
	check(scarabs.storage_manager.get_stock(Items.RICE_ID) == rice_before + 3 and scarabs.storage_manager.get_stock(Items.EGG_ID) == egg_before + 3, "Corner recovery retains every stolen portion")
	clear_runtime()
	# A blocked drop must remain pending, never fall back to the origin inside
	# a body. Once the obstruction is removed it appears automatically.
	var blocker := StaticBody2D.new()
	blocker.collision_layer = 16
	blocker.collision_mask = 0
	blocker.position = CENTRE
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(256, 256)
	collision.shape = rectangle
	blocker.add_child(collision)
	main.add_child(blocker)
	await settle()
	Drops.spawn_batch(main, [Items.RICE_ID], CENTRE, Rect2(CENTRE - Vector2(64, 64), Vector2(128, 128)))
	await settle()
	check(get_nodes_in_group("loose_items").is_empty(), "Fully obstructed area never creates an unsafe fallback drop")
	blocker.free()
	for i in range(24):
		await physics_frame
		await process_frame
	check(get_nodes_in_group("loose_items").size() == 1, "Pending drop is preserved and appears when space becomes available")
	main.queue_free()
	await process_frame
	print("NIGHT HARVEST / DROPS / SKILLS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
