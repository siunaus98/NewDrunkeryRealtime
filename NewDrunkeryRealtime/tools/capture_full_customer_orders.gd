extends SceneTree

## Render the production scene and order UI with seven ordinary guests and one Boss.
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
var main: Node
var flow: Node
var hud: Node
var manager: Node
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func settle() -> void:
	for frame: int in range(6):
		await process_frame

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop(child)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func capture(filename: String) -> void:
	await settle()
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://_artifact_work/%s.png" % filename) == OK, "Screenshot saves: " + filename)

func populate() -> void:
	var dishes: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_RED_ID, Items.DISH_ROYAL_ROAST_PLATE_ID, Items.DRINK_QINGMEI_WINE_ID, Items.DISH_OASIS_HOTPOT_ID]
	var orders: Array[Dictionary] = []
	for slot: int in range(1, 8):
		orders.append(Groups._order("preview_%d" % slot, slot, dishes[slot - 1], 160))
	for source: Dictionary in Groups.get_boss_special_orders(&"quicksand"):
		var order := source.duplicate(true)
		order["target_slot"] = 8
		orders.append(order)
	manager.set_orders(orders)
	for slot: int in range(1, 9):
		check(manager.take_order_at_slot(slot), "Guest accepts at table %d" % slot)
	# Serve the first two real Boss courses so the full main recipe is visible.
	for course: int in range(2):
		var current: Dictionary = manager.get_active_order_for_slot(8)
		manager.complete_current_order(8, true, String(current.order_id))
	for slot: int in range(1, 8):
		var customer: Dictionary = manager.customers["slot:%d" % slot]
		customer["time_remaining"] = float(customer.patience_duration) * (.35 + float(slot) * .075)
	manager.special_guest_time_remaining = manager.special_guest_patience_duration * .65
	manager._process(0.0)
	manager.orders_changed.emit(manager.get_active_orders())
	if is_instance_valid(flow.run_status_hud.service_rewards):
		flow.run_status_hud.service_rewards.clear_rewards()
	flow.run_context.selected_order_group = {"boss_special_guest": true}
	flow.run_context.special_guest_arrived = true
	flow.run_status_hud.update_day_clock(flow.run_context, 0, 60, 90)
	flow.run_status_hud.set_gold(268)
	flow.run_status_hud.set_magic(8, 14)
	flow.run_status_hud.set_reputation(82, 100, false)
	check(hud.order_cards.size() == 8 and manager.customers.size() == 8, "Seven ordinary guests plus one Boss occupy eight cards")
	check(manager.get_active_order_for_slot(8).customer_order_index == 2, "Boss displays its real third course")

func inspect_layout() -> void:
	var previous := Rect2()
	for card: Control in hud.order_cards.values():
		if not card.visible:
			continue
		var rect := card.get_global_rect()
		check(is_zero_approx(rect.position.y), "Visible order cards stay on the first row")
		check(root.get_visible_rect().encloses(rect), "Card fits viewport")
		check(not previous.intersects(rect), "Adjacent cards do not overlap")
		previous = rect
		for exclusion: Rect2 in flow.run_status_hud.get_order_exclusion_rects():
			check(not rect.intersects(exclusion), "Cards clear resource meters")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work"))
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	paused = false
	flow = main.get_node("LevelFlowController")
	hud = main.get_node("OrderHud")
	manager = main.get_node("OrderManager")
	flow.input_release_guard_active = false
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.toast_layer.hide()
	flow.progression_state.day_index = 6
	flow._sync_serving_counters_to_day()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.run_status_hud.set_status_visible(true)
	populate()
	for viewport: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = viewport
		root.content_scale_size = viewport
		await settle()
		for expanded: bool in [true, false]:
			hud.set_visibility_mode(expanded, true)
			await settle()
			inspect_layout()
			await capture("full_customers_%d_%s" % [viewport.x, "expanded" if expanded else "collapsed"])
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	manager.clear_orders()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	flow.run_status_hud.update_day_clock(flow.run_context, 0, 60, 90)
	await capture("time_bar_night_grey")
	flow.run_context.special_guest_arrived = false
	flow.run_context.selected_order_group.clear()
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	flow.run_status_hud.update_day_clock(flow.run_context, 240, 60, 180)
	await capture("time_bar_combat_icon")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.run_status_hud.update_day_clock(flow.run_context, 160, 60, 180)
	await capture("time_bar_ale_icon")
	main.queue_free()
	await process_frame
	print("FULL CUSTOMER CAPTURES: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
