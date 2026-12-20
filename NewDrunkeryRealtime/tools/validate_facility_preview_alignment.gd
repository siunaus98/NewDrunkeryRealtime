extends SceneTree

var main: Node
var actor: Node
var controller: RefCounted
var preview: RefCounted
var checks := 0
var failures: Array[String] = []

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

func sprites(node: Node, result: Array[Sprite2D]) -> void:
	if node is Sprite2D and node.texture != null and node.visible: result.append(node)
	for child: Node in node.get_children(): sprites(child, result)

func corners(rect: Rect2) -> Array[Vector2]:
	return [rect.position, rect.position + Vector2(rect.size.x, 0), rect.end, rect.position + Vector2(0, rect.size.y)]

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	actor.queue_redraw()
	for frame in range(3): await process_frame
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/facility_preview"))
	root.get_texture().get_image().save_png("res://../_artifact_work/facility_preview/" + name + ".png")

func tap(action: StringName) -> void:
	for name: StringName in InputMap.get_actions(): Input.action_release(name)
	actor.window_input_focused = true
	actor.movement_input_direction = Vector2.ZERO
	actor.input_gate.blocked_actions.clear()
	actor.interaction_input_suppressed_frame = -100
	actor.set_process(true)
	for frame in range(2): await process_frame
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	Input.action_press(action)
	for frame in range(2): await process_frame
	Input.action_release(action)
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for frame in range(2): await process_frame
	actor.set_process(false)

func validate_sprite_geometry(facility: Node2D, turns: int) -> void:
	var originals: Array[Sprite2D] = []
	sprites(facility, originals)
	var data: Array[Dictionary] = controller.get_sprite_previews()
	check(originals.size() == data.size(), "%s turn %d preserves all visible sprite layers" % [facility.name, turns])
	if originals.size() != data.size(): return
	var anchor: Vector2 = controller.get_placement_position()
	var hand: Node2D = preview.get_hand_preview_root()
	var bounds: Rect2 = preview._get_preview_bounds()
	var hand_scale: float = preview._get_hand_preview_scale(bounds)
	for index in range(data.size()):
		var source: Sprite2D = originals[index]
		var drawing: Transform2D = preview.get_preview_draw_transform(data[index], anchor)
		var hand_sprite: Sprite2D = hand.get_child(index)
		var shape_corners := corners(source.get_rect())
		for local: Vector2 in shape_corners:
			var relative: Vector2 = source.global_transform * local - facility.global_position
			var expected: Vector2 = anchor + relative
			var actual: Vector2 = actor.global_transform * drawing * local
			check(actual.is_equal_approx(expected), "%s turn %d placement matches source corner of %s" % [facility.name, turns, source.name])
			var held_actual: Vector2 = hand_sprite.global_transform * local
			var held_expected: Vector2 = hand.global_position + relative * hand_scale
			check(held_actual.is_equal_approx(held_expected), "%s turn %d held layers stay joined: %s" % [facility.name, turns, source.name])
	# Split textures use different offsets but meet at exactly the same seam.
	if facility.has_node("LowerSprite") and facility.has_node("TopSprite"):
		var lower: Sprite2D = facility.get_node("LowerSprite")
		var upper: Sprite2D = facility.get_node("TopSprite")
		var seam_lower := lower.global_transform * lower.get_rect().position
		var seam_upper := upper.global_transform * (upper.get_rect().position + Vector2(0, upper.get_rect().size.y))
		check(seam_lower.is_equal_approx(seam_upper), "%s source halves share a seam at turn %d" % [facility.name, turns])

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 3})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(8): await process_frame
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	controller = actor.facility_carry_controller
	preview = actor.facility_preview_controller
	for fixture_name in ["TutorialPrepTableA", "CuttingStation", "PlateSink", "FixedBarrelLeftA"]:
		var fixture: Node2D = main.get_node(fixture_name)
		check(controller.pick_up(fixture), "Pick up " + fixture_name)
		for turns in range(4):
			actor.global_position = Vector2(832, 1216) - actor.collision_shape.position
			actor.aim_direction = Vector2.DOWN
			controller.refresh_placement()
			validate_sprite_geometry(fixture, turns)
			if fixture_name == "TutorialPrepTableA":
				check(controller.get_placement_position().is_equal_approx(Vector2(832, 1344)), "Rotated table stays centered on aimed cell")
				await capture("table_turn_%d" % turns)
			check(controller.rotate_carried_facility(), "Rotate " + fixture_name)
		controller.cancel_carry()
	# Reproduce the actual tutorial sequence through K/L/K input and confirm
	# the on-screen target is exactly the committed facility transform.
	var table: Node2D = main.get_node("TutorialPrepTableA")
	# Isolate the input commit from later tutorial objectives and old lesson
	# coordinates while keeping the real full-sized map and actual key route.
	main.get_node("LevelFlowController").tutorial_mode = false
	main.get_node("LevelFlowController").run_context.state = 1
	for fixture: Node in get_nodes_in_group("pickup_drop_targets"):
		if fixture != table and is_instance_valid(fixture): fixture.free()
	table.global_position = Vector2(2112, 1088)
	preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(table)
	await physics_frame
	await process_frame
	actor.global_position = table.global_position + Vector2(-94, -34)
	actor.aim_direction = Vector2.RIGHT
	await tap(&"interact")
	check(actor.get_carried_facility_node() == table, "K input picks up prep table")
	await tap(&"primary_attack")
	check(int(table.get_meta("facility_quarter_turn")) == 1, "L input rotates its complete preview")
	actor.global_position = Vector2(2112, 1216) - actor.collision_shape.position
	actor.aim_direction = Vector2.DOWN
	controller.refresh_placement()
	var expected_position: Vector2 = controller.get_placement_position()
	var expected_layers: Array[Transform2D] = []
	var visible_layers: Array[Sprite2D] = []
	sprites(table, visible_layers)
	for source: Sprite2D in visible_layers:
		var transform := source.global_transform
		transform.origin += expected_position - table.global_position
		expected_layers.append(transform)
	check(controller.can_place_facility(), "Aimed table placement is legal")
	await capture("input_before_place")
	await tap(&"interact")
	check(not actor.is_carrying_facility() and table.global_position.is_equal_approx(expected_position), "K places table at displayed grid target")
	for index in range(visible_layers.size()):
		check(visible_layers[index].global_transform.is_equal_approx(expected_layers[index]), "Placed sprite transform matches placement ghost")
	await capture("input_after_place")
	print("FACILITY PREVIEW ALIGNMENT: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
