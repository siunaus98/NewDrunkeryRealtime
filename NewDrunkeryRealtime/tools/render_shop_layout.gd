extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		_stop(child)

func _capture(file_name: String) -> void:
	for frame in range(6):
		await process_frame
		if DisplayServer.get_name() == "headless":
			continue
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("res://../_artifact_work/shop_layout_20261127/" + file_name + ".png")

func _check_contents(shop: Node) -> void:
	for panel: Panel in shop.shop_item_panels:
		var content: Control = panel.get_child(0).get_child(0)
		if not panel.get_global_rect().grow(1).encloses(content.get_global_rect()):
			failures += 1
			push_error("Content escapes shop card: " + str(panel.size) + " / " + str(content.size))
		var scrollbar: Rect2 = shop.shop_scroll.get_v_scroll_bar().get_global_rect()
		if panel.get_global_rect().end.x > scrollbar.position.x - 23:
			failures += 1
			push_error("Shop card touches the scrollbar")

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	_stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.overlay_controller.set_transition_visible(false)
	flow.input_release_guard_active = false
	flow._open_night_shop_overlay()
	var shop: Node = flow.night_shop_controller
	for category in range(4):
		shop.selected_shop_category_index = category
		shop.selected_shop_index = -1
		shop._refresh_night_shop_overlay()
		shop.move_selection_2d(1, 0)
		await _capture("shop_" + str(category))
		_check_contents(shop)
	shop.selected_shop_category_index = 2
	shop.selected_shop_index = shop._get_shop_item_indices_for_category(2).back()
	shop._refresh_night_shop_overlay()
	await _capture("facilities_last")
	# Layout must remain usable if the logical viewport is made narrower.
	for viewport_size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		for category in range(4):
			shop.selected_shop_category_index = category
			shop.selected_shop_index = -1
			shop._refresh_night_shop_overlay()
			await _capture("compact_%d_%d" % [viewport_size.x, category])
			_check_contents(shop)
	root.content_scale_size = Vector2i(1920, 1080)
	root.size = Vector2i(1920, 1080)
	flow._open_menu_dish_overlay()
	var menu: Node = flow.menu_dish_select_controller
	var offers: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CAMEL_DOUBLE_ROAST_ID, Items.DISH_SPICED_LAMB_ID, Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID]
	menu.prepare_for_open(offers, offers, 8, -1)
	await _capture("menu_icons")
	menu.offer_selection_index = 3
	menu.refresh_cards()
	await _capture("menu_last")
	main.queue_free()
	paused = false
	await process_frame
	print("Shop card layout: %d failures" % failures)
	quit(0 if failures == 0 else 1)
