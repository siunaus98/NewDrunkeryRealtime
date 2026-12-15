extends RefCounted

## Drives the running scene through Input. No teleporting, giving items,
## completing orders, advancing timers or replacing the production map.
const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
var tree: SceneTree
var actor: CharacterBody2D
var map: Node
var grid: AStarGrid2D
var graph_dirty := true
var trace: Array[Dictionary] = []
var simulation_frames := 0
var walk_distance := 0.0
var nav_error := ""
var interrupted: Callable
var heartbeat: Callable
const STEP := 32.0
const REGION := Rect2i(-22, -50, 190, 116)

func setup(host: SceneTree, player: CharacterBody2D, world: Node) -> void:
	tree = host
	actor = player
	map = world

func frames(count: int) -> void:
	for frame in range(count):
		await tree.process_frame
		simulation_frames += 1
		if simulation_frames % 600 == 0 and heartbeat.is_valid(): heartbeat.call()

func event(action: StringName, pressed: bool) -> void:
	# Physical keys exercise both event handlers and Input polling, including
	# Space's shared menu-confirm/dash binding. Respect the current profile.
	var events := InputMap.action_get_events(action)
	if events.is_empty(): return
	var input: InputEvent = events[0].duplicate()
	input.pressed = pressed
	Input.parse_input_event(input)
	Input.flush_buffered_events()

func tap(action: StringName, down_frames := 2) -> void:
	event(action, true)
	await frames(down_frames)
	event(action, false)
	await frames(3)

func hold(action: StringName, seconds: float) -> void:
	event(action, true)
	await frames(ceili(seconds * 60))
	event(action, false)
	await frames(3)

func release_movement() -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		if Input.is_action_pressed(action): event(action, false)

func movement(direction: Vector2) -> void:
	var required := {&"move_right": direction.x > .2, &"move_left": direction.x < -.2, &"move_down": direction.y > .2, &"move_up": direction.y < -.2}
	for action: StringName in required:
		if Input.is_action_pressed(action) != required[action]: event(action, required[action])

func log_action(value: String, extra: Dictionary = {}) -> void:
	var focus: Node = actor.interaction_controller.get_current_interaction_target()
	var data := {"frame": simulation_frames, "action": value, "position": actor.position, "held": actor.get_held_item_id(), "state": actor.get_held_item_process_state(), "focus": str(focus.get_path()) if is_instance_valid(focus) else "", "health": actor.combat_controller.current_health}
	data.merge(extra)
	trace.append(data)

func clear_at(at: Vector2) -> bool:
	if not map.is_point_in_playable_area(at, Vector2.ONE * 26): return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = actor.collision_shape.shape
	query.transform = Transform2D(0, at)
	query.collision_mask = 4
	return actor.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func clear_segment(from: Vector2, to: Vector2, recovering := false) -> bool:
	var count := maxi(ceili(from.distance_to(to) / 12), 1)
	for i in range(count + 1):
		if recovering and from.distance_to(from.lerp(to,float(i)/count)) < 32: continue
		if not clear_at(from.lerp(to, float(i) / count)): return false
	return true

func rebuild() -> void:
	grid = AStarGrid2D.new()
	grid.region = REGION
	grid.cell_size = Vector2.ONE * STEP
	grid.offset = Vector2.ONE * 16
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for y in range(REGION.position.y, REGION.end.y):
		for x in range(REGION.position.x, REGION.end.x):
			var cell := Vector2i(x,y)
			grid.set_point_solid(cell, not clear_at(grid.get_point_position(cell)))
	graph_dirty = false

func cell_for(at: Vector2) -> Vector2i:
	return Vector2i(((at - grid.offset) / STEP).round())

func near_cell(at: Vector2, recovering := false) -> Vector2i:
	var center := cell_for(at)
	for ring in range(5):
		for y in range(-ring,ring+1):
			for x in range(-ring,ring+1):
				var cell := center + Vector2i(x,y)
				if grid.is_in_boundsv(cell) and not grid.is_point_solid(cell) and clear_segment(at, grid.get_point_position(cell), recovering): return cell
	return Vector2i(99999,99999)

func route(at: Vector2) -> PackedVector2Array:
	if graph_dirty or grid == null: rebuild()
	var start := near_cell(actor.get_sort_origin(),true)
	var end := near_cell(at)
	if start.x == 99999 or end.x == 99999:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = actor.collision_shape.shape
		query.transform = Transform2D(0,actor.get_sort_origin())
		query.collision_mask = 4
		nav_error = "No connected safe grid point at start/end %s %s; start collisions %s" % [start,end,str(actor.get_world_2d().direct_space_state.intersect_shape(query,8))]
		return PackedVector2Array()
	var result := grid.get_point_path(start,end)
	if result.is_empty(): nav_error = "No grid route %s -> %s" % [start,end]
	if not result.is_empty(): result.append(at)
	return result

func walk_path(path: PackedVector2Array) -> bool:
	if path.is_empty(): return false
	var cursor := 0
	var limit := 0
	var stuck := 0
	var previous := actor.position
	while cursor < path.size() and limit < 900:
		limit += 1
		if interrupted.is_valid() and interrupted.call():
			release_movement()
			nav_error = "Normal gameplay changed phase during task"
			return false
		if tree.paused or actor.is_downed():
			release_movement()
			nav_error = "World paused or actor downed during walk"
			return false
		var offset: Vector2 = path[cursor] - actor.get_sort_origin()
		if offset.length() < 10:
			cursor += 1
			continue
		# Smooth only through currently empty corridors; never skip a corner
		# across fixture bodies, dunes or environment obstacles.
		if cursor + 1 < path.size() and clear_segment(actor.get_sort_origin(), path[cursor+1]): cursor += 1
		offset = path[cursor] - actor.get_sort_origin()
		movement(offset.normalized())
		await frames(1)
		var moved := previous.distance_to(actor.position)
		walk_distance += moved
		stuck = stuck + 1 if moved < .1 else 0
		previous = actor.position
		if stuck > 90:
			release_movement()
			nav_error = "Movement blocked toward %s" % path[cursor]
			return false
	release_movement()
	await frames(2)
	return cursor >= path.size()

func walk_to(at: Vector2) -> bool:
	return await walk_path(route(at))

func rect_for(target: Node2D) -> Rect2:
	if target.has_method("evaluate_pickup_drop_focus") and target.has_method("_get_slot_rect_local"):
		return target._local_rect_to_global(target._get_slot_rect_local(0))
	if target.has_method("get_interaction_focus_rect_global"): return target.get_interaction_focus_rect_global()
	if target.is_in_group("movable_facilities") and target.has_method("get_layout_footprint"): return Geometry.interaction_rect(target)
	if target.has_method("get_interaction_rect_global"): return target.get_interaction_rect_global()
	return Rect2(target.position - Vector2.ONE * 32, Vector2.ONE * 64)

func candidates(target: Node2D) -> Array[Dictionary]:
	if graph_dirty or grid == null: rebuild()
	var bounds := rect_for(target)
	var list: Array[Dictionary] = []
	var body_to_origin: Vector2 = actor.get_interaction_origin_world() - actor.get_sort_origin()
	for side: Vector2 in [Vector2.DOWN,Vector2.RIGHT,Vector2.LEFT,Vector2.UP]:
		for fraction in [.5,.25,.75,.1,.9]:
			for gap in [24.0,42.0,60.0,70.0,76.0,79.0]:
				var point := Vector2(lerpf(bounds.position.x,bounds.end.x,fraction), bounds.end.y+gap)
				if side == Vector2.UP: point.y = bounds.position.y-gap
				elif side.x != 0: point = Vector2(bounds.end.x+gap if side.x > 0 else bounds.position.x-gap, lerpf(bounds.position.y,bounds.end.y,fraction))
				var aim := -side
				var hit := Focus.select_target(actor,[target],actor.is_holding_item(),point + body_to_origin,aim,actor.interaction_radius,deg_to_rad(actor.interaction_angle_degrees * .5))
				if hit.get("target") != target or not clear_at(point): continue
				list.append({"point":point, "aim":aim, "distance": actor.get_sort_origin().distance_squared_to(point)})
	list.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.distance < b.distance)
	return list

func face(target: Node2D) -> bool:
	nav_error = ""
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		nav_error = "Target missing or hidden"
		return false
	var origin: Vector2 = actor.get_sort_origin()
	print("BOT APPROACH: ",target.name," from ",origin)
	var poses := candidates(target)
	var started_frame := simulation_frames
	for pose: Dictionary in poses:
		if simulation_frames-started_frame > 1800:
			nav_error = "Approach exceeded thirty simulated seconds; bot route requires review"
			break
		if interrupted.is_valid() and interrupted.call():
			nav_error = "Normal gameplay changed phase during task"
			return false
		var path := route(pose.point)
		if path.is_empty(): continue
		if not await walk_path(path):
			graph_dirty = true
			continue
		# Facing changes use actual directional movement input too. No aim or
		# focus assignment: the normal player's _update_facing resolves it.
		movement(pose.aim)
		await frames(2)
		release_movement()
		await frames(3)
		if actor.interaction_controller.get_current_interaction_target() == target:
			log_action("approach", {"target":str(target.get_path()), "from":origin})
			return true
		nav_error = "Another target wins focus at reachable pose"
	log_action("approach_failed", {"target":str(target.get_path()), "candidates":poses.size(), "reason":nav_error})
	return false
