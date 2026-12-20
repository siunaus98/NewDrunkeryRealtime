extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value and not failures.has(message):
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): stop_ticks(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context = Context.new()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	for node in get_nodes_in_group("pickup_drop_targets"):
		if node.name != "CuttingStation": node.queue_free()
	await physics_frame
	var player: CharacterBody2D = main.get_node("Player")
	var cooker: Node2D = main.get_node("CuttingStation")
	var body: CollisionShape2D = player.get_node("CollisionShape2D")
	var offsets: Array[Vector2] = [Vector2(0, -100), Vector2(0, 100), Vector2(-100, 0), Vector2(100, 0)]
	var aims: Array[Vector2] = [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]
	var names: Array[String] = ["above", "below", "left", "right"]
	for i in range(offsets.size()):
		player.global_position = cooker.global_position + offsets[i] - body.position
		player.aim_direction = aims[i]
		await physics_frame
		player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(), player.aim_direction, player.interaction_radius, player.interaction_angle_degrees, player.floor_interaction_radius)
		check(player.interaction_controller.get_current_interaction_target() == cooker, "Facility focus from %s side" % names[i])
		var direct: Dictionary = Focus.select_target(player, [cooker], false, player.get_interaction_origin_world(), player.aim_direction, player.interaction_radius, deg_to_rad(player.interaction_angle_degrees * 0.5))
		check(direct.get("target") == cooker, "Direct interaction query from %s side" % names[i])
	# Near-but-diagonal and half-cell-away positions must not acquire focus just
	# because the facility footprint is large.
	player.global_position = cooker.global_position + Vector2(180, -180) - body.position
	player.aim_direction = Vector2(-1, 1).normalized()
	await physics_frame
	player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(), player.aim_direction, player.interaction_radius, player.interaction_angle_degrees, player.floor_interaction_radius)
	check(player.interaction_controller.get_current_interaction_target() != cooker, "Diagonal half-cell approach does not focus facility")
	player.global_position = cooker.global_position + Vector2(0, -100) - body.position
	player.aim_direction = Vector2.DOWN
	await physics_frame
	check(player._find_movable_facility_target() == cooker, "Facility carry target is found from above")
	player._pick_up_facility(cooker)
	check(player.is_carrying_facility(), "Facility can be picked up from above")
	if player.is_carrying_facility(): player.facility_carry_controller.cancel_carry()
	main.queue_free()
	await process_frame
	if failures.is_empty(): print("PASS: facilities remain interactable from above, below and both sides after enlarged walk footprints.")
	quit(0 if failures.is_empty() else 1)
