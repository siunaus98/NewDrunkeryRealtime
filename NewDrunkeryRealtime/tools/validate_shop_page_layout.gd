extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(8):
		await process_frame

func check_shop(flow: Node, context: String) -> void:
	var overlay: Node = flow.overlay_controller
	var shop: Node = flow.night_shop_controller
	check(not overlay.cards_scroll.visible, context + ": unused card viewport is hidden")
	check(not is_instance_valid(flow.daily_menu_planner) or not flow.daily_menu_planner.visible, context + ": planner is hidden")
	var bounds: Rect2 = overlay.overlay_content.get_global_rect()
	var products: Rect2 = shop.shop_scroll.get_global_rect()
	check(products.position.y < bounds.position.y + bounds.size.y * 0.4, context + ": products begin below the header")
	check(products.size.y > bounds.size.y * 0.65, context + ": products use the available panel height")
	check(bounds.grow(1).encloses(products), context + ": products stay inside the panel")
	if shop.selected_shop_category_index == 3:
		for panel: Panel in shop.shop_item_panels:
			for label_name: String in ["FrozenQuantity", "FrozenStock", "ProductPrice"]:
				var label: Label = panel.find_child(label_name, true, false)
				check(label != null, context + ": frozen food has " + label_name)
				if label == null:
					continue
				check(label.get_line_count() == 1, context + ": " + label_name + " stays on one line")
				check(panel.get_global_rect().grow(1).encloses(label.get_global_rect()), context + ": " + label_name + " stays inside its card")

func _run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var flow: Node = main.get_node("LevelFlowController")
	flow.set_process(false)
	flow.overlay_controller.set_transition_visible(false)
	flow.input_release_guard_active = false
	for viewport: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.content_scale_size = viewport
		root.size = viewport
		flow._open_night_shop_overlay()
		await settle()
		check_shop(flow, "Direct shop %s" % viewport)
		for category in range(4):
			flow.night_shop_controller.selected_shop_category_index = category
			flow.night_shop_controller.selected_shop_index = -1
			flow.night_shop_controller._refresh_night_shop_overlay()
			await settle()
			check_shop(flow, "Category %d %s" % [category, viewport])
		flow._open_menu_dish_overlay()
		await settle()
		check(flow.daily_menu_planner.visible, "Menu planner opens after the shop")
		flow._open_night_shop_overlay()
		await settle()
		check_shop(flow, "Menu to shop %s" % viewport)
		if OS.get_cmdline_user_args().has("--capture"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://_artifact_work/shop_fixed_%d.png" % viewport.x)
	main.queue_free()
	paused = false
	await process_frame
	print("SHOP PAGE LAYOUT: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
