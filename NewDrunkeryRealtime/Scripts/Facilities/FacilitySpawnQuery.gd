extends RefCounted

## Reveal/spawn using current scene geometry, including fixtures whose
## physics shapes have not synced yet and walkable conveyors with no body.
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")

static func find_position(facility: Node2D, map: Node2D, preferred: Vector2, allow_fallback: bool = false, max_checks: int = 0) -> Vector2:
	var footprint := Geometry.footprint(facility)
	var tile: Vector2 = map.get_tile_size()
	var kitchen: Rect2 = map.get_kitchen_zone_bounds()
	var first: Vector2i = map.get_cell_for_point(kitchen.position)
	var last: Vector2i = map.get_cell_for_point(kitchen.end - Vector2.ONE)
	var candidates: Array[Vector2] = []
	for y in range(first.y, last.y - footprint.y + 2):
		for x in range(first.x, last.x - footprint.x + 2):
			candidates.append(map.to_global((Vector2(x, y) + Vector2(footprint) * .5) * tile))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	var checked := 0
	for at: Vector2 in candidates:
		if max_checks > 0 and checked >= max_checks: break
		checked += 1
		if is_clear(facility, map, at):
			return at
	if allow_fallback and max_checks <= 0:
		var outer: Array[Vector2] = []
		for region in [&"near", &"left", &"right"]:
			var bounds: Rect2 = map.get_region_bounds(region)
			var begin: Vector2i = map.get_cell_for_point(bounds.position)
			var end: Vector2i = map.get_cell_for_point(bounds.end - Vector2.ONE)
			for y in range(begin.y, end.y + 1):
				for x in range(begin.x, end.x + 1): outer.append(map.to_global((Vector2(x, y) + Vector2(footprint) * .5) * tile))
		outer.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
		for at in outer:
			if is_clear(facility, map, at, true): return at
	return Vector2.INF

## Build the nearest-first candidate order once. Callers that retry blocked
## spawns should retain this array and advance a cursor instead of sorting and
## rechecking the same cells every frame.
static func ordered_candidates(facility: Node2D, map: Node2D, preferred: Vector2, outside: bool = false) -> Array[Vector2]:
	var footprint := Geometry.footprint(facility)
	var tile: Vector2 = map.get_tile_size()
	var bounds: Rect2 = map.get_kitchen_zone_bounds()
	var regions: Array[StringName] = [&"kitchen"]
	if outside:
		regions = [&"near", &"left", &"right"]
	var candidates: Array[Vector2] = []
	var seen: Dictionary = {}
	for region_id: StringName in regions:
		var region: Rect2 = bounds if region_id == &"kitchen" else map.get_region_bounds(region_id)
		if region.size.x <= 0.0 or region.size.y <= 0.0:
			continue
		var first: Vector2i = map.get_cell_for_point(region.position)
		var last: Vector2i = map.get_cell_for_point(region.end - Vector2.ONE)
		for y in range(first.y, last.y - footprint.y + 2):
			for x in range(first.x, last.x - footprint.x + 2):
				var key := Vector2i(x, y)
				if seen.has(key):
					continue
				seen[key] = true
				candidates.append(map.to_global((Vector2(x, y) + Vector2(footprint) * 0.5) * tile))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(preferred) < b.distance_squared_to(preferred)
	)
	return candidates

## Night menu reveals almost always have a clear original footprint. Check that
## cell and its immediate neighbours first, leaving broad kitchen/outdoor scans
## as a fallback for unusually crowded layouts.
static func nearby_candidates(facility: Node2D, map: Node2D, preferred: Vector2, radius: int = 2) -> Array[Vector2]:
	var footprint := Geometry.footprint(facility)
	var tile: Vector2 = map.get_tile_size()
	var preferred_cell: Vector2i = map.get_cell_for_point(preferred)
	var candidates: Array[Vector2] = [preferred]
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x == 0 and y == 0:
				continue
			var cell := preferred_cell + Vector2i(x, y)
			candidates.append(map.to_global((Vector2(cell) + Vector2(footprint) * 0.5) * tile))
	var nearby := candidates.slice(1)
	nearby.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(preferred) < b.distance_squared_to(preferred)
	)
	candidates = [preferred]
	candidates.append_array(nearby)
	return candidates

static func find_clear_candidate(facility: Node2D, map: Node2D, candidates: Array[Vector2], start_index: int, max_checks: int) -> Dictionary:
	var stop := mini(candidates.size(), start_index + maxi(max_checks, 0))
	for index in range(start_index, stop):
		if is_clear(facility, map, candidates[index]):
			return {"position": candidates[index], "next_index": index + 1, "checked": index - start_index + 1}
	return {"position": Vector2.INF, "next_index": stop, "checked": stop - start_index}

static func is_clear(facility: Node2D, map: Node2D, at: Vector2, outside: bool = false) -> bool:
	var footprint := Geometry.footprint(facility)
	var tile: Vector2 = map.get_tile_size()
	var rect := Rect2(at - Vector2(footprint) * tile * .5, Vector2(footprint) * tile)
	var first: Vector2i = map.get_cell_for_point(rect.position + Vector2.ONE)
	for y in range(footprint.y):
		for x in range(footprint.x):
			var cell := first + Vector2i(x, y)
			var center := map.to_global((Vector2(cell) + Vector2.ONE * .5) * tile)
			var valid: bool = map.is_cell_editable_for_facility(cell, facility)
			if outside: valid = map.is_point_in_playable_area(center, tile * .48) and not map.is_environment_blocked(center, tile * .7) and not map.is_cell_reserved_for_fixed_layout(cell, facility) and not map.is_segment_blocked_by_dune_wall(center, center, tile * .48)
			if not valid:
				return false
	for other: Node in facility.get_tree().get_nodes_in_group("movable_facilities") + facility.get_tree().get_nodes_in_group("assembly_stations"):
		if other == facility or not is_instance_valid(other) or other.is_queued_for_deletion() or not other is Node2D:
			continue
		if not other.is_visible_in_tree() and not other.has_meta("facility_carrier"):
			continue
		var size := Vector2(Geometry.footprint(other)) * tile
		if rect.grow(-1).intersects(Rect2(other.global_position - size * .5, size)):
			return false
	var shape := RectangleShape2D.new()
	shape.size = rect.size - Vector2.ONE * 2
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0, at)
	# The spawn happens during night rest. Players and loose ingredients can be
	# displaced after placement; only solid world/facility blockers reject it.
	query.collision_mask = 2 | 4 | 16 | 32
	var excluded: Array[RID] = []
	var nodes: Array[Node] = [facility]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		if node is CollisionObject2D: excluded.append(node.get_rid())
		nodes.append_array(node.get_children())
	query.exclude = excluded
	# Disabled collision shapes may remain in the physics server until its
	# next synchronization, especially while the planner has paused gameplay.
	for hidden in facility.get_tree().get_nodes_in_group("storage_facilities"):
		if hidden == facility or hidden.is_visible_in_tree() or hidden.has_meta("facility_carrier"): continue
		var hidden_nodes: Array[Node] = [hidden]
		while not hidden_nodes.is_empty():
			var node: Node = hidden_nodes.pop_back()
			if node is CollisionObject2D: excluded.append(node.get_rid())
			hidden_nodes.append_array(node.get_children())
	query.exclude = excluded
	if not facility.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	return true
