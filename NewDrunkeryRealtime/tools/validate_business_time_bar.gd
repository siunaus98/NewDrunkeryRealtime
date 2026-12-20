extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func settle() -> void:
	for i in range(5): await process_frame

func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://_artifact_work/time_bar_%s.png" % name)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	flow.input_release_guard_active = false
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.hide_toast()
	var status: Node = flow.run_status_hud
	var time_bar: Control = status.day_clock
	var bar: Control = time_bar.progress_layer
	var context: Context = flow.run_context
	context.state = Context.LevelState.PREPARE_PHASE
	context.selected_order_group = {"prepare_duration":60.0,"service_duration":180.0}
	status.set_status_visible(true)
	status.update_day_clock(context, 240, 60, 180)
	check(is_equal_approx(bar.get_phase_rect(true).size.y / bar.get_track_rect().size.y, .25), "Preparation occupies its actual quarter of total schedule")
	check(is_equal_approx(bar.get_remaining_rect(true).size.y, 61) and is_equal_approx(bar.get_remaining_rect(false).size.y, 183), "Full schedule lights both stages")
	check(bar.countdown.visible and bar.countdown.text == "60s" and not bar.is_processing(), "Preparation shows its own remaining seconds without animation polling")
	check(bar.phase_icon.texture.resource_path == "res://ArtResource/UI/attack.svg", "Preparation uses the combat icon at the top")
	status.update_day_clock(context, 210, 60, 180)
	check(is_equal_approx(bar.get_remaining_rect(true).size.y, 30.5) and is_equal_approx(bar.get_remaining_rect(false).size.y, 183), "Preparation drains top-down without draining service")
	await capture("preparation")
	context.state = Context.LevelState.WAVE_ACTIVE
	status.update_day_clock(context, 180, 60, 180)
	check(is_zero_approx(bar.get_remaining_rect(true).size.y) and is_equal_approx(bar.get_remaining_rect(false).size.y, 183), "Service starts exactly at the divider")
	check(bar.phase_icon.texture.resource_path == "res://ArtResource/Generated/Dish/drink_gold_ale.svg", "Service uses the ale icon at the top")
	status.update_day_clock(context, 90, 60, 180)
	check(is_equal_approx(bar.get_remaining_rect(false).size.y, 91.5), "Service drains at the same schedule rate")
	check(bar.countdown.visible and bar.countdown.text == "90s", "Service shows exact remaining seconds from the start")
	status.update_day_clock(context, 30.01, 60, 180)
	check(bar.countdown.text == "31s" and not bar.is_processing(), "Countdown remains visible before final warning")
	status.update_day_clock(context, 29.2, 60, 180)
	check(bar.countdown.visible and bar.countdown.text == "30s" and bar.is_processing(), "Final thirty seconds reveal rounded countdown and subtle pulse")
	var before: float = bar.pulse_time
	paused = true
	bar._process(.5)
	check(is_equal_approx(before, bar.pulse_time), "Pause freezes warning animation")
	paused = false
	bar._process(.5)
	check(bar.pulse_time > before, "Warning animation resumes normally")
	context.selected_order_group.boss_special_guest = true
	status.update_day_clock(context, 29.2, 60, 90)
	check(bar.boss_day and bar.tooltip_text == "BOSS 客人即将到店", "Boss-day closing warning means arrival rather than completion")
	check(is_equal_approx(bar.get_phase_rect(true).size.y / 244, .4), "Shorter Boss service retains actual phase proportions")
	var orders: Array[Dictionary] = []
	for slot in range(1,9):
		var order := Groups._order("time_%d" % slot, slot, Items.DISH_RED_ID, 100)
		order["customer_id"] = "slot:%d" % slot
		orders.append(order)
	main.get_node("OrderHud").set_orders(orders)
	for viewport: Vector2i in [Vector2i(1920,1080),Vector2i(1280,720)]:
		root.size = viewport
		root.content_scale_size = viewport
		await settle()
		status._layout_ui()
		var rect := time_bar.get_global_rect()
		check(root.get_visible_rect().encloses(rect), "Time bar fits viewport %d" % viewport.x)
		check(is_equal_approx(rect.position.y, status.reputation_panel.global_position.y) and is_equal_approx(rect.size.y, status.reputation_panel.get_global_rect().size.y), "Time and reputation align top and bottom")
		check(rect.end.x < status.reputation_panel.global_position.x and status.magic_panel.get_global_rect().end.x < rect.position.x, "Time sits beside reputation without overlapping mana")
		for card: Control in main.get_node("OrderHud").order_cards.values(): check(not rect.intersects(card.get_global_rect()), "Eight orders remain unobstructed")
		await capture("last30_%d" % viewport.x)
	# Real Boss arrival stops the schedule; patience and penalties remain live.
	flow.order_manager.clear_orders()
	context.selected_order_group["boss_special_orders"] = Groups.get_boss_special_orders(&"quicksand")
	context.special_guest_arrived = false
	flow.day_time_remaining = 0
	flow._arrive_special_guest()
	flow._update_day_clock()
	check(context.special_guest_arrived and not time_bar.visible, "Real special guest arrival hides the schedule")
	check(not flow.order_manager.get_special_guest_clock().is_empty(), "Boss acceptance patience remains independent and active")
	flow.order_manager.take_order_at_slot(1)
	flow._update_day_clock()
	check(not time_bar.visible and bar.phase_text == "营业" and is_zero_approx(bar.remaining), "Accepting Boss cannot repurpose schedule as patience")
	check(not flow.order_hud.order_cards.is_empty(), "Boss order retains its separate patience card")
	await capture("boss_arrived")
	for state: int in [Context.LevelState.NIGHT_REST, Context.LevelState.NIGHT_EVENT, Context.LevelState.NIGHT_PLANNING]:
		context.state = state
		status.update_day_clock(context, 0, 60, 180)
		check(time_bar.visible and bar.inactive, "Every nighttime world state retains the grey schedule even after Boss arrival")
		check(not bar.countdown.visible and not bar.is_processing(), "Nighttime has no countdown or closing pulse")
		check(bar.icon_material.get_shader_parameter("inactive") == true, "Nighttime also greys the phase icon")
	await capture("night")
	context.special_guest_arrived = false
	context.selected_order_group.clear()
	context.state = Context.LevelState.PREPARE_PHASE
	status.update_day_clock(context, 240, 60, 180)
	check(time_bar.visible and not bar.inactive and bar.countdown.text == "60s", "Next day restores preparation countdown without stale warning")
	status.set_day_clock(0, 240, 60, "营业")
	check(is_zero_approx(bar.get_remaining_rect(false).size.y) and bar.countdown.text == "0s" and not bar.is_processing(), "Zero time has no negative geometry or stale warning")
	main.queue_free()
	await process_frame
	print("BUSINESS TIME BAR: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
