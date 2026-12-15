extends Node

const CELL_SIZE: float = 128.0
const WALK_EDGE_INSET: float = 2.0
const WALK_TOP_INSET: float = 16.0
const ITEM_TOP_EXTENSION: float = 16.0
const INTERACTION_EDGE_MARGIN: float = 8.0
const INTERACTION_BOTTOM_TRIM: float = 12.0

static func footprint(facility: Node) -> Vector2i:
	var cells := Vector2i.ONE
	if facility.has_method("get_layout_footprint"):
		cells = Vector2i(facility.get_layout_footprint())
	cells = Vector2i(maxi(cells.x, 1), maxi(cells.y, 1))
	return Vector2i(cells.y, cells.x) if int(facility.get_meta("facility_quarter_turn", 0)) % 2 == 1 else cells

static func rotate_facility(facility: Node2D) -> bool:
	if facility.is_in_group("assembly_stations"):
		return false
	if facility.has_method("rotate_carried_facility") and facility.get("facility_type") in [&"portal", &"ballista", &"conveyor"]:
		facility.rotate_carried_facility()
		return true
	var turns := (int(facility.get_meta("facility_quarter_turn", 0)) + 1) % 4
	facility.set_meta("facility_quarter_turn", turns)
	facility.rotation = turns * PI / 2
	return true

func _physics_process(_delta: float) -> void:
	var facilities: Dictionary = {}
	for group: StringName in [&"movable_facilities", &"assembly_stations", &"facility_layout_blockers", &"forklifts"]:
		for facility: Node in get_tree().get_nodes_in_group(group):
			if facility.has_method("get_layout_footprint"):
				facilities[facility.get_instance_id()] = facility
	for facility: Node in facilities.values():
		refresh_footprint(facility)

static func walk_rect(facility: Node2D) -> Rect2:
	var size := Vector2(footprint(facility)) * CELL_SIZE
	# Keep adjacent rows too narrow for a player to enter, while letting the
	# player's feet overlap the back of the art a little more than before.
	return Rect2(facility.global_position - size * 0.5 + Vector2(WALK_EDGE_INSET, WALK_EDGE_INSET + WALK_TOP_INSET), size - Vector2(WALK_EDGE_INSET * 2.0, WALK_EDGE_INSET * 2.0 + WALK_TOP_INSET))

static func interaction_rect(facility: Node2D) -> Rect2:
	var size := Vector2(footprint(facility)) * CELL_SIZE
	# Interaction is independent of movement geometry. Preserve the existing
	# top/side reach; trim only the overly forgiving front (screen-bottom) edge.
	return Rect2(facility.global_position - size * 0.5 - Vector2.ONE * INTERACTION_EDGE_MARGIN, size + Vector2.ONE * INTERACTION_EDGE_MARGIN * 2.0 - Vector2(0.0, INTERACTION_BOTTOM_TRIM))

static func section_interaction_rect(section: Node2D, local_center: Vector2 = Vector2.ZERO) -> Rect2:
	# A multi-part facility must expose each work area's own cell, rather than
	# letting the parent basin win focus over its child clean-plate rack.
	var rect: Rect2 = preload("res://Scripts/Core/InteractionGeometry.gd").world_rect(section.global_transform, local_center, Vector2.ONE * CELL_SIZE)
	rect = rect.grow(INTERACTION_EDGE_MARGIN)
	rect.size.y -= INTERACTION_BOTTOM_TRIM
	return rect

static func refresh_footprint(facility: Node) -> void:
	if not is_instance_valid(facility) or not facility is PhysicsBody2D:
		return
	if facility.is_in_group("conveyor_facilities"):
		return
	# Vehicles, outdoor tools and fixed customer counters retain their player
	# bodies; kitchen fixtures use the existing grid-aligned walking footprint.
	var blocks_player: bool = not facility.is_in_group("forklifts") and facility.get("allows_battle_placement") != true and (facility.is_in_group("movable_facilities") or facility.is_in_group("assembly_stations"))
	var item_rect := walk_rect(facility as Node2D) if blocks_player else _legacy_walk_rect(facility)
	var body := facility.get_node_or_null("WalkFootprint") as StaticBody2D
	if body == null and blocks_player:
		body = StaticBody2D.new()
		body.name = "WalkFootprint"
		body.top_level = true
		body.collision_layer = 4
		body.collision_mask = 0
		var collider := CollisionShape2D.new()
		collider.name = "Shape"
		collider.shape = RectangleShape2D.new()
		body.add_child(collider)
		facility.add_child(body)
	# Retire old item masks too: scaled legacy shapes must not override either
	# generated footprint. Carry/placement code saves both generated bodies.
	_remove_legacy_walk_layer(facility, body, blocks_player)
	if blocks_player:
		var shape := body.get_node("Shape") as CollisionShape2D
		var rectangle := shape.shape as RectangleShape2D
		var rect := walk_rect(facility as Node2D)
		if not rectangle.size.is_equal_approx(rect.size):
			rectangle.size = rect.size
		body.global_transform = Transform2D(0.0, rect.get_center())
		shape.disabled = not facility.is_visible_in_tree() or facility.has_meta("facility_carrier")
	var item_body := facility.get_node_or_null("ItemFootprint") as StaticBody2D
	if item_body == null:
		item_body = StaticBody2D.new()
		item_body.name = "ItemFootprint"
		# Follow translations immediately (including a driven forklift).
		# The world transform below cancels any art scale or quarter turn.
		item_body.top_level = false
		item_body.collision_layer = 16
		item_body.collision_mask = 0
		var item_shape := CollisionShape2D.new()
		item_shape.name = "Shape"
		item_shape.shape = RectangleShape2D.new()
		item_body.add_child(item_shape)
		facility.add_child(item_body)
		if facility is PhysicsBody2D:
			facility.add_collision_exception_with(item_body)
	var item_shape := item_body.get_node("Shape") as CollisionShape2D
	var item_rectangle := item_shape.shape as RectangleShape2D
	item_rect.position.y -= ITEM_TOP_EXTENSION
	item_rect.size.y += ITEM_TOP_EXTENSION
	if not item_rectangle.size.is_equal_approx(item_rect.size):
		item_rectangle.size = item_rect.size
	item_body.global_transform = Transform2D(0.0, item_rect.get_center())
	item_shape.disabled = not facility.is_visible_in_tree() or facility.has_meta("facility_carrier")
	if facility.has_meta("facility_quarter_turn"):
		_keep_labels_upright(facility)

static func _legacy_walk_rect(facility: Node2D) -> Rect2:
	var bounds := Rect2()
	var pending: Array[Node] = [facility]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.name in [&"WalkFootprint", &"ItemFootprint"]:
			continue
		if node is CollisionShape2D and node.shape != null and node.get_parent() is PhysicsBody2D and node.get_parent().get_collision_layer_value(3):
			var local_rect: Rect2 = node.shape.get_rect()
			var rect: Rect2 = preload("res://Scripts/Core/InteractionGeometry.gd").world_rect(node.global_transform, local_rect.get_center(), local_rect.size)
			bounds = rect if not bounds.has_area() else bounds.merge(rect)
		pending.append_array(node.get_children())
	return bounds if bounds.has_area() else walk_rect(facility)

static func _remove_legacy_walk_layer(node: Node, walk_body: StaticBody2D, remove_walk: bool = true) -> void:
	if node == walk_body or node.name == "ItemFootprint":
		return
	if node is PhysicsBody2D:
		if remove_walk:
			node.set_collision_layer_value(3, false)
		node.set_collision_layer_value(5, false)
	for child: Node in node.get_children():
		_remove_legacy_walk_layer(child, walk_body, remove_walk)

static func _keep_labels_upright(node: Node) -> void:
	for child: Node in node.get_children():
		if child is Label:
			# Control/Label does not expose Node2D.global_rotation. Cancel the
			# rotation inherited from its Node2D parent through its local rotation.
			var parent_2d := child.get_parent() as Node2D
			child.rotation = -parent_2d.global_rotation if parent_2d != null else 0.0
		_keep_labels_upright(child)
