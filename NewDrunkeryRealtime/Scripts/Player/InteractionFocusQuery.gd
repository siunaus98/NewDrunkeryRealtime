extends RefCounted

# Selection only: facilities own eligibility; the controller commits focus/highlights.
# Custom focus data is returned unchanged so serving counters retain their slot data.
static func select_target(
	player: CharacterBody2D,
	candidates: Array,
	holding_item: bool,
	interaction_origin: Vector2,
	aim_direction: Vector2,
	interaction_radius: float,
	half_interaction_angle: float
) -> Dictionary:
	var best: Dictionary = {}
	for candidate in candidates:
		if not is_instance_valid(candidate):
			continue
		if candidate is CanvasItem and not (candidate as CanvasItem).is_visible_in_tree():
			continue
		if not _is_focusable(candidate, player, holding_item) or not candidate.has_method("get_pickup_drop_radius"):
			continue
		# A loaded belt is a transport surface, not the player's pickup target.
		# Empty hands should focus the item riding on it; a held item may still
		# target the belt so the player can place another item into free space.
		if candidate.is_in_group("conveyor_facilities") and not holding_item and preload("res://Scripts/Facilities/ConveyorTransport.gd").has_items_on_belt(candidate as Node2D):
			continue
		var radius: float = interaction_radius
		if candidate.has_method("get_player_interaction_radius"):
			var custom_radius: Variant = candidate.get_player_interaction_radius()
			if (custom_radius is float or custom_radius is int) and float(custom_radius) > 0.0:
				radius = float(custom_radius)
		radius = minf(radius, float(candidate.get_pickup_drop_radius()))
		var hits: Array[Dictionary] = []
		var focus_data: Dictionary = {}
		if candidate.has_method("evaluate_pickup_drop_focus"):
			var custom_hit: Variant = candidate.evaluate_pickup_drop_focus(player, interaction_origin, aim_direction, radius, half_interaction_angle)
			if custom_hit is Dictionary:
				hits.append(custom_hit)
				focus_data = custom_hit
		elif candidate.has_method("get_interaction_rect_global"):
			hits.append(_evaluate_rect_interaction_candidate(player, candidate, interaction_origin, aim_direction, radius, half_interaction_angle))
		else:
			hits = _evaluate_points(candidate, interaction_origin, aim_direction, radius, half_interaction_angle)
		for hit in hits:
			if not hit.get("valid", false):
				continue
			# The floor under the player is a fallback for lifting the belt;
			# it must not steal J/K from the facility or item being faced.
			if candidate.is_in_group("conveyor_facilities"):
				hit["distance"] = float(hit.get("distance", 0)) + 10000.0
			# Preserve the immediate winner for a point coincident with the origin.
			if focus_data.is_empty() and not candidate.has_method("get_interaction_rect_global") and hit.get("immediate", false):
				return {"target": candidate, "focus_data": {}}
			if _is_better(hit, best):
				best = {"target": candidate, "focus_data": focus_data, "distance": hit.get("distance", INF), "angle": hit.get("angle", INF)}
	return best

static func _is_focusable(candidate: Node, player: CharacterBody2D, holding_item: bool) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(candidate):
		return true
	# A source rejected by a held plate must still consume J rather than
	# silently changing that action into a ground drop.
	if player.get_held_item_id() == &"transport_plate" and candidate.has_method("can_take_item"):
		return true
	if candidate.has_method("is_pickup_drop_focusable"):
		return bool(candidate.is_pickup_drop_focusable(player))
	if holding_item:
		return candidate.has_method("can_receive_item") and bool(candidate.can_receive_item(player))
	return candidate.has_method("can_take_item") and bool(candidate.can_take_item(player))

static func _is_better(hit: Dictionary, best: Dictionary) -> bool:
	var distance: float = hit.get("distance", INF)
	var best_distance: float = best.get("distance", INF)
	return distance < best_distance - 0.001 or (is_equal_approx(distance, best_distance) and float(hit.get("angle", INF)) < float(best.get("angle", INF)))

static func _evaluate_points(candidate: Node, origin: Vector2, aim: Vector2, radius: float, half_angle: float) -> Array[Dictionary]:
	var positions: Array = []
	if candidate.has_method("get_pickup_drop_positions"):
		positions = candidate.get_pickup_drop_positions()
	elif candidate.has_method("get_pickup_drop_position"):
		positions = [candidate.get_pickup_drop_position()]
	var hits: Array[Dictionary] = []
	for position in positions:
		var offset: Vector2 = position - origin
		var distance: float = offset.length()
		if distance > radius:
			continue
		if distance <= 0.001:
			hits.append({"valid": true, "immediate": true})
			break
		var angle: float = abs(aim.angle_to(offset.normalized()))
		if angle > half_angle:
			continue
		var hit: Dictionary = {"valid": true, "distance": distance, "angle": angle}
		hits.append(hit)
	return hits

static func _evaluate_rect_interaction_candidate(
	player: CharacterBody2D,
	candidate: Node,
	interaction_origin: Vector2,
	aim_direction: Vector2,
	interaction_radius: float,
	half_interaction_angle: float
) -> Dictionary:
	var interaction_rect: Variant = candidate.get_interaction_rect_global()
	if not (interaction_rect is Rect2):
		return {}

	var rect: Rect2 = interaction_rect
	if candidate.has_method("get_interaction_focus_rect_global"):
		rect = candidate.get_interaction_focus_rect_global()
	elif candidate.is_in_group("movable_facilities") and candidate is Node2D and candidate.has_method("get_layout_footprint"):
		rect = preload("res://Scripts/Facilities/FacilityGeometry.gd").interaction_rect(candidate as Node2D)
	var surface_hit := evaluate_surface(rect, interaction_origin, aim_direction, interaction_radius, half_interaction_angle)
	if surface_hit.is_empty(): return {}
	var focus_point: Vector2 = surface_hit.point
	if not candidate.is_in_group("movable_facilities") and _is_interaction_path_blocked(player, candidate, interaction_origin, focus_point):
		return {}
	return surface_hit

## The cone is intersected with the actual surface, not only its centre or
## the one nearest point. This works identically on small tables and islands.
static func evaluate_surface(rect: Rect2, interaction_origin: Vector2, aim_direction: Vector2, interaction_radius: float, half_interaction_angle: float) -> Dictionary:
	if rect.has_point(interaction_origin):
		return {"valid": true, "distance": 0.0, "angle": 0.0, "point": interaction_origin}
	var nearest_point := Vector2(
		clampf(interaction_origin.x, rect.position.x, rect.position.x + rect.size.x),
		clampf(interaction_origin.y, rect.position.y, rect.position.y + rect.size.y)
	)
	var to_nearest: Vector2 = nearest_point - interaction_origin
	var nearest_distance: float = to_nearest.length()
	if nearest_distance > interaction_radius:
		return {}

	var rect_center: Vector2 = rect.position + rect.size * 0.5
	var to_center: Vector2 = rect_center - interaction_origin
	var center_distance: float = to_center.length()
	var nearest_angle: float = abs(aim_direction.angle_to(to_nearest.normalized())) if nearest_distance > 0.001 else 0.0
	var center_angle: float = abs(aim_direction.angle_to(to_center.normalized())) if center_distance > 0.001 else 0.0
	var angle_slack: float = deg_to_rad(8.0)

	var nearest_passes: bool = nearest_distance <= interaction_radius and nearest_angle <= half_interaction_angle + angle_slack
	var center_passes: bool = center_distance <= interaction_radius and center_angle <= half_interaction_angle
	var aim_hit: Variant = _aim_rect_hit(rect, interaction_origin, aim_direction, interaction_radius)
	if aim_hit == null:
		for angle: float in [-half_interaction_angle, half_interaction_angle]:
			var edge_hit: Variant = _aim_rect_hit(rect, interaction_origin, aim_direction.rotated(angle), interaction_radius)
			if edge_hit != null and (aim_hit == null or interaction_origin.distance_squared_to(edge_hit) < interaction_origin.distance_squared_to(aim_hit)):
				aim_hit = edge_hit
	if not nearest_passes and not center_passes and aim_hit == null:
		return {}

	var focus_point: Vector2 = aim_hit if aim_hit != null else (nearest_point if nearest_passes else rect_center)
	return {
		"valid": true,
		"distance": nearest_distance if nearest_passes or aim_hit != null else center_distance,
		"angle": absf(aim_direction.angle_to(focus_point - interaction_origin)),
		"point": focus_point
	}

static func _aim_rect_hit(rect: Rect2, origin: Vector2, aim: Vector2, radius: float) -> Variant:
	if aim.length_squared() <= 0.001:
		return null
	var end := origin + aim.normalized() * radius
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var nearest: Variant = null
	var distance := INF
	for index: int in range(4):
		var hit: Variant = Geometry2D.segment_intersects_segment(origin, end, corners[index], corners[(index + 1) % 4])
		if hit != null and origin.distance_squared_to(hit) < distance:
			nearest = hit
			distance = origin.distance_squared_to(hit)
	return nearest

static func _is_interaction_path_blocked(player: CharacterBody2D, candidate: Node, from_position: Vector2, to_position: Vector2) -> bool:
	if from_position.distance_squared_to(to_position) <= 0.001:
		return false
	var query := PhysicsRayQueryParameters2D.create(from_position, to_position)
	query.collision_mask = 4 | 8 | 16
	var excluded: Array[RID] = [player.get_rid()]
	# The interaction ray is allowed to end inside the target's enlarged walk
	# footprint. Exclude the complete target subtree so standing above a facility
	# does not make its own safety collider hide the interaction.
	var target_root: Node = candidate
	while target_root.get_parent() != null and not target_root.is_in_group("movable_facilities"):
		if target_root.get_parent().is_in_group("movable_facilities"):
			target_root = target_root.get_parent()
			break
		target_root = target_root.get_parent()
	if not target_root.is_in_group("movable_facilities"):
		target_root = candidate
	var target_nodes: Array[Node] = [target_root]
	while not target_nodes.is_empty():
		var target_node: Node = target_nodes.pop_back()
		if target_node is CollisionObject2D:
			excluded.append(target_node.get_rid())
		target_nodes.append_array(target_node.get_children())
	query.exclude = excluded
	var hit: Dictionary = player.get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false

	var collider: Node = hit.get("collider", null)
	if collider == null:
		return false
	var current: Node = collider
	# A facility may expose child interaction points (for example the clean
	# plate rack inside PlateSink). Its own full-cell walk footprint must not
	# block the child interaction ray.
	if candidate.is_ancestor_of(collider):
		return false
	while current != null:
		if current == candidate:
			return false
		current = current.get_parent()
	return true

