extends "res://tools/playtest/FormalPlayBot.gd"

## Campaign navigation uses the same geometry and complete focus competition
## as the player. A target winning a query against itself is not sufficient.
func frames(count: int) -> void:
	for frame in range(count):
		await tree.process_frame
		simulation_frames += 1
		if simulation_frames % 300 == 0 and heartbeat.is_valid(): heartbeat.call()

func release_all() -> void:
	for action: StringName in InputMap.get_actions():
		if Input.is_action_pressed(action): event(action, false)

func candidates(target: Node2D) -> Array[Dictionary]:
	var poses: Array[Dictionary] = super.candidates(target)
	var all: Array = tree.get_nodes_in_group("pickup_drop_targets")
	var offset: Vector2 = actor.get_interaction_origin_world() - actor.get_sort_origin()
	return poses.filter(func(pose: Dictionary) -> bool:
		var hit: Dictionary = Focus.select_target(actor, all, actor.is_holding_item(), pose.point + offset, pose.aim, actor.interaction_radius, deg_to_rad(actor.interaction_angle_degrees * .5))
		return hit.get("target") == target)

func walk_path(path: PackedVector2Array) -> bool:
	if path.is_empty(): return false
	var cursor := 0
	var still_frames := 0
	var previous: Vector2 = actor.get_sort_origin()
	for tick in range(1800):
		if interrupted.is_valid() and interrupted.call():
			nav_error = "Gameplay changed phase during navigation"
			break
		if tree.paused or actor.is_downed():
			nav_error = "World paused or player downed"
			break
		var at: Vector2 = actor.get_sort_origin()
		while cursor < path.size() and at.distance_to(path[cursor]) < 9: cursor += 1
		if cursor >= path.size():
			release_movement()
			await frames(2)
			return true
		while cursor + 1 < path.size() and clear_segment(at, path[cursor + 1]): cursor += 1
		var offset: Vector2 = path[cursor] - at
		# Do not oscillate along one axis while trying to finish the other.
		var direction := Vector2(signf(offset.x) if absf(offset.x) > 4 else 0, signf(offset.y) if absf(offset.y) > 4 else 0)
		movement(direction)
		await frames(1)
		var moved: float = actor.get_sort_origin().distance_to(previous)
		walk_distance += moved
		still_frames = still_frames + 1 if moved < .1 else 0
		previous = actor.get_sort_origin()
		if still_frames > 20:
			nav_error = "Blocked path edge at %s toward %s" % [at, path[cursor]]
			break
	release_movement()
	return false

func face(target: Node2D) -> bool:
	nav_error = ""
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		nav_error = "Missing or hidden target"
		return false
	# Refresh after night map changes, new cabinets and moving outdoor obstacles.
	var origin: Vector2 = actor.get_sort_origin()
	for retry in range(2):
		if retry: graph_dirty = true
		var poses := candidates(target)
		var tested := 0
		for pose: Dictionary in poses:
			var path := route(pose.point)
			if path.is_empty(): continue
			tested += 1
			if not await walk_path(path):
				if tested >= 3: break
				continue
			movement(pose.aim)
			await frames(1)
			release_movement()
			await frames(2)
			if actor.interaction_controller.get_current_interaction_target() == target:
				log_action("approach", {"target":str(target.get_path()),"from":origin})
				return true
			if tested >= 3: break
	log_action("navigation_incomplete", {"target":str(target.get_path()),"reason":nav_error,"gates":actor.input_gate.blocked_actions})
	return false
