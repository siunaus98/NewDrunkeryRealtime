extends Node2D

const LOOSE_ITEM_SCENE := preload("res://Scenes/Restaurant/loose_item.tscn")
const Items := preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var pending: Array[StringName] = []
var drop_origin := Vector2.ZERO
var drop_bounds := Rect2()
var retry_remaining := 0.0

static func spawn_batch(parent: Node, items: Array[StringName], origin: Vector2, bounds: Rect2) -> void:
	if items.is_empty(): return
	var batch := new()
	batch.pending = items.duplicate()
	batch.drop_origin = origin
	batch.drop_bounds = bounds
	parent.add_child(batch)

func _physics_process(delta: float) -> void:
	retry_remaining -= delta
	if retry_remaining > 0.0: return
	var occupied: Array[Vector2] = []
	while not pending.is_empty():
		var at := find_position(self, drop_origin, drop_bounds, occupied)
		if not at.is_finite():
			# Never create a collider in the player's footprint. Retain the
			# contents and try again after the crowded area has changed.
			retry_remaining = 0.25
			return
		var item: CharacterBody2D = LOOSE_ITEM_SCENE.instantiate()
		# Placement reserves the collision center, not the sprite origin.
		item.position = get_parent().to_local(at - item.interaction_area_center)
		get_parent().add_child(item)
		var id: StringName = pending.pop_front()
		item.setup_item(id, Items.get_item_texture(id), Items.PROCESS_STATE_NONE)
		item.reset_physics_interpolation()
		occupied.append(at)
	queue_free()

## Finds a safe, separated position for a dynamically spawned loose item.
## Drops are CharacterBody2D instances, so placement must happen before their
## first physics step instead of relying on overlapping bodies to separate.

static func find_position(source: Node2D, origin: Vector2, bounds: Rect2, occupied: Array[Vector2], radius: float = 20.0, index: int = 0) -> Vector2:
	var step := maxf(radius * 2.0 + 8.0, 44.0)
	var start_angle := (TAU * float(index % 12) / 12.0) + 0.37
	var candidates: Array[Vector2] = [origin]
	for ring in range(1, 12):
		var ring_radius := step * float(ring)
		var count := maxi(8, ring * 8)
		for point_index in range(count):
			var angle := start_angle + TAU * float(point_index) / float(count)
			candidates.append(origin + Vector2.RIGHT.rotated(angle) * ring_radius)

	for candidate in candidates:
		var clamped := _clamp_to_bounds(candidate, bounds, radius)
		if not _is_playable(source, clamped, radius):
			continue
		if _too_close_to_occupied(clamped, occupied, radius):
			continue
		if _has_physics_blocker(source, clamped, radius):
			continue
		return clamped

	# Search the rest of the region before deferring. A fixed local search
	# radius must not force an unsafe fallback in a densely furnished kitchen.
	if bounds.has_area():
		var y := bounds.position.y + radius + 4.0
		while y < bounds.end.y - radius:
			var x := bounds.position.x + radius + 4.0
			while x < bounds.end.x - radius:
				var candidate := Vector2(x, y)
				if _is_playable(source, candidate, radius) and not _too_close_to_occupied(candidate, occupied, radius) and not _has_physics_blocker(source, candidate, radius):
					return candidate
				x += step
			y += step
	return Vector2.INF

static func _clamp_to_bounds(position: Vector2, bounds: Rect2, radius: float) -> Vector2:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return position
	var padding := Vector2(radius + 4.0, radius + 4.0)
	return position.clamp(bounds.position + padding, bounds.end - padding)

static func _is_playable(source: Node2D, position: Vector2, radius: float) -> bool:
	var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(source) if source != null else null
	var map: Node = refs.get_prototype_map() if refs != null else null
	if map != null and map.has_method("is_point_in_playable_area"):
		return bool(map.is_point_in_playable_area(position, Vector2(radius, radius)))
	return true

static func _too_close_to_occupied(position: Vector2, occupied: Array[Vector2], radius: float) -> bool:
	for other in occupied:
		if position.distance_to(other) < radius * 2.0 + 8.0:
			return true
	return false

static func _has_physics_blocker(source: Node2D, position: Vector2, radius: float) -> bool:
	if source == null or source.get_world_2d() == null:
		return false
	var shape := CircleShape2D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, position)
	# Map walls, players, facilities and loose items. Enemy bodies use a
	# separate layer and do not block a drop after death.
	query.collision_mask = 1 | 4 | 8 | 16 | 32
	if source is CollisionObject2D: query.exclude = [source.get_rid()]
	# Reserve actual scene positions as well: newly added bodies may not be
	# published in the physics broad phase until the next synchronization.
	for item: Node in source.get_tree().get_nodes_in_group("pushable_items"):
		if item != source and not item.is_queued_for_deletion() and item.has_method("get_push_center"):
			if position.distance_to(item.get_push_center()) < radius + item.get_push_radius() + 8.0:
				return true
	var hits := source.get_world_2d().direct_space_state.intersect_shape(query, 16)
	return not hits.is_empty()
