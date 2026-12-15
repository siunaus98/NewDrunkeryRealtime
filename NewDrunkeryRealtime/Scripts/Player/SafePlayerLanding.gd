extends RefCounted

## Search nearest-first using the player's actual offset body and map topology.
static func find(player: CharacterBody2D, bounds: Rect2, preferred: Vector2, boss: Node2D = null) -> Vector2:
	var points: Array[Vector2] = [preferred]
	for y in range(ceil(bounds.position.y / 32.0), floor(bounds.end.y / 32.0) + 1):
		for x in range(ceil(bounds.position.x / 32.0), floor(bounds.end.x / 32.0) + 1):
			points.append(Vector2(x, y) * 32.0)
	points.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	for point: Vector2 in points:
		if is_safe(player, point, bounds, boss):
			return point
	return Vector2.INF

static func is_safe(player: CharacterBody2D, point: Vector2, bounds: Rect2, boss: Node2D = null) -> bool:
	var body: CollisionShape2D = player.get_node("CollisionShape2D")
	var transform := body.global_transform
	transform.origin += point - player.global_position
	var padding := Vector2.ONE * 32.0
	var map: Node = player.push_controller.prototype_map
	if not bounds.grow(-32.0).has_point(transform.origin):
		return false
	if map != null:
		if not map.is_point_in_playable_area(transform.origin, padding) or map.is_environment_blocked(transform.origin, padding):
			return false
		if boss == null and not map.is_point_in_kitchen_zone(transform.origin):
			return false
	if is_instance_valid(boss):
		# Airborne bosses temporarily disable blocking bodies. Reserve their
		# visible silhouette too, so a landing cannot put the player under them.
		for circle: Dictionary in boss.geometry.regions(&"contact"):
			if transform.origin.distance_to(circle.position) < float(circle.radius) + 100.0:
				return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body.shape
	query.transform = transform
	query.margin = 6.0
	query.collision_mask = player.collision_mask | 1 | 2 | 4 | 8 | 16 | 32
	query.exclude = [player.get_rid()]
	for hit: Dictionary in player.get_world_2d().direct_space_state.intersect_shape(query, 32):
		if not hit.collider.is_queued_for_deletion():
			return false
	# A clear body in a sealed pocket is not a usable landing.
	# Escape checks use the player's region to reject walking through dunes.
	# A teleport must assess escape at its destination, rather than assess a
	# straight walk from the statue to that destination across a closed wall.
	var original := player.global_position
	player.global_position = point
	var can_escape: bool = player._has_facility_escape_space(point, null, Vector2.INF)
	player.global_position = original
	return can_escape
