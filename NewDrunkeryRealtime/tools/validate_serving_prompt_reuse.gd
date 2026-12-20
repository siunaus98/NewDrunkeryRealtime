extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func ids(node: Node) -> Array[int]:
	var result: Array[int] = [node.get_instance_id()]
	for child: Node in node.get_children():
		result.append_array(ids(child))
	return result

func fixture(customer: String, slot: int, special: bool = false) -> Dictionary:
	return {"order_id": customer, "customer_id": customer, "target_slot": slot,
		"dish_item_id": Items.DISH_CRISP_PLATE_ID, "special_guest": special,
		"patience_duration": 100.0, "time_remaining": 40.0,
		"order_take_patience_duration": 75.0, "order_take_time_remaining": 30.0}

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	stop_ticks(main)
	paused = false
	var counter: Node = main.get_node("TestServingCounter")
	var manager: Node = main.get_node("OrderManager")
	manager.clear_orders()
	counter.slot_count = 2
	counter._on_waiting_orders_changed([fixture("first", 1), fixture("second", 2)])
	var world_ids: Array[int] = ids(counter.prompt_layer)
	var edge_ids: Array[int] = ids(counter.screen_edge_prompt_layer)
	var first_root: Node2D = counter.prompt_root_by_slot[0]
	var second_root: Node2D = counter.prompt_root_by_slot[1]
	var fill: ColorRect = first_root.get_meta("fill")
	check(first_root.visible and second_root.visible, "Each occupied slot owns one world prompt")
	check(is_equal_approx(fill.size.x / counter.order_prompt_bar_size.x, 0.4), "Waiting bar uses acceptance clock")
	check((first_root.get_meta("request_icon") as Label).visible, "Waiting prompt displays request icon")
	check(counter.screen_edge_prompt_by_slot.size() == 2, "Both waiting slots are tracked for edge arrows")
	counter._on_active_orders_changed([fixture("first", 1)])
	check(counter.prompt_fill_by_slot[0] == fill, "Acceptance reuses the same fill")
	check(not (first_root.get_meta("request_icon") as Label).visible and not (first_root.get_meta("key_label") as Label).visible, "Accepted prompt hides acceptance decorations")
	check(fill.color == counter.order_prompt_active_color, "Accepted normal guest uses active color")
	check(not counter.screen_edge_prompt_by_slot.has(0) and not counter.cached_screen_edge_prompt_by_slot[0].visible, "Accepted slot has no waiting edge arrow")
	counter._on_customer_progress_changed("first", 25.0, 100.0, false)
	check(is_equal_approx(fill.size.x / counter.order_prompt_bar_size.x, 0.25), "Accepted progress updates existing fill")
	counter._on_customer_progress_changed("first", 1.0, 75.0, true)
	check(is_equal_approx(fill.size.x / counter.order_prompt_bar_size.x, 0.25), "Future waiting course cannot overwrite accepted progress")
	for index: int in range(120):
		counter._on_waiting_orders_changed([fixture("next_%d" % index, 1, index % 2 == 0), fixture("second", 2)])
		counter._on_active_orders_changed([])
		counter._on_active_orders_changed([fixture("next_%d" % index, 1, index % 2 == 0)])
		counter.reset_state()
	check(ids(counter.prompt_layer) == world_ids, "120 accept/replace/reset cycles create no world prompt nodes")
	check(ids(counter.screen_edge_prompt_layer) == edge_ids, "120 accept/replace/reset cycles create no edge prompt nodes")
	check(not first_root.visible and not second_root.visible and counter.prompt_fill_by_slot.is_empty(), "Reset hides cached roots and clears active fills")
	check(counter.screen_edge_prompt_by_slot.is_empty(), "Reset clears active edge tracking")
	counter._on_waiting_orders_changed([fixture("boss", 1, true)])
	check(first_root.visible and not second_root.visible, "Next customer reuses only occupied slot")
	check(fill.color == counter.SPECIAL_GUEST_PROMPT_COLOR and (first_root.get_meta("request_icon") as Label).modulate == counter.SPECIAL_GUEST_PROMPT_COLOR, "Boss waiting prompt refreshes red semantic color")
	var edge: Control = counter.cached_screen_edge_prompt_by_slot[0]
	var style: StyleBoxFlat = edge.get_meta("panel_style")
	check(style.border_color == counter.SPECIAL_GUEST_PROMPT_COLOR, "Reused edge panel updates Boss color")
	counter._on_waiting_orders_changed([fixture("normal", 1)])
	check(fill.color == counter.order_prompt_ready_color and style.border_color == counter.order_prompt_ready_color, "Next normal guest clears previous Boss colors")
	var viewport: Viewport = counter.get_viewport()
	var saved_canvas: Transform2D = viewport.canvas_transform
	var slot_world: Vector2 = counter.to_global(counter._get_slot_center_local(0))
	viewport.canvas_transform = Transform2D(0, Vector2(root.get_visible_rect().size.x * 0.5, -10000) - slot_world)
	counter._update_screen_edge_prompt_positions()
	check(edge.visible and (edge.get_child(1) as Label).text == "^", "Offscreen slot shows up arrow")
	viewport.canvas_transform = Transform2D(0, Vector2(root.get_visible_rect().size.x * 0.5, 10000) - slot_world)
	counter._update_screen_edge_prompt_positions()
	check(edge.visible and (edge.get_child(1) as Label).text == "v", "Camera change updates reused edge direction")
	viewport.canvas_transform = Transform2D(0, root.get_visible_rect().size * 0.5 - counter.to_global(counter._get_slot_center_local(0)))
	counter._update_screen_edge_prompt_positions()
	check(not edge.visible, "Onscreen slot hides edge prompt")
	viewport.canvas_transform = saved_canvas
	var saved_position: Vector2 = counter.global_position
	counter.global_position += Vector2(128, 0)
	counter._update_prompt_positions()
	check(first_root.position.is_equal_approx(counter._get_order_prompt_local_position(0)), "Moved counter repositions cached prompt")
	counter.global_position = saved_position
	counter.reset_state()
	manager.set_orders(Groups.get_boss_special_orders(&"scarab"))
	manager.take_order_at_slot(1)
	check(not counter.screen_edge_prompt_by_slot.has(0), "Real sequential Boss acceptance hides arrow despite future waiting courses")
	for course: int in range(3):
		manager.complete_current_order(1)
		check(counter.prompt_root_by_slot[0] == first_root, "Real sequential completion reuses world root")
		check(not counter.screen_edge_prompt_by_slot.has(0), "No false acceptance arrow after sequential course")
	check(not first_root.visible and counter.prompt_fill_by_slot.is_empty(), "Final real course hides world prompt immediately")
	await process_frame
	check(ids(counter.prompt_layer) == world_ids and ids(counter.screen_edge_prompt_layer) == edge_ids, "Cached nodes survive deferred deletion frame")
	var world_ref: WeakRef = weakref(first_root)
	var edge_ref: WeakRef = weakref(edge)
	main.queue_free()
	await process_frame
	check(world_ref.get_ref() == null and edge_ref.get_ref() == null, "Scene teardown frees cached prompts")
	print("SERVING PROMPT REUSE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
