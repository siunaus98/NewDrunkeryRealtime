extends RefCounted

const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")
const SUPPORT_FACILITY_SCENE: PackedScene = preload("res://Scenes/Restaurant/support_facility.tscn")
const EQUIPMENT_SCENES: Dictionary = {
	&"cut_station": preload("res://Scenes/Restaurant/test_cooker.tscn"),
	&"roast_station": preload("res://Scenes/Restaurant/bake_cooker.tscn"),
	&"grind_station": preload("res://Scenes/Restaurant/grind_cooker.tscn"),
	&"prep_table": preload("res://Scenes/Restaurant/test_table.tscn")
}

static func purchase(
	item_data: Dictionary, runtime_root: Node, prototype_map: Node,
	progression: RunProgressionState, spawn_origin: Vector2, search_cells: int,
	processing_multiplier: float, aura_multiplier: float, is_home_clear: Callable = Callable()
) -> bool:
	if not is_instance_valid(runtime_root) or not runtime_root.is_inside_tree():
		return false
	if not is_instance_valid(prototype_map) or not prototype_map.is_inside_tree():
		return false
	var id: StringName = StringName(item_data.get("facility_type", &""))
	if Catalog.definition(id).is_empty():
		return _purchase_equipment(item_data, runtime_root, prototype_map, spawn_origin, search_cells, processing_multiplier, aura_multiplier, is_home_clear)
	return _purchase_catalog(id, runtime_root, prototype_map, progression, spawn_origin, search_cells, is_home_clear)

static func _purchase_catalog(
	id: StringName, runtime_root: Node, prototype_map: Node, progression: RunProgressionState,
	spawn_origin: Vector2, search_cells: int, is_home_clear: Callable
) -> bool:
	var entry: Dictionary = Catalog.definition(id)
	var count: int = progression.get_stat_purchase_count(StringName("facility_%s" % id)) if progression != null else 0
	if not Catalog.available(id, count):
		return false
	var created: Array[Node2D] = []
	for _index: int in range(2 if bool(entry.get("pair", false)) else 1):
		var facility: Node2D = Catalog.create(id)
		runtime_root.add_child(facility)
		var position: Vector2 = _find_battle_position(facility, prototype_map, is_home_clear) if id in [&"forklift", &"ballista", &"trap_rack"] else _find_spawn_position(facility, prototype_map, spawn_origin, search_cells, is_home_clear)
		if position == Vector2.INF:
			# Release reserved cells before returning failure to the shop.
			facility.free()
			for previous: Node2D in created:
				previous.free()
			return false
		facility.global_position = position
		if id == &"trap_rack":
			preload("res://Scripts/Facilities/FacilityItems.gd").drop(runtime_root, position, {"item_id": &"bear_trap", "payload": {"persistent_purchase": true}})
			facility.free()
			return true
		created.append(facility)
	if created.size() == 2:
		created[0].partner = created[1]
		created[1].partner = created[0]
		if id == &"shuttle":
			created[1].cart_here = false
	return true

static func _find_battle_position(facility: Node2D, map: Node, is_home_clear: Callable) -> Vector2:
	var region: Rect2 = map.get_region_bounds(&"near")
	for y: int in range(int(region.position.y / 128), int(region.end.y / 128)):
		for x: int in range(int(region.position.x / 128), int(region.end.x / 128)):
			var point: Vector2 = Vector2(x * 128 + 64, y * 128 + 64)
			var cell: Vector2i = map.get_cell_for_point(point)
			if _is_spawn_clear(facility, map, cell, Vector2i.ONE, point, is_home_clear):
				return point
	return Vector2.INF

static func _purchase_equipment(
	item_data: Dictionary, runtime_root: Node, prototype_map: Node,
	spawn_origin: Vector2, search_cells: int, processing_multiplier: float,
	aura_multiplier: float, is_home_clear: Callable
) -> bool:
	var type: StringName = StringName(item_data.get("facility_type", &""))
	if not EQUIPMENT_SCENES.has(type) and type not in [&"conveyor", &"lamp"]:
		return false
	var equipment_scene: PackedScene = EQUIPMENT_SCENES.get(type, SUPPORT_FACILITY_SCENE)
	var facility: Node2D = equipment_scene.instantiate()
	if facility == null:
		return false
	if EQUIPMENT_SCENES.has(type):
		facility.scale = Vector2.ONE * (0.21 if type == &"prep_table" else 0.17)
	else:
		_configure_support_facility(facility, item_data)
	runtime_root.add_child(facility)
	if EQUIPMENT_SCENES.has(type):
		facility.reset_state()
		if type != &"prep_table":
			facility.set("processing_speed_multiplier", processing_multiplier)
	if facility.has_method("set_aura_multiplier"):
		facility.set_aura_multiplier(aura_multiplier)
	var spawn_position: Vector2 = _find_spawn_position(facility, prototype_map, spawn_origin, search_cells, is_home_clear)
	if spawn_position == Vector2.INF:
		facility.queue_free()
		return false
	facility.global_position = spawn_position
	return true

static func _configure_support_facility(facility: Node2D, item_data: Dictionary) -> void:
	facility.set("facility_type", StringName(item_data.get("facility_type", &"conveyor")))
	facility.set("display_name", String(item_data.get("title", "支援设施")))
	match StringName(item_data.get("facility_type", &"")):
		&"conveyor":
			facility.set("base_color", Color(0.34, 0.30, 0.24, 1.0))
			facility.set("accent_color", Color(0.98, 0.72, 0.24, 1.0))
			facility.set("aura_color", Color(1.0, 0.72, 0.24, 0.14))
			facility.set("movement_speed_multiplier", 1.18)
		&"lamp":
			facility.set("base_color", Color(0.32, 0.28, 0.23, 1.0))
			facility.set("accent_color", Color(1.0, 0.88, 0.46, 1.0))
			facility.set("aura_color", Color(1.0, 0.84, 0.34, 0.16))
			facility.set("cook_speed_multiplier", 1.25)

static func _find_spawn_position(facility: Node2D, prototype_map: Node, spawn_origin: Vector2, search_cells: int, is_home_clear: Callable) -> Vector2:
	if not prototype_map.has_method("get_cell_for_point"):
		return Vector2.INF
	var origin_cell: Vector2i = prototype_map.get_cell_for_point(spawn_origin)
	var footprint: Vector2i = Vector2i.ONE
	if facility.has_method("get_layout_footprint"):
		footprint = facility.get_layout_footprint()
	for ring: int in range(maxi(search_cells, 1) + 1):
		for y: int in range(-ring, ring + 1):
			for x: int in range(-ring, ring + 1):
				if abs(x) != ring and abs(y) != ring:
					continue
				var cell: Vector2i = origin_cell + Vector2i(x, y)
				var tile_size: Vector2 = prototype_map.get_tile_size()
				var position: Vector2 = prototype_map.to_global((Vector2(cell) + Vector2(footprint) * 0.5) * tile_size)
				if _is_spawn_clear(facility, prototype_map, cell, footprint, position, is_home_clear):
					return position
	return Vector2.INF

static func _is_spawn_clear(
	facility: Node2D, prototype_map: Node, top_left_cell: Vector2i,
	footprint: Vector2i, position: Vector2, is_home_clear: Callable
) -> bool:
	# Paired endpoints reserve cells before the physics server's next sync.
	var candidate_rect: Rect2 = Rect2(position - Vector2(footprint) * 64 + Vector2.ONE, Vector2(footprint) * 128 - Vector2.ONE * 2)
	if is_home_clear.is_valid() and not is_home_clear.call(candidate_rect):
		return false
	for other: Node2D in facility.get_tree().get_nodes_in_group("new_facilities"):
		if other == facility or not other.active():
			continue
		var other_size: Vector2 = Vector2(other.get_layout_footprint()) * 128
		if candidate_rect.intersects(Rect2(other.global_position - other_size * 0.5, other_size)):
			return false
	if facility.has_method("validate_placement") and not facility.validate_placement(position):
		return false
	if prototype_map.has_method("is_cell_editable_for_facility"):
		for y: int in range(footprint.y):
			for x: int in range(footprint.x):
				if not bool(prototype_map.is_cell_editable_for_facility(top_left_cell + Vector2i(x, y), facility)):
					return false
	var query_shape: RectangleShape2D = RectangleShape2D.new()
	query_shape.size = Vector2(104.0, 104.0)
	if facility.has_method("get_layout_footprint"):
		var tile_size: Vector2 = prototype_map.get_tile_size() if prototype_map.has_method("get_tile_size") else Vector2(128, 128)
		query_shape.size = Vector2(footprint) * tile_size * 0.82
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = query_shape
	query.transform = Transform2D(0.0, position)
	query.collision_mask = 1 | 2 | 4 | 8 | 16
	query.exclude = [facility.get_rid()] if facility is CollisionObject2D else []
	var hits: Array[Dictionary] = facility.get_world_2d().direct_space_state.intersect_shape(query, 24)
	return hits.is_empty()
