extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
var main: Node
var flow: Node

func _initialize() -> void: call_deferred("run")

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func capture(name_value: String) -> void:
	for frame in range(6):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	var dir := "res://../artifacts/banquet_and_popular"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	root.get_texture().get_image().save_png(dir + "/" + name_value + ".png")

func run() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(8): await process_frame
	stop(main)
	flow = main.get_node("LevelFlowController")
	paused = false
	flow.progression_state.reset(1000, 6, 531)
	flow.progression_state.unlock_dishes(Items.get_all_dish_ids())
	flow._refresh_order_groups_for_current_day()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	flow._sync_serving_counters_to_day()
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.set_overlay_visible(false)
	var camera: Camera2D = main.get_node("Camera2D")
	camera.global_position = Vector2(2304, 1100)
	camera.zoom = Vector2.ONE * 0.57
	camera.reset_physics_interpolation()
	camera.force_update_scroll()
	flow.player.global_position = Vector2(2304, 1600)
	flow._enter_prepare_phase()
	flow.overlay_controller.hide_toast()
	flow._update_run_status_hud()
	flow._update_day_clock()
	await capture("popular_hud")
	flow._open_menu_dish_overlay()
	await capture("popular_menu")
	flow.daily_menu_planner.hide()
	flow.overlay_controller.set_overlay_visible(false)
	paused = false
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow._arrive_special_guest()
	var transitions: Array = flow.get_children().filter(func(node: Node) -> bool: return node.get_script() == load("res://Scripts/UI/BossBanquetArrival.gd"))
	var transition: Node = transitions[0]
	transition.set_process(false)
	transition._process(0.65)
	await capture("banquet_arrival")
	transition._process(3.0)
	for table: Node in get_nodes_in_group("serving_counters"): table._process(0.0)
	flow.order_manager.special_guest_time_remaining = 276.0
	flow.order_manager._process(0)
	flow._update_run_status_hud()
	flow._update_day_clock()
	await capture("banquet_hud")
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	camera.zoom = Vector2.ONE * 0.42
	camera.force_update_scroll()
	flow._update_run_status_hud()
	flow._update_day_clock()
	await capture("banquet_hud_720p")
	paused = false
	main.queue_free()
	await process_frame
	print("BANQUET AND POPULAR PREVIEWS SAVED")
	quit()
