extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const PlacementQuery = preload("res://Scripts/Player/FacilityPlacementQuery.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children():
		_stop_ticks(child)

func _run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	_stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context = Context.new()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	var player: CharacterBody2D = main.get_node("Player")
	var map: Node2D = main.get_node("PrototypeMap")
	# Isolate a real kitchen cell while retaining the real map, player and fixture.
	for fixture in get_nodes_in_group("pickup_drop_targets"):
		fixture.queue_free()
	await physics_frame
	var center: Vector2 = map.get_kitchen_zone_bounds().get_center()
	var cell: Vector2i = map.get_cell_for_point(center)
	center = map.to_global(Vector2(cell) * map.tile_size + map.tile_size * 0.5)
	var cooker: Node2D = load("res://Scenes/Restaurant/cooking_station.tscn").instantiate()
	cooker.position = center + Vector2(500, 0)
	cooker.scale = Vector2.ONE * 0.17
	main.add_child(cooker)
	_stop_ticks(cooker)
	var body: CollisionShape2D = player.get_node("CollisionShape2D")
	var obstacle: CollisionShape2D = cooker.get_node("CollisionShape2D")
	var placements := 0
	var overlap_placements := 0
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		for edge_offset in [-44.0, 0.0, 44.0]:
			player.global_position = center + direction * edge_offset - body.position
			player.aim_direction = direction
			if not player.is_carrying_facility():
				player._pick_up_facility(cooker)
			await physics_frame
			var placement: Dictionary = player.facility_carry_controller.calculate_placement()
			if not placement.valid:
				continue
			placements += 1
			if PlacementQuery.would_overlap_player_at(player, cooker, placement.position):
				overlap_placements += 1
			player._try_place_carried_facility()
			_check(not player.is_carrying_facility(), "Clear cutter placement must complete.")
			_check(player._is_player_position_safe_after_facility_place(player.global_position, cooker), "Drop must eject the player from live fixture transforms before physics synchronization.")
			# No physics wait: suction may be consumed immediately after drop.
			player.apply_quicksand_spawn_pull(placement.position, 90.0)
			player._physics_process(1.0 / 60.0)
			_check(not obstacle.shape.collide(obstacle.global_transform, body.shape, body.global_transform), "An immediate quicksand impulse after placing must not enter the cutter.")
			for frame in range(12):
				await physics_frame
				player.apply_quicksand_pull((placement.position - player.global_position).normalized() * 300.0)
				player._physics_process(1.0 / 60.0)
				_check(not obstacle.shape.collide(obstacle.global_transform, body.shape, body.global_transform), "Sustained pull must not embed the player in the cutter edge.")
			var before := player.global_position
			player.push_controller.move_with_axis_separation(-direction * 80.0, -direction * 200.0, 200.0, false)
			_check(player.global_position.distance_to(before) > 79.0, "The player must be able to move away from the cutter after suction.")
			player._pick_up_facility(cooker)
	player.global_position = center - body.position
	player.aim_direction = Vector2.RIGHT
	var controller: RefCounted = player.facility_carry_controller
	var pending: Dictionary = controller.calculate_placement()
	player.global_position = pending.position - body.position
	_check(PlacementQuery.would_overlap_player_at(player, cooker, pending.position), "Overlap detection still uses actual transforms before physics synchronization.")
	player._try_place_carried_facility()
	_check(not player.is_carrying_facility(), "A player-overlapping drop is accepted when the facility target itself is clear.")
	_check(player._is_player_position_safe_after_facility_place(player.global_position, cooker), "An overlapping drop immediately ejects the player to a safe position.")
	overlap_placements += 1
	player._pick_up_facility(cooker)
	# Cancellation also restores collision under a player who walked onto the
	# original cell while carrying; it must use the same immediate recovery.
	var original: Vector2 = controller.get_original_position()
	player.global_position = original - body.position
	controller.cancel_carry()
	_check(player._is_player_position_safe_after_facility_place(player.global_position, cooker), "Cancelling carry must eject a player standing at the original position.")
	# Surround the spawn with a solid block wider than the local search. A
	# successful recovery must search further, never apply an unchecked shove.
	var wall := StaticBody2D.new()
	wall.collision_layer = 4
	wall.position = center
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(600, 600)
	wall_shape.shape = rectangle
	wall.add_child(wall_shape)
	main.add_child(wall)
	await physics_frame
	player.global_position = center - body.position
	_check(player.eject_from_facility_if_needed(cooker), "Crowded spawn finds a safe location beyond the local search radius.")
	_check(player._is_player_position_safe_after_facility_place(player.global_position), "Wide-search recovery is collision free.")
	var before_escape := player.global_position
	var escaped := false
	for direction in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		player.global_position = before_escape
		player.push_controller.move_with_axis_separation(direction * 32.0, direction * 200.0, 200.0, false)
		if player.global_position.distance_to(before_escape) > 31.0: escaped = true
	_check(escaped, "Recovery leaves room to walk instead of landing in a collision pocket.")
	_check(placements > 0, "Fixture must exercise successful placements.")
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: %d cutter placements (%d overlapping player), immediate ejection, cancellation, crowded recovery, suction and walking away." % [placements, overlap_placements])
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)
		push_error(message)
