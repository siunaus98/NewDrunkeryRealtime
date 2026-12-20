extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
var errors: Array[String] = []
var main: Node
var actor: CharacterBody2D
var map: Node2D
var checks := 0
var ejections := 0
var rejected := 0
var scenarios: Dictionary = {}
var blockers: Array[Node2D] = []

func _initialize() -> void:
	call_deferred("run")

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	# This stress test exercises real collision and carry commits. Disable art
	# so thousands of pickups do not regenerate identical pixel silhouettes;
	# preview rendering is covered by validate_facility_carry_lifecycle.gd.
	if node is Sprite2D:
		node.visible = false
	for child in node.get_children(): stop_ticks(child)

func check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)
		push_error(message)

func cell_center(cell: Vector2i) -> Vector2:
	return map.to_global(Vector2(cell) * 128 + Vector2(64, 64))

func fixture(kind: String) -> Node2D:
	var node: Node2D
	match kind:
		"sink": node = preload("res://Scripts/Kitchen/PlateSink.gd").new()
		"trash": node = preload("res://Scripts/Kitchen/TrashBin.gd").new()
		"cabinet": node = load("res://Scenes/Restaurant/ingredient_storage_cabinet.tscn").instantiate()
		"table":
			node = load("res://Scenes/Restaurant/prep_table.tscn").instantiate()
			node.scale = Vector2.ONE * .21
		"barrel": node = load("res://Scenes/Restaurant/fixed_barrel_blocker.tscn").instantiate()
		"lamp":
			node = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
			node.facility_type = &"lamp"
		_:
			node = load("res://Scenes/Restaurant/cooking_station.tscn").instantiate()
			node.scale = Vector2.ONE * .17
	node.position = cell_center(Vector2i(24, 13))
	main.add_child(node)
	stop_ticks(node)
	Geometry.refresh_footprint(node)
	return node

func add_blocker(cell: Vector2i) -> void:
	var node := fixture("table")
	node.global_position = cell_center(cell)
	blockers.append(node)

func clear_blockers() -> void:
	for node in blockers: node.free()
	blockers.clear()

# Reachability is checked using the real player collision body and movement
# controller, rather than the ejection helper's own 32 px escape heuristic.
# Success means walking at least 256 px away from the drop origin.
func can_walk_out(origin: Vector2) -> bool:
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		actor.global_position = origin
		actor.push_controller.move_with_axis_separation(direction * 256, direction * 200, 200, false)
		if actor.global_position.distance_to(origin + direction * 256) < .01:
			actor.global_position = origin
			return true
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var seen: Dictionary = {Vector2i.ZERO: true}
	var cursor := 0
	while cursor < queue.size() and cursor < 1800:
		var at := queue[cursor]
		cursor += 1
		if Vector2(at).length() * 16 >= 256:
			actor.global_position = origin
			return true
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + direction
			if seen.has(next): continue
			actor.global_position = origin + Vector2(at) * 16
			var before: Vector2 = actor.global_position
			actor.push_controller.move_with_axis_separation(Vector2(direction) * 16, Vector2(direction) * 200, 200, false)
			if actor.global_position.distance_to(before + Vector2(direction) * 16) < .01:
				seen[next] = true
				queue.append(next)
	actor.global_position = origin
	return false

func attempt(node: Node2D, label: String, point: Vector2, aim: Vector2) -> void:
	var controller: RefCounted = actor.facility_carry_controller
	actor.global_position = point - actor.get_node("CollisionShape2D").position
	actor.aim_direction = aim
	if not actor._is_player_position_safe_after_facility_place(actor.global_position): return
	var preview: Dictionary = controller.calculate_placement()
	if not preview.valid:
		rejected += 1
		return
	var before: Vector2 = actor.global_position
	actor._try_place_carried_facility()
	check(not actor.is_carrying_facility(), label + ": green preview must commit")
	if actor.is_carrying_facility(): return
	checks += 1
	scenarios[label] = int(scenarios.get(label, 0)) + 1
	if actor.global_position.distance_to(before) > .1: ejections += 1
	check(actor._is_player_position_safe_after_facility_place(actor.global_position, node), label + ": overlap immediately after drop")
	await physics_frame
	await physics_frame
	check(actor._is_player_position_safe_after_facility_place(actor.global_position), label + ": overlap after physics sync")
	check(can_walk_out(actor.global_position), label + ": player enclosed after legal drop")
	actor._pick_up_facility(node)
	await physics_frame

func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	map = main.get_node("PrototypeMap")
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context = Context.new()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	for node in get_nodes_in_group("pickup_drop_targets"): node.queue_free()
	await physics_frame
	var bounds: Rect2 = map.get_kitchen_zone_bounds()
	print("EDGE DROP bounds: ", bounds)
	var targets: Array[Dictionary] = [
		{"name": "west wall", "cell": Vector2i(9, 12)},
		{"name": "east wall", "cell": Vector2i(26, 12)},
		{"name": "south legal edge", "cell": Vector2i(17, 14)},
		{"name": "north dune wall", "cell": Vector2i(11, 7)},
		{"name": "south west corner", "cell": Vector2i(9, 14)},
		{"name": "south east corner", "cell": Vector2i(26, 14)},
		{"name": "gate side", "cell": Vector2i(16, 7)},
		{"name": "adjacent fixture", "cell": Vector2i(17, 11), "blocks": [Vector2i(19, 11), Vector2i(17, 13)]},
		{"name": "one cell corridor", "cell": Vector2i(17, 11), "blocks": [Vector2i(16, 11), Vector2i(16, 12), Vector2i(19, 11), Vector2i(19, 12)]},
		{"name": "U pocket", "cell": Vector2i(17, 11), "blocks": [Vector2i(16, 11), Vector2i(16, 12), Vector2i(17, 13), Vector2i(18, 13), Vector2i(19, 11), Vector2i(19, 12)]},
		{"name": "closing pocket entrance", "cell": Vector2i(17, 11), "blocks": [Vector2i(16, 11), Vector2i(18, 11), Vector2i(16, 12), Vector2i(18, 12), Vector2i(16, 13), Vector2i(17, 13), Vector2i(18, 13)]},
	]
	for kind: String in ["cooker", "table", "cabinet", "barrel", "sink", "trash", "lamp"]:
		if OS.get_cmdline_user_args().has("--pocket") and kind not in ["cooker", "sink"]: continue
		var node := fixture(kind)
		for turns in range(4):
			if turns > 0:
				Geometry.rotate_facility(node)
				Geometry.refresh_footprint(node)
			for target in targets:
				if OS.get_cmdline_user_args().has("--pocket") and target.name != "closing pocket entrance": continue
				if OS.get_cmdline_user_args().has("--south") and not String(target.name).begins_with("south"): continue
				clear_blockers()
				for cell: Vector2i in target.get("blocks", []): add_blocker(cell)
				actor._pick_up_facility(node)
				await physics_frame
				var footprint: Vector2i = Geometry.footprint(node)
				var center_cell: Vector2i = target.cell + Vector2i(footprint.x / 2, footprint.y / 2)
				for aim: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
					var standing_cell := center_cell - Vector2i(aim)
					for offset: Vector2 in [Vector2(.25, .25), Vector2(127.75, .25), Vector2(.25, 127.75), Vector2(127.75, 127.75), Vector2(64, 64), Vector2(24, 64), Vector2(104, 64), Vector2(64, 24), Vector2(64, 104)]:
						await attempt(node, "%s rotation %d / %s" % [kind, turns, target.name], map.to_global(Vector2(standing_cell) * 128 + offset), aim)
			clear_blockers()
			if actor.is_carrying_facility(): actor.facility_carry_controller.cancel_carry()
		node.free()
		await physics_frame
		print("EDGE DROP progress ", kind, ": ", checks, " drops; ", errors.size(), " failures")
	clear_blockers()
	print("EDGE DROP: ", checks, " legal drops, ", ejections, " ejections, ", rejected, " occupied/illegal previews rejected, ", errors.size(), " failures")
	var report := {"legal_drops": checks, "ejections": ejections, "rejected_previews": rejected, "failures": errors, "scenarios": scenarios}
	var suffix := "_south" if OS.get_cmdline_user_args().has("--south") else ""
	var file := FileAccess.open("res://_artifact_work/facility_edge_drop%s.json" % suffix, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	main.queue_free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
