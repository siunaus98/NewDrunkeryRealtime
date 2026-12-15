extends RefCounted

const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")

static func footprint_rect(node: Node2D, at: Vector2 = Vector2.INF, home: bool = false) -> Rect2:
	var cells: Vector2i = Vector2i(node.get_layout_footprint()) if node.has_method("get_layout_footprint") else Vector2i.ONE
	if not home: cells = Geometry.footprint(node)
	var size := Vector2(cells) * Geometry.CELL_SIZE
	return Rect2((node.global_position if at == Vector2.INF else at) - size * .5, size)

static func restore_home(node: Node2D, at: Vector2) -> void:
	node.global_position = at
	node.rotation = 0.0
	node.set_meta("facility_quarter_turn", 0)
	Geometry.refresh_footprint(node)
	node.reset_physics_interpolation()

## Plan the entire conflict chain before moving any fixture. A visited set also
## handles swaps/cycles: each affected fixture returns to its authored home.
static func clear_spawn(rect: Rect2, nodes: Array[Node], homes: Dictionary) -> Array[Node2D]:
	var affected: Array[Node2D] = []
	var visited: Dictionary = {}
	_collect(rect, nodes, homes, affected, visited)
	for node: Node2D in affected:
		restore_home(node, homes[String(node.name)])
	return affected

static func _collect(rect: Rect2, nodes: Array[Node], homes: Dictionary, affected: Array[Node2D], visited: Dictionary) -> void:
	for entry in nodes:
		if not is_instance_valid(entry) or not entry is Node2D: continue
		var node := entry as Node2D
		if visited.has(node.get_instance_id()) or not homes.has(String(node.name)) or node.is_in_group("serving_counters"):
			continue
		if not footprint_rect(node).intersects(rect): continue
		visited[node.get_instance_id()] = true
		affected.append(node)
		_collect(footprint_rect(node, homes[String(node.name)], true), nodes, homes, affected, visited)
