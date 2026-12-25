extends SceneTree

const Manager = preload("res://Scripts/Orders/OrderManager.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Banquet = preload("res://Scripts/Orders/BossBanquetDefs.gd")
const Reputation = preload("res://Scripts/Progression/RunReputationState.gd")
var manager: Node
var losses: Array[int] = []
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func fixture(banquet: bool) -> void:
	if is_instance_valid(manager): manager.free()
	manager = Manager.new()
	root.add_child(manager)
	manager.set_process(false)
	var orders: Array = Groups.get_boss_special_orders(&"scarab")
	if banquet:
		manager.begin_banquet(Banquet.build(orders, false, 5), 5)
	else:
		manager.set_orders(orders)
		manager.take_order_at_slot(1)
	manager.special_guest_time_remaining = 0.0
	losses.clear()
	manager.special_guest_penalty_tick.connect(func(amount: int) -> void: losses.append(amount))

func total_loss() -> int:
	var total := 0
	for amount: int in losses: total += amount
	return total

func run() -> void:
	for multiplier: float in [1.0, 1.12, 1.5, 1.98]:
		for stage in [0, 1, 2, 5, 11, 17]:
			var distributed := 0
			for second in range(5):
				distributed += Reputation.boss_modified_penalty(stage * 5 + second, multiplier)
			check(distributed == ceili((15 + stage * 5) * multiplier), "Five one-second payments preserve the old rounded stage total at %.2f multiplier, stage %d" % [multiplier, stage])
	for banquet: bool in [false, true]:
		var label := "Banquet" if banquet else "Individual BOSS"
		fixture(banquet)
		manager._process(0.99)
		check(losses.is_empty(), label + " gives one second before the first penalty")
		manager._process(0.01)
		check(losses == [3], label + " first second costs three")
		manager._process(4.0)
		check(losses == [3, 3, 3, 3, 3] and total_loss() == 15, label + " first five seconds retain fifteen total")
		manager._process(10.0)
		check(losses.size() == 15 and losses[5] == 4 and losses.back() == 5 and total_loss() == 60, label + " per-second loss increases every five seconds and fifteen seconds still loses sixty")
		manager._process(15.0)
		check(total_loss() == 165, label + " thirty seconds loses 165")
		manager._process(15.0)
		check(total_loss() == 315, label + " forty-five seconds loses 315")
		manager._process(15.0)
		check(losses.size() == 60 and losses.back() == 14 and total_loss() == 510, label + " sixty seconds loses 510 exactly once per shared clock")
		manager._process(5.0)
		check(losses.back() == 15 and total_loss() == 585, label + " penalty continues increasing beyond one minute")
		fixture(banquet)
		for i in range(600): manager._process(0.1)
		check(losses.size() == 60 and total_loss() == 510, label + " small frames match one minute of coarse frames")
		# Recovery pauses both the escalation and the unfinished one-second tick.
		fixture(banquet)
		manager._process(7.25)
		var customer: Dictionary = manager.customers.values().front()
		manager._restore_customer_patience(customer, 0.2)
		var restored: float = manager.special_guest_time_remaining
		var seconds_to_zero: float = restored / (1.25 if banquet else 1.0)
		manager._process(seconds_to_zero * 0.5)
		check(losses.size() == 7 and total_loss() == 23, label + " positive patience pauses penalties")
		manager._process(seconds_to_zero * 0.5 + 0.74)
		check(losses.size() == 7, label + " partial zero-patience interval is preserved across recovery")
		manager._process(0.01)
		check(losses.size() == 8 and losses.back() == 4 and total_loss() == 27, label + " returning to zero resumes escalation without resetting")
		# A frame crossing zero only charges the time actually spent at zero.
		fixture(banquet)
		manager.special_guest_time_remaining = 1.25 if banquet else 1.0
		manager.special_guest_rage_triggered = true
		manager.special_guest_overdue = true
		manager._process(1.99)
		check(losses.is_empty(), label + " recovered positive time is excluded even after an earlier overstay")
		manager._process(0.01)
		check(losses == [3], label + " crossing zero waits the remainder of one true overdue second")
		fixture(banquet)
		paused = true
		manager._process(60.0)
		paused = false
		check(losses.is_empty(), label + " pausing the game does not accumulate overtime")
		manager._process(1.0)
		check(losses == [3], label + " new BOSS starts a fresh penalty sequence")
		manager.special_guest_active = false
		manager._process(60.0)
		check(losses == [3], label + " completed BOSS stops future penalties")
	manager.free()
	print("BOSS OVERTIME: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
