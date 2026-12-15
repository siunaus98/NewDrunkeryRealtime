extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Placement = preload("res://Scripts/Player/FacilityPlacementQuery.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for _i in range(3):
		await physics_frame
		await process_frame

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop(child)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await settle()
	paused = false
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	var player: Node2D = main.get_node("Player")
	var map: Node2D = main.get_node("PrototypeMap")
	var counters: Array = get_nodes_in_group("serving_counters")
	check(counters.size() == 7, "All seven serving counters are available")
	counters = counters.filter(func(counter: Node2D) -> bool: return is_zero_approx(counter.rotation))
	check(counters.size() == 3, "Three serving counters remain along the bottom")
	check(int(map.rows) == 16, "Facility grid includes the kitchen row directly in front of serving counters")
	var propertyless_fixture := Node2D.new()
	check(not Placement._is_serving_counter_front_feed_space(counters[0].get_node("ItemBlocker"), propertyless_fixture, Rect2(), player), "Missing facility_type safely skips the belt-only exception")
	propertyless_fixture.free()
	for counter: Node2D in counters:
		var table_cell: Vector2i = map.get_cell_for_point(counter.global_position)
		var front_cell := table_cell + Vector2i.UP
		var front_center := map.to_global(Vector2(front_cell) * map.get_tile_size() + map.get_tile_size() * 0.5)
		var belt: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
		belt.facility_type = &"conveyor"
		belt.global_position = front_center
		main.add_child(belt)
		stop(belt)
		# Stand one cell above the target and face down, matching the actual drop flow.
		player.global_position = map.to_global(Vector2(front_cell + Vector2i.UP) * map.get_tile_size() + map.get_tile_size() * 0.5)
		player.aim_direction = Vector2.DOWN
		var placement := Placement.calculate(player, belt)
		check(placement.get("valid", false), "Actual preview accepts conveyor in front of table %d at %s" % [counter.slot_number_offset + 1, front_cell])
		if placement.get("valid", false):
			check(map.get_cell_for_point(placement.position) == front_cell, "Preview targets the intended front cell for table %d" % (counter.slot_number_offset + 1))
		belt.free()
	main.queue_free()
	await process_frame
	print("BOTTOM ROW FACILITY PLACEMENT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
