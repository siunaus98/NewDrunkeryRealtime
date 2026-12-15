extends SceneTree

var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)
func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 3})
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(6): await physics_frame
	paused = false
	stop(main)
	var tutorial: Node = main.get_node("TutorialController")
	var player: Node = main.get_node("Player")
	var camera: Camera2D = main.get_node("Camera2D")
	player.global_position = Vector2(3008, 1344)
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	player.set_physics_process(true)
	tutorial.set_process(true)
	await process_frame
	var previous := Vector2.INF
	var max_step := 0.0
	var origin: Vector2 = player.global_position
	var maximum_travel := 0.0
	for action: StringName in [&"move_left", &"move_right"]:
		Input.action_press(action)
		for frame in range(45):
			await physics_frame
			await process_frame
			check(tutorial.route_active and tutorial.target_label.visible, "Distant customer keeps its arrow during movement")
			var label: Label = tutorial.target_label
			var rendered := label.get_global_transform_with_canvas().origin
			check(rendered.is_equal_approx(label.position), "Rendered arrow stays in HUD coordinates despite camera movement")
			# A later camera scroll must never translate the rendered HUD arrow.
			camera.global_position += Vector2(3, -2)
			camera.force_update_scroll()
			check(label.get_global_transform_with_canvas().origin.is_equal_approx(rendered), "Late camera update does not displace the arrow")
			if previous != Vector2.INF: max_step = maxf(max_step, rendered.distance_to(previous))
			previous = rendered
			maximum_travel = maxf(maximum_travel, player.global_position.distance_to(origin))
			if DisplayServer.get_name() != "headless" and frame == 20:
				RenderingServer.force_draw(false)
				await RenderingServer.frame_post_draw
				var output := ProjectSettings.globalize_path("res://../_artifact_work/tutorial_arrow_motion_final")
				DirAccess.make_dir_recursive_absolute(output)
				root.get_texture().get_image().save_png(output.path_join(String(action) + ".png"))
		Input.action_release(action)
	check(maximum_travel > 120, "Actual movement inputs move the player while tracking the arrow")
	check(player.global_position.distance_to(origin) < 100, "Player completes the return movement")
	check(max_step < 12, "Arrow stays smooth across movement and direction reversal: " + str(max_step))
	# Keep the enlarged size and the slow 10px floating animation.
	check(tutorial.target_label.get_theme_font_size("font_size") == 64, "Large arrow remains enabled")
	tutorial.set_process(false)
	tutorial.highlight_clock = 0
	tutorial._update_highlights()
	var base: Vector2 = tutorial.target_label.position
	tutorial.highlight_clock = .8
	tutorial._update_highlights()
	check(tutorial.target_label.position.is_equal_approx(base + Vector2(0, 10)), "Slow floating amplitude remains 10 screen pixels")
	main.free()
	print("TUTORIAL ARROW MOTION: %d failures; maximum frame movement %.3f px" % [failures.size(), max_step])
	quit(0 if failures.is_empty() else 1)
