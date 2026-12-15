extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func snapshot(filename: String) -> void:
	for frame: int in range(5):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	var path := "res://_artifact_work/customer_queue_" + filename + ".png"
	print("Queue screenshot: ", path, " result=", root.get_texture().get_image().save_png(path))

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	paused = false
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.day_transition_active = false
	flow.input_release_guard_active = false
	flow.progression_state.day_index = 0
	flow._refresh_order_groups_for_current_day()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	flow._enter_prepare_phase()
	flow._start_wave_phase()
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.toast_layer.hide()
	while flow._get_flyer_slot() > 0:
		flow.customer_arrivals.remaining = 0.0
		flow._tick_customer_arrivals(0)
	for arrival: int in range(4):
		flow.customer_arrivals.remaining = 0.0
		flow._tick_customer_arrivals(0)
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position_smoothing_enabled = false
	camera.position = main.get_node("AssemblyStation").position + Vector2(0, -150)
	camera.zoom = Vector2.ONE * 0.6
	camera.reset_smoothing()
	camera.force_update_scroll()
	flow._update_run_status_hud()
	for counter: Node in get_nodes_in_group("serving_counters"):
		counter._update_prompt_layer()
		counter._process(0)
	await snapshot("waiting")
	flow.customer_traffic.waiting_guests.front().remaining = 6.0
	flow._update_customer_queue_hud()
	await snapshot("urgent")
	flow.customer_arrivals.remaining = 100.0
	flow._tick_customer_arrivals(6)
	await snapshot("loss")
	main.queue_free()
	await process_frame
	quit()
