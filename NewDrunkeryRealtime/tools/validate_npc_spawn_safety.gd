extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Map = preload("res://Scripts/Core/PrototypeMap.gd")
var failures: Array[String] = []
var main: Node
var flow: Node
var controller: Node
var map: Node2D
var player: CharacterBody2D

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.append(message)
		push_error(message)

func settle() -> void:
	for _i in range(5): await physics_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): stop_ticks(child)

func stage_event(id: StringName, day: int) -> void:
	flow.progression_state.day_index = day
	flow.progression_state.events.night_index = day
	flow.progression_state.events.event_id = id
	flow.progression_state.events.resolved = false
	controller.spawned_night = -1
	paused = false
	flow.run_context.state = Context.LevelState.NIGHT_REST
	controller.refresh_night()
	await settle()

func has_safe_body(point: Vector2, radius: float = 46.0) -> bool:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, point)
	query.collision_mask = 1 | 4 | 16
	var merchant: Node = main.get_node_or_null("NightMerchant")
	if merchant is CollisionObject2D:
		query.exclude = [merchant.get_rid()]
	return map.get_world_2d().direct_space_state.intersect_shape(query, 24).is_empty()

func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await settle()
	paused = false
	stop_ticks(main)
	flow = main.get_node("LevelFlowController")
	controller = flow.night_event_controller
	map = main.get_node("PrototypeMap")
	player = main.get_node("Player")
	flow.run_context = Context.new()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	var kitchen: Rect2 = map.get_kitchen_zone_bounds()
	var static_merchant: Node2D = main.get_node("NightMerchant")
	static_merchant.visible = true
	static_merchant.get_node("CollisionShape2D").disabled = false
	await physics_frame
	check(map.is_point_in_battle_zone(static_merchant.global_position), "Static merchant remains in the near battle zone")
	check(has_safe_body(static_merchant.global_position, 58.0), "Static merchant position is clear of player/facility/environment bodies")
	check(static_merchant.global_position.y < kitchen.position.y, "Static merchant stays outside the kitchen floor")
	static_merchant.visible = false
	static_merchant.get_node("CollisionShape2D").disabled = true

	var ids: Array[StringName] = [&"furnace", &"engraver", &"porcelain", &"gambler", &"merchant", &"devil", &"sand_spirit", &"prankster"]
	var seen_positions: Array[Vector2] = []
	for index in range(ids.size()):
		var id: StringName = ids[index]
		await stage_event(id, index + 1)
		seen_positions.clear()
		check(controller.npcs.has(id), "%s creates an NPC" % id)
		if not controller.npcs.has(id): continue
		var visitor: Node2D = controller.npcs[id]
		check(visitor.visible and visitor.global_position.is_finite(), "%s is visible at a finite position" % id)
		check(map.is_point_in_playable_area(visitor.global_position, Vector2(58, 58)), "%s is in playable area" % id)
		var npc_shape := CircleShape2D.new()
		npc_shape.radius = 46.0
		var npc_query := PhysicsShapeQueryParameters2D.new()
		npc_query.shape = npc_shape
		npc_query.transform = Transform2D(0.0, visitor.global_position)
		npc_query.collision_mask = 1 | 4 | 16
		npc_query.exclude = [visitor.get_rid()]
		check(map.get_world_2d().direct_space_state.intersect_shape(npc_query, 24).is_empty(), "%s does not overlap player/facility/environment bodies" % id)
		for other: Vector2 in seen_positions:
			check(visitor.global_position.distance_to(other) >= 170.0, "%s does not overlap another visitor" % id)
		seen_positions.append(visitor.global_position)
		if id not in [&"furnace", &"porcelain", &"repayment"]:
			check(visitor.global_position.y < map.get_region_bounds(&"near").end.y - 220.0, "%s leaves the kitchen gate approach clear" % id)

	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("NPC SPAWN SAFETY: all static and event visitor positions passed.")
	quit(0 if failures.is_empty() else 1)
