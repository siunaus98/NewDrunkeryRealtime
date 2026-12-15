extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const StatusHud = preload("res://Scripts/UI/RunStatusHud.gd")
const QueueHud = preload("res://Scripts/UI/CustomerQueueHud.gd")
var failures: Array[String] = []
var checks: int = 0

class SpecialClockManager extends Node:
	func get_special_guest_clock() -> Dictionary:
		return {"remaining": 8.5, "duration": 30.0, "accepted": false}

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

func _run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	var context: Context = Context.new()
	context.state = Context.LevelState.WAVE_ACTIVE
	context.selected_order_group = {"prepare_duration": 20.0, "service_duration": 180.0}
	flow.run_context = context
	flow.day_time_remaining = 77.25
	flow.magic_current = 3
	flow.magic_max = 10
	flow.magic_regen_interval = 8.0
	flow.magic_regen_remaining = 2.0
	flow.customer_traffic.waiting_guests.assign([{"visit": 1, "duration": 75.0, "remaining": 12.25}])
	var status: Node = flow.run_status_hud
	var queue: Node = flow.customer_queue_hud
	flow._update_run_status_hud()
	check(is_equal_approx(status.magic_recovery_progress, 0.75), "Recovery reads current host timer")
	check(is_equal_approx(status.day_clock.total_duration, 200.0) and is_equal_approx(status.day_clock.prepare_duration, 20.0), "Clock retains group-specific durations")
	check(is_equal_approx(status.day_clock.progress_layer.remaining, 77.25), "Clock keeps fractional seconds")
	check(queue.visible and queue.count_label.text == "×1" and queue.seconds_label.text == "13s", "Status entry also updates real queue HUD")
	for state: Context.LevelState in Context.LevelState.values():
		context.state = state
		flow._update_customer_queue_hud()
		check(queue.visible == (state == Context.LevelState.WAVE_ACTIVE), "Queue preserves visibility for state %d" % state)
	context.state = Context.LevelState.WAVE_ACTIVE
	flow.tutorial_mode = true
	flow._update_customer_queue_hud()
	check(not queue.visible, "Tutorial suppresses queue")
	flow.tutorial_mode = false
	flow.day_time_remaining = 0.0
	flow._update_customer_queue_hud()
	check(not queue.visible, "Service end suppresses queue")
	flow.day_time_remaining = 70.0
	flow.run_status_hud = null
	flow._update_run_status_hud()
	check(queue.visible, "Queue still updates when status HUD is absent")
	var replacement: Node = StatusHud.new()
	main.add_child(replacement)
	replacement.set_process(false)
	flow.run_status_hud = replacement
	var progress: Progression = Progression.new()
	progress.gold = 456
	flow.progression_state = progress
	flow._update_run_status_hud()
	check(replacement.gold_value_label.text == "456", "Replacement HUD reads replacement progression")
	check(is_equal_approx(replacement.magic_recovery_progress, 0.75), "Replacement HUD receives live recovery")
	check(status.gold_value_label.text != "456", "Previous HUD receives no further synchronization")
	status.queue_free()
	queue.queue_free()
	await process_frame
	flow.customer_queue_hud = QueueHud.new()
	flow.add_child(flow.customer_queue_hud)
	flow.customer_queue_hud.set_process(false)
	flow.customer_traffic.waiting_guests[0].remaining = 5.5
	flow._update_run_status_hud()
	check(flow.customer_queue_hud.visible and flow.customer_queue_hud.seconds_label.text == "6s", "Replacement queue reads live traffic")
	context.selected_order_group.boss_special_guest = true
	context.special_guest_arrived = true
	flow.order_manager.special_guest_active = true
	flow.order_manager.customers["sync_special"] = {"special_guest": true, "accepted": true}
	flow.order_manager.special_guest_overdue = true
	flow.order_manager.special_guest_time_remaining = 4.25
	flow.order_manager.special_guest_patience_duration = 60.0
	flow._update_day_clock()
	check(not replacement.day_clock.visible, "Boss arrival hides the business schedule")
	check(is_equal_approx(replacement.day_clock.progress_layer.remaining, 70.0), "Business schedule never reads special guest patience")
	flow.order_manager = null
	flow._update_day_clock()
	check(is_equal_approx(replacement.day_clock.progress_layer.remaining, 70.0), "Missing order manager falls back to daily clock")
	var replacement_manager: Node = SpecialClockManager.new()
	main.add_child(replacement_manager)
	flow.order_manager = replacement_manager
	flow._update_day_clock()
	check(not replacement.day_clock.visible and replacement.day_clock.progress_layer.phase_text == "营业" and is_equal_approx(replacement.day_clock.progress_layer.remaining, 70.0), "Replacement manager cannot repurpose the business schedule")
	flow.magic_regen_interval = 0.0
	flow.magic_regen_remaining = 0.0
	flow._update_run_status_hud()
	check(is_equal_approx(replacement.magic_recovery_progress, 1.0), "Zero recovery interval remains safe")
	context.state = Context.LevelState.NIGHT_REST
	flow._update_run_status_hud()
	check(is_zero_approx(replacement.magic_recovery_progress), "Night clears daytime recovery preview")
	flow.run_context = null
	flow._update_run_status_hud()
	flow._update_debug_label()
	check(not replacement.visible and not replacement.day_clock.visible, "Clearing context clears replacement displays")
	check(flow.overlay_controller.debug_label.text.contains("已选订单组："), "Debug entry works without context")
	var debug_groups: Array[Dictionary] = [{"display_name": "同步测试订单组"}]
	flow.hud_sync.update_debug(flow.overlay_controller, null, progress, debug_groups, 0, 0.0, 0.0)
	check(flow.overlay_controller.debug_label.text.contains("已选订单组：同步测试订单组"), "Debug projection resolves selected group")
	flow.hud_sync.update_debug(flow.overlay_controller, null, progress, debug_groups, -1, 0.0, 0.0)
	check(flow.overlay_controller.debug_label.text.contains("已选订单组：无"), "Debug projection tolerates no selected group")
	main.queue_free()
	await process_frame
	print("RUN HUD SYNC: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
