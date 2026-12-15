extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 1})
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(8): await process_frame
	paused = false
	var tutorial: Node = main.get_node("TutorialController")
	var player: Node = main.get_node("Player")
	var flow: Node = main.get_node("LevelFlowController")
	check(flow.tutorial_mode and player._is_tutorial_mode(), "Tutorial mode is visible to the player controller")
	check(tutorial.CONTINUOUS_LAYOUT.AssemblyStation == Vector2(1280, 1472), "Assembly station's four-by-three footprint aligns to grid")
	check(tutorial.CONTINUOUS_LAYOUT.PlateSink == Vector2(256, 1088), "Plate sink footprint is centered on its two cells")
	player.global_position = tutorial.CONTINUOUS_LAYOUT.PlateSink + Vector2(0, 96)
	check(player._is_facility_rearrange_allowed(), "Tutorial allows facility pickup and placement")
	var assembly: Node = main.get_node("AssemblyStation")
	assembly.set_meta("tutorial_facility_move_enabled", true)
	check(player._tutorial_allows_facility_move(assembly), "A lesson may explicitly enable one facility move")
	assembly.set_meta("tutorial_facility_move_enabled", false)
	check(player._is_facility_rearrange_allowed(), "Facility move remains available after the lesson")
	main.free()
	print("TUTORIAL FACILITY LOCK: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
