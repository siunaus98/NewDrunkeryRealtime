extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")

func _initialize() -> void: call_deferred("run")

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func run() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(8): await process_frame
	stop(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	flow.progression_state.day_index = 6
	flow._sync_serving_counters_to_day()
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.set_overlay_visible(false)
	flow.overlay_controller.hide_toast()
	flow.run_status_hud.set_status_visible(true)
	var orders: Array[Dictionary] = []
	for slot in range(1, 8):
		orders.append(Groups._order("layout-%d" % slot, slot, [Items.DRINK_GOLD_ALE_ID, Items.DRINK_DOUBLE_FERMENT_ID, Items.DRINK_ROYAL_AGED_ID][(slot - 1) % 3], 0))
	flow.order_manager.set_orders(orders)
	for slot in range(1, 8): flow.order_manager.take_order_at_slot(slot)
	var player: Node2D = main.get_node("Player")
	player.global_position = Vector2(2304, 1280)
	var camera: Camera2D = main.get_node("Camera2D")
	camera.global_position = Vector2(2304, 1100)
	camera.zoom = Vector2.ONE * 0.57
	camera.reset_physics_interpolation()
	camera.force_update_scroll()
	for table: Node in get_nodes_in_group("serving_counters"):
		table._process(0.0)
	var runtime: RefCounted = player.get_blessing_controller()
	runtime.notify_effect("手抖刀法", "切菜瞬间完成！")
	runtime.notify_effect("致命节奏", "攻击速度 +30% · 3层 · 3秒")
	var feedback: Node = player.get_node("ProcFeedback")
	feedback.set_process(false)
	feedback._process(0.12)
	for frame in range(6):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	var directory := "res://../artifacts/proc_orders_tables"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var error := root.get_texture().get_image().save_png(directory + "/layout_and_feedback.png")
	print("TABLE AND FEEDBACK CAPTURE: ", error)
	main.queue_free()
	await process_frame
	quit(error)
