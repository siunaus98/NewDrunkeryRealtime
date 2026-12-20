extends SceneTree

const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")
var failures: Array[String] = []
var checks: int = 0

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
	for child: Node in node.get_children():
		stop_ticks(child)

func fixture(kind: String) -> Node2D:
	match kind:
		"sink": return preload("res://Scripts/Kitchen/PlateSink.gd").new()
		"trash": return preload("res://Scripts/Kitchen/TrashBin.gd").new()
		"cabinet": return load("res://Scenes/Restaurant/ingredient_storage_cabinet.tscn").instantiate()
		"barrel": return load("res://Scenes/Restaurant/fixed_barrel_blocker.tscn").instantiate()
		"table":
			var table: Node2D = load("res://Scenes/Restaurant/test_table.tscn").instantiate()
			table.scale = Vector2.ONE * 0.21
			return table
		"lamp":
			var lamp: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
			lamp.facility_type = &"lamp"
			return lamp
		"assembly":
			var station: Node2D = load("res://Scenes/Restaurant/assembly_station.tscn").instantiate()
			station.scale = Vector2.ONE * 0.4
			return station
		_:
			var cooker: Node2D = load("res://Scenes/Restaurant/cooking_station.tscn").instantiate()
			cooker.scale = Vector2.ONE * 0.17
			return cooker

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	for node: Node in get_nodes_in_group("pickup_drop_targets"):
		node.queue_free()
	await physics_frame
	var actor: CharacterBody2D = main.get_node("Player")
	var actor_shape: CollisionShape2D = actor.get_node("CollisionShape2D")
	var map: Node2D = main.get_node("PrototypeMap")
	var at: Vector2 = map.to_global(Vector2(17, 11) * 128.0 + Vector2(64, 64))
	for kind: String in ["cooker", "table", "cabinet", "barrel", "sink", "trash", "lamp", "assembly"]:
		var station := fixture(kind)
		station.position = at
		main.add_child(station)
		stop_ticks(station)
		for turns: int in range(4 if kind != "assembly" else 1):
			if turns > 0:
				Geometry.rotate_facility(station)
			Geometry.refresh_footprint(station)
			await physics_frame
			await physics_frame
			var size := Vector2(Geometry.footprint(station)) * 128.0
			var half := size * 0.5
			var label := "%s rotation %d" % [kind, turns]
			# Check real movement against all live bodies, so an old scaled or
			# rotated collider cannot make the smaller back edge ineffective.
			var old_stop := at - Vector2(0, half.y + 18.0)
			actor.global_position = old_stop - actor_shape.position
			check(not actor.test_move(actor.global_transform, Vector2.DOWN * 14.0), label + ": 14 px closer from above is clear")
			check(actor.test_move(actor.global_transform, Vector2.DOWN * 20.0), label + ": back edge still stops movement")
			for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
				actor.global_position = at + direction * (half + Vector2.ONE * 24.0) - actor_shape.position
				check(actor.test_move(actor.global_transform, -direction * 10.0), label + ": unchanged front/side stopping edge")
			var walk: StaticBody2D = station.get_node("WalkFootprint")
			check(walk.global_scale.is_equal_approx(Vector2.ONE) and is_zero_approx(walk.global_rotation), label + ": unscaled world collision")
			# Preserve interaction from the real contact positions, not from
			# teleported points inside the facility's blocking footprint.
			for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				actor.global_position = at + direction * (half + Vector2.ONE * 22.0) - actor_shape.position
				var candidates: Array = [station, station.rack] if kind == "sink" else [station]
				var result: Dictionary = Focus.select_target(actor, candidates, false, actor.get_interaction_origin_world(), -direction, actor.interaction_radius, deg_to_rad(actor.interaction_angle_degrees * 0.5))
				check(result.get("target") in candidates, label + ": contact interaction remains available")
			if kind == "sink":
				var rack: Node2D = station.rack
				for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					var point := rack.global_position
					if direction.x != 0.0:
						point.x = at.x + direction.x * (half.x + 22.0)
					else:
						point.y = at.y + direction.y * (half.y + 22.0)
					actor.global_position = point - actor_shape.position
					var rack_result: Dictionary = Focus.select_target(actor, [station, rack], false, actor.get_interaction_origin_world(), -direction, actor.interaction_radius, deg_to_rad(actor.interaction_angle_degrees * 0.5))
					# Only the side next to the rack should be reachable; the
					# opposite end of a two-cell station is intentionally too far.
					if rack.global_position.distance_to(point) <= 100.0:
						check(rack_result.get("target") == rack, label + ": clean rack reachable through its own walk body")
		station.free()
		await physics_frame
	# Two adjacent rows leave only a 20 px seam (less than the 40 px player
	# diameter). Attempt to enter that seam using the real movement controller.
	var upper := fixture("cooker")
	upper.position = at
	main.add_child(upper)
	var lower := fixture("cooker")
	lower.position = at + Vector2(0, 128)
	main.add_child(lower)
	for station: Node2D in [upper, lower]:
		stop_ticks(station)
		Geometry.refresh_footprint(station)
	await physics_frame
	await physics_frame
	actor.global_position = at + Vector2(-100, 72) - actor_shape.position
	check(actor.test_move(actor.global_transform, Vector2.RIGHT * 100), "Adjacent rows cannot admit player into the visual seam")
	# The old bottom reach allowed this distant position; the new bottom trim
	# rejects it while preserving all other directions above.
	actor.global_position = at + Vector2(0, 198) - actor_shape.position
	var far_result: Dictionary = Focus.select_target(actor, [upper], false, actor.get_interaction_origin_world(), Vector2.UP, actor.interaction_radius, deg_to_rad(actor.interaction_angle_degrees * 0.5))
	check(far_result.is_empty(), "Distant bottom approach no longer focuses the facility")
	main.queue_free()
	await process_frame
	print("FACILITY WALK INSET: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
