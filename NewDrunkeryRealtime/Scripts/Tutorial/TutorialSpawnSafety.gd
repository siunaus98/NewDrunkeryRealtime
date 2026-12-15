extends RefCounted

## Read the live scene shapes, including bodies just added/moved this frame.
## Physics-server queries alone can still see the previous layout at spawn time.
static func ensure_connected(player: CharacterBody2D, world: Node, bounds: Rect2) -> bool:
	var blockers: Array[Dictionary] = []
	_collect(world, player, blockers)
	var body: CollisionShape2D = player.get_node("CollisionShape2D")
	var body_transform := body.global_transform
	var offset := body_transform.origin - player.global_position
	var map: Node = player.get_prototype_map_node()
	var safe: Dictionary = {}
	for y in range(int(bounds.position.y) + 32, int(bounds.end.y) - 16, 32):
		for x in range(int(bounds.position.x) + 32, int(bounds.end.x) - 16, 32):
			var at := Vector2(x, y)
			if _safe(at, body, body_transform, offset, blockers, map, bounds): safe[Vector2i(at)] = true
	var visited: Dictionary = {}
	var largest: Array[Vector2i] = []
	for start: Vector2i in safe:
		if visited.has(start): continue
		var component: Array[Vector2i] = [start]
		visited[start] = true
		var cursor := 0
		while cursor < component.size():
			var at := component[cursor]
			cursor += 1
			for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next: Vector2i = at + direction * 32
				if visited.has(next) or not safe.has(next): continue
				if not _segment(Vector2(at), Vector2(next), body, body_transform, offset, blockers, map, bounds): continue
				visited[next] = true
				component.append(next)
		if component.size() > largest.size(): largest = component
	if largest.is_empty(): return false
	var current := player.global_position
	largest.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).distance_squared_to(current) < Vector2(b).distance_squared_to(current))
	# Retain an already connected position exactly; only a sealed pocket or
	# overlap requires relocation. An escape step is insufficient evidence.
	for at: Vector2i in largest:
		if Vector2(at).distance_squared_to(current) > 48.0 * 48.0: break
		if _segment(current, Vector2(at), body, body_transform, offset, blockers, map, bounds): return true
	player.global_position = Vector2(largest[0])
	player.velocity = Vector2.ZERO
	player.push_controller.last_playable_position = player.global_position
	player.reset_physics_interpolation()
	return true

static func _collect(node: Node, player: CharacterBody2D, result: Array[Dictionary]) -> void:
	if node == player or node.is_queued_for_deletion(): return
	if node is CollisionShape2D and not node.disabled and node.shape != null and node.is_visible_in_tree():
		var body := node.get_parent() as PhysicsBody2D
		if body != null and (body.collision_layer & (player.collision_mask | 8)) != 0:
			result.append({"shape": node.shape, "transform": node.global_transform})
	for child: Node in node.get_children(): _collect(child, player, result)

static func _safe(at: Vector2, body: CollisionShape2D, transform: Transform2D, offset: Vector2, blockers: Array[Dictionary], map: Node, bounds: Rect2) -> bool:
	if not bounds.grow(-24).has_point(at) or not map.is_point_in_playable_area(at, Vector2(24, 24)): return false
	transform.origin = at + offset
	for blocker: Dictionary in blockers:
		if body.shape.collide(transform, blocker.shape, blocker.transform): return false
	return true

static func _segment(from: Vector2, to: Vector2, body: CollisionShape2D, transform: Transform2D, offset: Vector2, blockers: Array[Dictionary], map: Node, bounds: Rect2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 8.0))
	for index in range(steps + 1):
		if not _safe(from.lerp(to, float(index) / steps), body, transform, offset, blockers, map, bounds): return false
	return not map.is_segment_blocked_by_dune_wall(from, to, Vector2(24, 24))
