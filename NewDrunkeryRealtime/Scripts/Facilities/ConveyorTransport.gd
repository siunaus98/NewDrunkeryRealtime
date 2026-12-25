extends RefCounted

const Upgrades = preload("res://Scripts/Progression/FacilityUpgradeDefs.gd")

const CELL := 128.0
const Aura = preload("res://Scripts/Core/SupportFacilityAuraQuery.gd")
const Geometry = preload("res://Scripts/Core/InteractionGeometry.gd")

static func rect(belt: Node2D) -> Rect2:
	return Rect2(belt.global_position - Vector2(belt.get_layout_footprint()) * CELL * .5, Vector2(belt.get_layout_footprint()) * CELL)

static func direction(belt: Node2D) -> Vector2:
	return Vector2.RIGHT.rotated(belt.direction_quarter_turn * PI * .5).round()

static func active(belt: Node) -> bool:
	return is_instance_valid(belt) and not belt.is_queued_for_deletion() and belt.is_visible_in_tree() and not belt.is_carried

static func has_items_on_belt(belt: Node2D) -> bool:
	if not active(belt):
		return false
	var bounds := rect(belt)
	for item: Node2D in belt.get_tree().get_nodes_in_group("loose_items"):
		if not is_instance_valid(item) or item.is_queued_for_deletion() or not item.is_visible_in_tree():
			continue
		var state: Dictionary = item.get("conveyor_transport_state") if item.get("conveyor_transport_state") is Dictionary else {}
		var reference: WeakRef = state.get("belt")
		if reference != null and reference.get_ref() == belt:
			return true
		if bounds.has_point(item.global_position):
			return true
	return false

## Read-only manual placement query shared by prompts and J input. Search
## nearest to the player's facing point, downstream first on a tie. Never
## push existing cargo or clamp a rejected point outside the belt/map.
static func find_drop_position(belt: Node2D, carrier: Node2D) -> Dictionary:
	if not active(belt) or not carrier.is_holding_item():
		return {}
	var bounds := rect(belt).grow(-24.0)
	var origin: Vector2 = carrier.get_interaction_origin_world() if carrier.has_method("get_interaction_origin_world") else carrier.global_position
	var aim: Vector2 = carrier.get_aim_direction_world() if carrier.has_method("get_aim_direction_world") else (belt.global_position - origin).normalized()
	var desired := (origin + aim * 64.0).clamp(bounds.position, bounds.end)
	var forward := direction(belt)
	var candidates: Array[Vector2] = [desired]
	# The whole belt is usable, including both sides of its centre line.
	for y in range(int(ceil(bounds.size.y / 8.0)) + 1):
		for x in range(int(ceil(bounds.size.x / 8.0)) + 1):
			candidates.append((bounds.position + Vector2(x, y) * 8.0).clamp(bounds.position, bounds.end))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var da := desired.distance_squared_to(a)
		var db := desired.distance_squared_to(b)
		if not is_equal_approx(da, db): return da < db
		return (a - desired).dot(forward) > (b - desired).dot(forward))
	var shape := CircleShape2D.new()
	shape.radius = 24.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1 | 2 | 4 | 8 | 16
	# The belt itself is a floor surface; all units and other obstacles remain
	# blocking, including the player who is trying to put something down.
	var excluded: Array[RID] = []
	var pending: Array[Node] = [belt]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is CollisionObject2D: excluded.append(node.get_rid())
		pending.append_array(node.get_children())
	query.exclude = excluded
	var map: Node = carrier.get_prototype_map_node() if carrier.has_method("get_prototype_map_node") else null
	for at: Vector2 in candidates:
		if map != null and not map.is_point_in_playable_area(at + Vector2(0, -6), Vector2.ONE * 24.0): continue
		query.transform = Transform2D(0, at + Vector2(0, -6))
		if belt.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			return {"position": at}
	return {}

## Push only loose items that are actually in the next swept contact of a
## transported cargo. The obstacle uses a bounded, collision-tested displacement;
## no velocity impulse or player input is introduced.
static func clear_side_obstacles(source: Node2D, motion: Vector2) -> void:
	if motion.length_squared() <= 0.000001 or not is_instance_valid(source) or source.is_queued_for_deletion():
		return
	var state: Dictionary = source.get("conveyor_transport_state") if source.get("conveyor_transport_state") is Dictionary else {}
	var reference: WeakRef = state.get("belt")
	var belt: Node2D = reference.get_ref() if reference != null else null
	if not active(belt) or not is_instance_valid(source.get("collision_shape")):
		return
	var forward := direction(belt)
	var side := forward.orthogonal()
	var belts := source.get_tree().get_nodes_in_group("conveyor_facilities")
	var source_center: Vector2 = source.get_push_center()
	var sweep_end := source_center + motion
	var source_radius := float(source.get_push_radius())
	for obstacle: Node2D in source.get_tree().get_nodes_in_group("loose_items"):
		if not is_instance_valid(obstacle) or obstacle == source or obstacle.is_queued_for_deletion():
			continue
		if not obstacle.has_method("apply_conveyor_obstacle_motion"):
			continue
		var obstacle_center: Vector2 = obstacle.get_push_center()
		var obstacle_radius: float = float(obstacle.get_push_radius())
		# A cargo on any belt is a queue member. It must remain on the belt
		# centreline and is handled by normal conveyor ordering instead.
		var on_belt := false
		for candidate_belt: Node2D in belts:
			if active(candidate_belt) and rect(candidate_belt).has_point(obstacle_center):
				on_belt = true
				break
		if on_belt:
			continue
		# Only react to an actual swept contact. Nearby objects must never be
		# pulled toward a belt merely because they are on the same side.
		var closest := Geometry.closest_point_on_segment(obstacle_center, source_center, sweep_end)
		if obstacle_center.distance_to(closest) > source_radius + obstacle_radius + 0.5:
			continue
		if (obstacle_center - source_center).dot(motion) <= 0.0:
			continue
		# A wall or another unit between the two items must not transmit force.
		var sight := PhysicsRayQueryParameters2D.create(source_center, obstacle_center, 1 | 8 | 16)
		sight.exclude = [source.get_rid()]
		var hit := source.get_world_2d().direct_space_state.intersect_ray(sight)
		if not hit.is_empty() and hit.get("collider") != obstacle:
			continue
		var offset := (obstacle_center - belt.global_position).dot(side)
		if absf(offset) <= obstacle_radius * 0.65:
			continue
		var side_sign := signf(offset)
		var outward := side * side_sign
		var attempts: Array[Vector2] = [(forward + outward).normalized() * motion.length(), outward * motion.length(), forward * motion.length()]
		for attempt: Vector2 in attempts:
			if attempt.length_squared() <= 0.000001:
				continue
			if obstacle.apply_conveyor_obstacle_motion(attempt):
				break


static func successor(belt: Node2D, belts: Array) -> Node2D:
	var forward := direction(belt)
	var bounds := rect(belt)
	var probe := belt.global_position + forward * (absf(forward.x) * bounds.size.x + absf(forward.y) * bounds.size.y) * .5 + forward * 2
	for next: Node2D in belts:
		if next != belt and active(next) and rect(next).has_point(probe) and direction(next).dot(forward) > -.99: return next
	# A perpendicular belt can begin beside the final cell rather than beyond
	# the outlet. Turn at that cell's centre; never project cargo off the map
	# merely to reach a diagonally offset belt's centre line.
	var end_cell := belt.global_position + forward * (_half_length(belt) - CELL * .5)
	for next: Node2D in belts:
		if next == belt or not active(next) or absf(direction(next).dot(forward)) > .01:
			continue
		var next_forward := direction(next)
		var start_cell := next.global_position - next_forward * (_half_length(next) - CELL * .5)
		if (start_cell - end_cell).is_equal_approx(next_forward * CELL):
			return next
	return null

static func _half_length(belt: Node2D) -> float:
	var size := rect(belt).size
	var forward := direction(belt)
	return (absf(forward.x) * size.x + absf(forward.y) * size.y) * .5

static func _waypoint(belt: Node2D, next: Node2D) -> Vector2:
	var forward := direction(belt)
	var probe := belt.global_position + forward * (_half_length(belt) + 2)
	if rect(next).has_point(probe):
		return belt.global_position + forward * (next.global_position - belt.global_position).dot(forward)
	return belt.global_position + forward * (_half_length(belt) - CELL * .5)

static func _resolve_belt(at: Vector2, state: Dictionary, belts: Array) -> Node2D:
	var belt: Node2D = null
	var reference: WeakRef = state.get("belt")
	if reference != null:
		belt = reference.get_ref() as Node2D
	if active(belt):
		var next := successor(belt, belts)
		var forward := direction(belt)
		var bounds := rect(belt)
		var extension := bounds
		var entry: Variant = state.get("entry")
		if entry is Vector2:
			extension = extension.merge(Rect2(entry - Vector2.ONE * 2, Vector2.ONE * 4))
			if bounds.has_point(at): state.erase("entry")
		if next != null:
			var waypoint := _waypoint(belt, next)
			extension = extension.expand(waypoint + forward * CELL * .5)
			if (at - waypoint).dot(forward) >= -.1 and absf((at - waypoint).dot(forward.orthogonal())) <= CELL * .5:
				state["entry"] = waypoint
				belt = next
		if belt != next and not extension.has_point(at):
			belt = null
	else:
		belt = null
	if belt == null:
		var nearest := INF
		for candidate: Node2D in belts:
			if not active(candidate) or not rect(candidate).has_point(at):
				continue
			var distance := at.distance_squared_to(candidate.global_position)
			if distance < nearest:
				nearest = distance
				belt = candidate
	return belt

static func _find_terminal_input(body: Node2D, outlet: Vector2, forward: Vector2) -> Node:
	for port: Node in body.get_tree().get_nodes_in_group("facility_item_inputs"):
		if not is_instance_valid(port) or port.is_queued_for_deletion() or not port.available():
			continue
		# Geometry first: an incompatible input must not be skipped for a
		# different receiver, nor may transport jump a gap or feed sideways.
		var bounds: Rect2 = port.bounds()
		if bounds.has_point(outlet + forward * 2.0):
			return port
	return null

static func try_auto_insert(body: Node2D, at: Vector2, delta: float, state: Dictionary) -> bool:
	if not body.has_method("is_transportable_item") or not body.is_transportable_item():
		return false
	var belts := body.get_tree().get_nodes_in_group("conveyor_facilities")
	var belt := _resolve_belt(at, state, belts)
	if belt == null or not Upgrades.has(belt, &"conveyor_auto") or successor(belt, belts) != null:
		return false
	var forward := direction(belt)
	var bounds := rect(belt)
	var half_length := (absf(forward.x) * bounds.size.x + absf(forward.y) * bounds.size.y) * .5
	var remaining := half_length - (at - belt.global_position).dot(forward)
	if remaining > body.collision_radius + 26.0 + belt.conveyor_speed * delta or remaining < 0.0:
		return false
	if absf((at - belt.global_position).dot(forward.orthogonal())) > 12.0:
		return false
	var outlet := belt.global_position + forward * half_length
	var port := _find_terminal_input(body, outlet, forward)
	if port == null:
		return false
	var receiver: Node2D = port.receiver()
	var query := PhysicsRayQueryParameters2D.create(body.get_push_center(), outlet + forward * 4, 16 | 8)
	query.exclude = [body.get_rid()]
	var hit := body.get_world_2d().direct_space_state.intersect_ray(query)
	var collider: Node = hit.get("collider")
	if collider != null and collider != receiver and not receiver.is_ancestor_of(collider):
		return false
	return port.receive(body, outlet + forward * 2.0)

## Sample once per body physics tick. Keep the incoming direction through
## the seam until aligned with the next belt, including perpendicular joins.
static func velocity_for(body: Node2D, at: Vector2, delta: float, state: Dictionary, centre_items: bool = false) -> Vector2:
	var belts := body.get_tree().get_nodes_in_group("conveyor_facilities")
	var belt := _resolve_belt(at, state, belts)
	if belt == null:
		state.clear()
		return Vector2.ZERO
	state["belt"] = weakref(belt)
	var speed: float = belt.conveyor_speed * (1.25 if Upgrades.has(belt, &"conveyor_speed") else 1.0) * Aura.get_cook_multiplier(body.get_tree(), at)
	speed *= preload("res://Scripts/Progression/RunPenaltyRuntime.gd").factor(belt, &"facility")
	var forward := direction(belt)
	if not centre_items and Upgrades.has(belt, &"conveyor_reverse") and body.movement_input_direction.dot(forward) < -0.01:
		return Vector2.ZERO
	var motion := forward * speed * delta
	if centre_items:
		var side := forward.orthogonal()
		motion += side * clampf((belt.global_position - at).dot(side), -speed * delta, speed * delta)
	var next := successor(belt, belts)
	if centre_items and body.has_method("is_transportable_item") and body.is_transportable_item() and next == null:
		var half_length := (absf(forward.x) * rect(belt).size.x + absf(forward.y) * rect(belt).size.y) * .5
		var remaining_to_end: float = half_length - body.collision_radius - 2.0 - (at - belt.global_position).dot(forward)
		motion += forward * (minf(speed * delta, maxf(remaining_to_end, 0.0)) - motion.dot(forward))
	if next != null:
		var remaining := (_waypoint(belt, next) - at).dot(forward)
		if remaining > .1: motion -= forward * maxf(motion.dot(forward) - remaining, 0)
	if not centre_items and next == null and body.movement_input_direction.dot(forward) < -.01:
		# Ease force only while walking against an open outlet. Slow/carrying
		# players settle continuously rather than flip across an on/off boundary.
		var size := rect(belt).size
		var remaining := (absf(forward.x) * size.x + absf(forward.y) * size.y) * .5 - (at - belt.global_position).dot(forward)
		motion *= smoothstep(0,24,remaining)
	return motion / maxf(delta, .000001)

