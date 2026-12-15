extends SceneTree

class ProbeController extends "res://Scripts/Core/ScarabMechanismController.gd":
	var live_checks := 0
	var opened_cells: Array[Vector2i] = []
	func _is_navigation_point_walkable(point: Vector2, _scarab: Node2D, _target: Node2D = null, _exclude: Array = []) -> bool:
		live_checks += 1
		return Vector2i(floori(point.x / 32.0), floori(point.y / 32.0)) in opened_cells

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var controller := ProbeController.new()
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 8, 8)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	# Nearby blocked cells are common around a cabinet; a valid published
	# route must not trigger 25 redundant physics probes for every approach.
	for y in range(5): grid.set_point_solid(Vector2i(4, y))
	var start := Vector2i(1, 2)
	var finish := Vector2i(6, 2)
	for actor in range(5):
		var route := controller._get_live_endpoint_path(grid, Vector2.ZERO, 32.0, start, finish)
		check(not route.is_empty() and route.front() == start and route.back() == finish, "Published route reaches the cabinet's side")
		for cell in route:
			check(not grid.is_point_solid(cell), "Published route does not cross a blocked cell")
	check(controller.live_checks == 0, "Five actors reuse published routing without live footprint repair")
	# Newly lifted cabinet: stale snapshot still closes a full separating wall.
	for y in range(8): grid.set_point_solid(Vector2i(4, y))
	controller.opened_cells.assign([Vector2i(4, 2)])
	finish = Vector2i(5, 2)
	var repaired := controller._get_live_endpoint_path(grid, Vector2.ZERO, 32.0, start, finish)
	check(not repaired.is_empty() and Vector2i(4, 2) in repaired, "A failed published route still repairs a genuinely opened local passage")
	check(grid.is_point_solid(Vector2i(4, 2)), "Live repair leaves the shared snapshot unchanged")
	controller.opened_cells.clear()
	check(controller._get_live_endpoint_path(grid, Vector2.ZERO, 32.0, start, finish).is_empty(), "A closed passage stays unreachable after reclosure")
	check(grid.is_point_solid(Vector2i(4, 2)), "Reclosure cannot inherit a prior actor's temporary patch")
	grid.set_point_solid(finish)
	controller.opened_cells.assign([Vector2i(4, 2)])
	check(not controller._get_live_endpoint_path(grid, Vector2.ZERO, 32.0, start, finish).is_empty(), "Authoritative live destination still supports an endpoint whose old cell was solid")
	check(grid.is_point_solid(finish), "Endpoint repair is restored before another actor queries")
	controller.free()
	print("SEVENTH BATCH NAVIGATION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
