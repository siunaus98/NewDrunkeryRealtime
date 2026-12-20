extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Safety = preload("res://Scripts/Tutorial/TutorialSpawnSafety.gd")
var main: Node
var actor: Node
var tutorial: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void: call_deferred("run")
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
func hold(id: StringName, state: StringName = &"") -> void:
	actor.clear_held_item()
	actor.pick_up_item(id, Items.get_item_texture(id), state)
	tutorial._update_objectives()

func tap(action: StringName) -> void:
	for action_name: StringName in InputMap.get_actions(): Input.action_release(action_name)
	actor.input_gate.blocked_actions.clear()
	actor.interaction_input_suppressed_frame = -999
	actor.window_input_focused = true
	actor.set_process(true)
	for frame in range(3):
		await process_frame
		await physics_frame
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	Input.action_press(action)
	for frame in range(3):
		await process_frame
		await physics_frame
	Input.action_release(action)
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for frame in range(3):
		await process_frame
		await physics_frame
	actor.set_process(false)

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	tutorial._update_tutorial_camera()
	tutorial._update_highlights()
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/tutorial_spawn_safety"))
	root.get_texture().get_image().save_png("res://../_artifact_work/tutorial_spawn_safety/" + name + ".png")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 2})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	tutorial = main.get_node("TutorialController")
	var a: Node = main.get_node("TutorialPrepTableA")
	var b: Node = main.get_node("TutorialPrepTableB")
	tutorial.events.merge({&"layout_pickup":true, &"layout_rotate":true, &"layout_place":true})
	var bake: Node = main.get_node("BakeCooker")
	var bin: Node = main.get_node("TrashBin")
	hold(Items.RICE_ID)
	check(bake.receive_item_from_player(actor), "Roast station accepts raw retry ingredient")
	for frame in range(1000): bake._process(.1)
	tutorial._update_objectives()
	check(bake.item_process_state == Items.PROCESS_STATE_BURNT and tutorial.highlight_nodes.has(bake) and tutorial.lesson_body.text.contains("取走"), "Burnt roast highlights station and explains removal")
	actor.global_position = bake.global_position + Vector2(88, 0) - actor.collision_shape.position
	actor.aim_direction = Vector2.LEFT
	await tap(&"pickup_drop")
	tutorial._update_objectives()
	check(actor.get_held_item_process_state() == Items.PROCESS_STATE_BURNT and not bake.has_item, "Real J takes burnt roast off station")
	check(tutorial.highlight_nodes.has(bin) and tutorial.lesson_body.text.contains("垃圾桶"), "Holding burnt food highlights trash bin instead of ingredient stock")
	# A remembered successful pickup must not prevent a fresh roast after disposal.
	tutorial.events[&"roast_taken"] = true
	tutorial._update_objectives()
	check(not tutorial.events.has(&"roast_taken") and not tutorial.ready_to_advance, "Burn recovery clears stale roast pickup progress")
	actor.global_position = bin.global_position + Vector2(0, -92) - actor.collision_shape.position
	actor.aim_direction = Vector2.DOWN
	await tap(&"pickup_drop")
	tutorial._update_objectives()
	check(not actor.is_holding_item(), "Real J disposes burnt ingredient in trash bin")
	check(tutorial.highlight_nodes.has(main.get_node("StorageCabinetGoldenWheat")) and tutorial.lesson_body.text.contains("全熟"), "Disposal returns guide to fresh roast attempt without resetting lesson")
	var cabinet: Node = main.get_node("StorageCabinetGoldenWheat")
	actor.global_position = cabinet.global_position + Vector2(0, 88) - actor.collision_shape.position
	actor.aim_direction = Vector2.UP
	await tap(&"pickup_drop")
	check(actor.get_held_item_id() == Items.RICE_ID, "Real J takes new raw ingredient for roast retry")
	actor.global_position = bake.global_position + Vector2(88, 0) - actor.collision_shape.position
	actor.aim_direction = Vector2.LEFT
	await tap(&"pickup_drop")
	for frame in range(1000):
		if bake.item_process_state == Items.PROCESS_STATE_ROAST_WELL: break
		bake._process(.1)
	await tap(&"pickup_drop")
	tutorial._update_objectives()
	check(actor.get_held_item_process_state() == Items.PROCESS_STATE_ROAST_WELL and tutorial.events.has(&"roast_taken"), "Roast retry reaches well-done pickup through real J input")
	check(a.receive_item_from_player(actor), "Retried roast can be stored on prep table")
	a.reset_state()
	tutorial.events.erase(&"roast_taken")
	hold(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL)
	actor.global_position = Vector2(3008, 1216)
	actor.aim_direction = Vector2.RIGHT
	await tap(&"pickup_drop")
	check(actor.is_holding_item() and get_nodes_in_group("loose_items").is_empty(), "Real J input refuses to drop roasted ingredient on ground")
	hold(Items.SEASONING_BOX_ID)
	await tap(&"pickup_drop")
	check(actor.is_holding_item() and get_nodes_in_group("loose_items").is_empty(), "Real J input also refuses to drop seasoning on ground")
	tutorial._update_objectives()
	check(not tutorial.ready_to_advance, "Empty hands after taking both items cannot complete storage")
	check(tutorial.lesson_body.text.contains("取回"), "Ground drop directs player to recover the ingredient")
	hold(Items.SEASONING_BOX_ID)
	check(b.receive_item_from_player(actor), "Store ground seasoning on table")
	tutorial._update_objectives()
	check(not tutorial.ready_to_advance, "Only seasoning on table cannot substitute for roasted ingredient")
	hold(Items.RICE_ID, Items.PROCESS_STATE_ROAST_MEDIUM)
	check(a.receive_item_from_player(actor), "Table accepts wrong maturity for negative test")
	tutorial._update_objectives()
	check(not tutorial.ready_to_advance, "Wrong roast maturity on table cannot satisfy lesson")
	a.reset_state()
	hold(Items.RICE_ID, Items.PROCESS_STATE_ROAST_WELL)
	check(a.receive_item_from_player(actor), "Store correctly roasted ingredient")
	tutorial._update_objectives()
	check(tutorial.ready_to_advance, "Both correct items simultaneously on prep tables complete lesson")
	check(b.take_item_to_player(actor), "Pick stored item back up")
	tutorial._update_objectives()
	check(not tutorial.ready_to_advance, "Taking item off table revokes completion before transition")
	actor.clear_held_item()
	# A sealed pocket near the map edge: the player does not overlap any
	# fixture, but cannot escape when the newly appearing barrel closes it.
	var barrel_home: Vector2 = tutorial.CONTINUOUS_LAYOUT.FixedBarrelLeftA
	# Two tables form the bottom; the grinder and cabinet form the sides.
	# None overlaps the reserved two-cell barrel footprint above the pocket.
	a.position = barrel_home + Vector2(-64, 208)
	b.position = barrel_home + Vector2(64, 208)
	main.get_node("GrindCooker").position = barrel_home + Vector2(-192, 96)
	main.get_node("StorageCabinetSunnyBerry").position = barrel_home + Vector2(192, 96)
	for node: Node in tutorial.lesson_nodes:
		if node.is_in_group("movable_facilities"): preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(node)
	actor.global_position = barrel_home + Vector2(0, 168) - actor.collision_shape.position
	var before: Vector2 = actor.global_position
	await capture("before_barrel_spawn")
	tutorial._skip_to_next()
	await settle()
	stop_ticks(main)
	check(tutorial.step == 3 and main.has_node("FixedBarrelLeftA") and not main.has_node("RecipeBook"), "Next lesson spawns only the teaching barrel")
	check(actor.global_position != before, "Barrel spawn moves player out of the enclosed pocket")
	check(actor._is_player_position_safe_after_facility_place(actor.global_position), "Relocated player clears all live physics blockers")
	check(a.position == barrel_home + Vector2(-64, 208) and b.position == barrel_home + Vector2(64, 208), "Spawn rescue retains unrelated player-placed tables")
	await capture("after_barrel_spawn")
	actor.window_input_focused = true
	actor.set_physics_process(true)
	var moved := false
	for action: StringName in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		var from: Vector2 = actor.global_position
		Input.action_press(action)
		for frame in range(12): await physics_frame
		Input.action_release(action)
		if actor.global_position.distance_to(from) > 30:
			moved = true
			break
	actor.set_physics_process(false)
	check(moved, "Actual WASD movement works after barrel-spawn rescue")
	var safe_position: Vector2 = actor.global_position
	check(Safety.ensure_connected(actor, main, tutorial.lesson_bounds) and actor.global_position == safe_position, "Connected safe position is stable on recheck")
	# Direct overlap with a just-created body must be detected in the same
	# frame, before awaiting physics synchronization.
	var obstacle := StaticBody2D.new()
	obstacle.collision_layer = 4
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(128, 128)
	shape.shape = rectangle
	obstacle.add_child(shape)
	main.add_child(obstacle)
	obstacle.global_position = actor.get_sort_origin()
	before = actor.global_position
	check(Safety.ensure_connected(actor, main, tutorial.lesson_bounds) and actor.global_position != before, "New body collision works before physics-server sync")
	await settle()
	check(actor._is_player_position_safe_after_facility_place(actor.global_position), "Same-frame spawn relocation remains safe after sync")
	obstacle.free()
	# Presence scripts may enable a collider after the initial chapter build.
	var later := StaticBody2D.new()
	later.collision_layer = 4
	var later_shape := CollisionShape2D.new()
	later_shape.shape = rectangle
	later_shape.disabled = true
	later.add_child(later_shape)
	main.add_child(later)
	later.global_position = actor.get_sort_origin()
	tutorial._ensure_spawn_escape()
	before = actor.global_position
	later_shape.disabled = false
	await process_frame
	await physics_frame
	await process_frame
	await settle()
	check(actor.global_position != before and actor._is_player_position_safe_after_facility_place(actor.global_position), "Delayed presence collider is covered by post-sync spawn check")
	later.free()
	# A wider sealed room: no direct overlap, and several steps are possible,
	# yet all routes back to the main floor are blocked by the last wall.
	var walls: Array[Node] = []
	var room_center := Vector2(3136, 1344)
	for entry in [[Vector2(-160, 0), Vector2(128, 448)], [Vector2(160, 0), Vector2(128, 448)], [Vector2(0, -160), Vector2(448, 128)], [Vector2(0, 160), Vector2(448, 128)]]:
		var wall := StaticBody2D.new()
		wall.collision_layer = 4
		var collision := CollisionShape2D.new()
		var wall_shape := RectangleShape2D.new()
		wall_shape.size = entry[1]
		collision.shape = wall_shape
		wall.add_child(collision)
		main.add_child(wall)
		wall.position = room_center + entry[0]
		walls.append(wall)
	actor.global_position = room_center - actor.collision_shape.position
	await settle()
	check(actor._is_player_position_safe_after_facility_place(actor.global_position), "Sealed-room reproduction starts without direct overlap")
	before = actor.global_position
	check(Safety.ensure_connected(actor, main, tutorial.lesson_bounds) and actor.global_position.distance_to(before) > 100, "Spawn check rejects a sealed room despite local movement space")
	for wall: Node in walls: wall.free()
	print("TUTORIAL STORAGE AND SPAWN: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)
