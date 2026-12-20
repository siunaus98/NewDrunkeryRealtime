extends SceneTree

const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const Cargo = preload("res://Scripts/Facilities/FacilityItems.gd")
var checks := 0
var failures: Array[String] = []
var main: Node
var player: CharacterBody2D
var map: Node2D

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func settle() -> void:
	for frame in range(3):
		await physics_frame
		await process_frame

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	map = main.get_node("PrototypeMap")
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations") + get_nodes_in_group("loose_items"):
		if is_instance_valid(node): node.free()
	await settle()
	await _walls()
	await _map_edges()
	await _boundaries()
	await _footprints()
	main.queue_free()
	await process_frame
	print("ITEM BOUNDARIES AND WALL SLIDE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _walls() -> void:
	var origin: Vector2 = map.get_kitchen_zone_bounds().get_center()
	var actor_shape: CollisionShape2D = player.get_node("CollisionShape2D")
	var radius: float = actor_shape.shape.radius
	for rotation in range(4):
		var normal := Vector2.RIGHT.rotated(rotation * PI * .5).round()
		var tangent := normal.orthogonal()
		var wall := StaticBody2D.new()
		wall.collision_layer = 4
		wall.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = Vector2(16, 600) if normal.x != 0 else Vector2(600, 16)
		shape.shape = rectangle
		wall.add_child(shape)
		wall.position = origin
		main.add_child(wall)
		await settle()
		for gap in [-2.0, -.05, 0.0, .01, .1, 1.0]:
			for side in [-1.0, 1.0]:
				player.position = origin - normal * (8 + radius + gap) - actor_shape.position
				var before := player.position
				var direction: Vector2 = (normal + tangent * float(side)).normalized()
				for frame in range(12):
					player.push_controller.move_with_axis_separation(direction * 4, direction * 240, 240, false)
					player.push_controller.clamp_to_map_bounds()
				var moved := player.position - before
				check(moved.dot(tangent * side) > 30.0, "Wall %d gap %.2f diagonal %d slides at reduced speed (%s)" % [rotation, gap, int(side), moved])
				check(moved.dot(tangent * side) < 35.0, "Wall slide preserves diagonal component rather than accelerating to full speed")
				check(moved.dot(normal) <= maxf(gap, 0.0) + .05, "Wall %d diagonal cannot penetrate" % rotation)
			player.position = origin - normal * (8 + radius + gap) - actor_shape.position
			var before := player.position
			player.push_controller.move_with_axis_separation(normal * 48, normal * 240, 240, false)
			check((player.position - before).dot(normal) <= maxf(gap, 0.0) + .05, "Wall %d straight movement stops" % rotation)
		wall.free()
		await settle()

func _map_edges() -> void:
	var controller: RefCounted = player.push_controller
	for region_id: StringName in [&"top", &"kitchen"]:
		var bounds: Rect2 = map.get_region_bounds(region_id)
		var normals: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT]
		normals.append(Vector2.UP if region_id == &"top" else Vector2.DOWN)
		for normal: Vector2 in normals:
			var tangent := normal.orthogonal()
			var edge: Vector2 = bounds.get_center() + normal * (bounds.size * .5 - controller.edge_padding)
			for gap: float in [0.0, .01, .5, 3.0]:
				for side: float in [-1.0, 1.0]:
					player.global_position = edge - normal * gap
					controller.last_playable_position = edge - normal * 8
					var before := player.global_position
					var direction := (normal + tangent * side).normalized()
					var safe := true
					for frame in range(60):
						controller.move_with_axis_separation(direction * 4, direction * 240, 240, false)
						controller.clamp_to_map_bounds()
						safe = safe and map.is_point_in_playable_area(player.global_position, controller.edge_padding)
					var progress := (player.global_position - before).dot(tangent * side)
					check(safe, "Actual %s map boundary %s gap %.2f remains playable" % [region_id, normal, gap])
					check(progress > 160 and progress < 172, "Actual %s map edge %s gap %.2f slides both diagonals without losing tangent (%f)" % [region_id, normal, gap, progress])

func _boundaries() -> void:
	# Use outside edges of the top combat area, not its southern kitchen gate.
	for direction: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		var bounds: Rect2 = map.get_kitchen_zone_bounds() if direction == Vector2.DOWN else map.get_region_bounds(&"top")
		var edge := bounds.get_center() + direction * (bounds.size * .5 - Vector2.ONE * 28)
		var belt: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
		belt.position = edge - direction * 100
		belt.direction_quarter_turn = posmod(roundi(direction.angle() / (PI * .5)), 4)
		main.add_child(belt)
		stop(belt)
		var item: CharacterBody2D = Cargo.drop(main, edge, {"item_id": &"plate", "payload": {"items": []}})
		stop(item)
		await settle()
		var safe := true
		for frame in range(80):
			item.apply_player_push(direction, 520, direction * 1200, direction * 8)
			item._physics_process(1.0 / 60)
			safe = safe and map.is_point_in_playable_area(item.get_push_center(), Vector2.ONE * item.collision_radius)
		check(safe, "Player shove plus conveyor/inertia cannot leave actual map (%s)" % direction)
		var trailer: CharacterBody2D = Cargo.drop(main, item.position - direction * 42, {"item_id": &"plate"})
		stop(trailer)
		var actor_shape: CollisionShape2D = player.get_node("CollisionShape2D")
		player.position = trailer.get_push_center() - direction * 200 - actor_shape.position
		await settle()
		safe = true
		var before_player := player.position
		for frame in range(120):
			player.push_controller.push_nearby_items(1.0 / 60, direction * 1200, 240, 5, true)
			player.push_controller.move_with_axis_separation(direction * 12, direction * 1200, 240, true)
			player.push_controller.clamp_to_map_bounds()
			trailer._physics_process(1.0 / 60)
			item._physics_process(1.0 / 60)
			for cargo: Node in [item, trailer]:
				safe = safe and map.is_point_in_playable_area(cargo.get_push_center(), Vector2.ONE * cargo.collision_radius)
		check(safe, "Real player dash into queued conveyor items remains inside map (%s)" % direction)
		check((player.position - before_player).dot(direction) > 0, "Real player contacts and pushes queue (%s): from %s to %s trailer %s edge %s" % [direction, before_player, player.position, trailer.position, edge])
		var spin_center: Vector2 = item.get_push_center()
		item.spin_velocity = 16
		item._update_spin(.2)
		check(item.get_push_center().is_equal_approx(spin_center), "Spinning cannot orbit collision centre outside boundary")
		trailer.free()
		item.free()
		belt.free()
		await settle()

func _footprints() -> void:
	var origin: Vector2 = map.get_kitchen_zone_bounds().get_center()
	var fixtures: Array[Node2D] = []
	for path: String in ["test_table", "cooking_station", "assembly_station", "ingredient_storage_cabinet", "fixed_barrel_blocker"]:
		fixtures.append(load("res://Scenes/Restaurant/%s.tscn" % path).instantiate())
	fixtures.append(preload("res://Scripts/Kitchen/PlateSink.gd").new())
	fixtures.append(preload("res://Scripts/Kitchen/TrashBin.gd").new())
	for entry: Dictionary in Catalog.ENTRIES:
		fixtures.append(Catalog.create(entry.id))
	var fixed_counter: Node2D = load("res://Scenes/Restaurant/test_serving_counter.tscn").instantiate()
	fixed_counter.movable_by_player = false
	fixtures.append(fixed_counter)
	for fixture: Node2D in fixtures:
		fixture.position = origin
		main.add_child(fixture)
		stop(fixture)
		for turn in range(4 if not fixture.is_in_group("assembly_stations") else 1):
			if turn > 0: Geometry.rotate_facility(fixture)
			Geometry.refresh_footprint(fixture)
			Geometry.refresh_footprint(fixture)
			await settle()
			var label := "%s turn %d" % [fixture.name, turn]
			var item_body := fixture.get_node_or_null("ItemFootprint") as StaticBody2D
			check(item_body != null and item_body.collision_layer == 16, label + " has stable item collision layer")
			if item_body == null: continue
			check(item_body.global_scale.is_equal_approx(Vector2.ONE) and is_zero_approx(item_body.global_rotation), label + " uses unscaled world collision")
			var rectangle: RectangleShape2D = item_body.get_node("Shape").shape
			var item_rect := Rect2(item_body.global_position - rectangle.size * .5, rectangle.size)
			var walk_rect := Geometry.walk_rect(fixture) if fixture.has_node("WalkFootprint") else Geometry._legacy_walk_rect(fixture)
			check(is_equal_approx(item_rect.position.x, walk_rect.position.x) and item_rect.end.is_equal_approx(walk_rect.end) and item_rect.position.y < walk_rect.position.y, label + " only extends upper edge")
			var item: CharacterBody2D = Cargo.drop(main, Vector2(origin.x, item_rect.position.y - 30), {"item_id": &"plate"})
			stop(item)
			await settle()
			item.apply_player_push(Vector2.DOWN, 520, Vector2.DOWN * 1200, Vector2.DOWN * 150)
			check(item.get_push_center().y <= item_rect.position.y - item.collision_radius + .1, label + " loose item stops above art")
			fixture.set_meta("facility_carrier", weakref(player))
			Geometry.refresh_footprint(fixture)
			await settle()
			check(item_body.get_node("Shape").disabled, label + " carrying disables item body")
			fixture.remove_meta("facility_carrier")
			fixture.hide()
			Geometry.refresh_footprint(fixture)
			check(item_body.get_node("Shape").disabled, label + " hidden facility has no phantom collision")
			fixture.show()
			fixture.position += Vector2(128, 0)
			check(item_body.global_position.x > item_rect.get_center().x + 127, label + " item body follows moving facility immediately")
			fixture.position -= Vector2(128, 0)
			item.free()
		fixture.free()
		await settle()
