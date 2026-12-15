extends "res://tools/validate_conveyor_auto_feed.gd"

const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.toast_layer.hide()
	flow.progression_state.day_index = 4
	flow._sync_serving_counters_to_day()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.run_status_hud.set_status_visible(true)
	flow.run_status_hud.update_day_clock(flow.run_context, 120, 60, 180)
	var manager: Node = main.get_node("OrderManager")
	var orders: Array[Dictionary] = []
	var ids: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_ROYAL_ROAST_PLATE_ID, Items.DISH_FOWL_POT_ID]
	for slot in range(1, 5):
		orders.append(Groups._order("preview_%d" % slot, slot, ids[slot - 1], 0))
	for source: Dictionary in Groups.get_boss_special_orders(&"quicksand"):
		var entry := source.duplicate(true)
		entry.target_slot = 5
		orders.append(entry)
	manager.set_orders(orders)
	for slot in range(1, 6): manager.take_order_at_slot(slot)
	manager._process(15)
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position_smoothing_enabled = false
	camera.position = Vector2(2304, 1190)
	camera.zoom = Vector2.ONE * .67
	camera.reset_smoothing()
	main.get_node("Player").position = Vector2(2304, 1600)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work/service_difficulty_20261207"))
	for expanded: bool in [true, false]:
		main.get_node("OrderHud").set_visibility_mode(expanded, true)
		await settle()
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://_artifact_work/service_difficulty_20261207/service_%s.png" % ("expanded" if expanded else "collapsed"))
	main.free()
	await process_frame
	quit()
