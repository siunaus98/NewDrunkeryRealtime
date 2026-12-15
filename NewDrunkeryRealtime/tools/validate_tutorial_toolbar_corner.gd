extends SceneTree

var checks := 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5): await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial":true})
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	var tutorial: Node = main.get_node("TutorialController")
	var status: Node = main.get_node("RunStatusHud")
	for window_size: Vector2i in [Vector2i(1920,1080), Vector2i(1280,720), Vector2i(2560,1440)]:
		root.size = window_size
		root.content_scale_size = Vector2i(1920,1080)
		await settle()
		for chapter in range(tutorial.TITLES.size()):
			tutorial.step = chapter
			tutorial.checklist.text = "已完成 0 / 4"
			tutorial.info_page = 1
			tutorial._update_lesson_hud_visibility()
			await settle()
			tutorial._update_lesson_hud_visibility()
			var rect: Rect2 = tutorial.actions.get_global_rect()
			check(is_equal_approx(rect.end.x, root.get_visible_rect().end.x - 26) and is_equal_approx(rect.position.y, 24), "Toolbar stays at screen corner, size %d chapter %d" % [window_size.x, chapter])
			check(root.get_visible_rect().encloses(rect), "Toolbar stays fully visible")
			for meter: Control in [status.magic_panel, status.day_clock, status.reputation_panel]:
				if meter.visible:
					check(not rect.intersects(meter.get_global_rect()), "Teaching meter clears toolbar")
					check(not tutorial.panel.get_global_rect().intersects(meter.get_global_rect()), "Teaching meter clears bottom dialogue")
			if OS.get_cmdline_user_args().has("--capture") and chapter in [0,tutorial.SKILLS] and window_size.x == 1920:
				await RenderingServer.frame_post_draw
				var directory := "res://../_artifact_work/tutorial_toolbar/"
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
				root.get_texture().get_image().save_png(directory + "chapter_%d.png" % chapter)
	main.queue_free()
	await process_frame
	print("TUTORIAL TOOLBAR CORNER: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
