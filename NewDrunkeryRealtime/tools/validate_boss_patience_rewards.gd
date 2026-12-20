extends SceneTree

const Manager = preload("res://Scripts/Orders/OrderManager.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks: int = 0
var manager: Node
var completions: Array[Dictionary] = []
var desserts: Array[Dictionary] = []
var finished: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func record_completion(data: Dictionary) -> void:
	completions.append(data)

func record_dessert(data: Dictionary) -> void:
	desserts.append(data)

func record_finished() -> void:
	finished += 1

func prepare(mechanism: StringName) -> Array[Dictionary]:
	completions.clear()
	desserts.clear()
	finished = 0
	var menu: Array[StringName] = Items.get_all_dish_ids().filter(func(id: StringName) -> bool: return not Items.is_boss_dish(id))
	var day := 6 if mechanism == &"monitor" else 3
	var selected := Groups.get_boss_menu_dish_ids(mechanism, menu, 771, menu, day)
	var orders: Array[Dictionary] = Groups.get_boss_special_orders(mechanism, selected)
	manager.set_orders(orders)
	check(manager.take_order_at_slot(1), "Boss accepts initial course")
	return orders

func _run() -> void:
	manager = Manager.new()
	root.add_child(manager)
	manager.set_process(false)
	manager.order_completed.connect(record_completion)
	manager.dessert_served.connect(record_dessert)
	manager.special_guest_completed.connect(record_finished)
	for mechanism: StringName in [&"scarab", &"quicksand", &"sandstorm", &"monitor"]:
		for ratio: float in [0.0, 0.5, 0.8, 1.0]:
			var orders: Array[Dictionary] = prepare(mechanism)
			var duration: float = manager.special_guest_patience_duration
			# The cooking clock is authoritative even before its next mirror sync.
			manager.special_guest_time_remaining = duration * ratio
			var expected: float = duration * ratio
			for index: int in range(orders.size() - 1):
				var fraction: float = 0.10 if Items.is_drink(StringName(orders[index].dish_item_id)) else 0.20
				expected = minf(expected + duration * fraction * 0.1, duration)
				manager.complete_current_order(1)
				check(is_equal_approx(manager.special_guest_time_remaining, expected), "Course restores only its fraction of current clock: %s, %s, %d" % [mechanism, ratio, index])
				check(is_equal_approx(float(manager.customers["slot:1"].time_remaining), expected), "Restored clock and customer mirror agree")
				check(not completions.back().has("patience_bonus_gold_reward") and not completions.back().has("patience_bonus_xp_reward"), "Intermediate course has no completion bonus")
			manager.complete_current_order(1)
			var last: Dictionary = completions.back()
			var bonus_ratio := minf((expected / duration) / Groups.BOSS_PATIENCE_BONUS_CAP_RATIO, 1.0) * Groups.BOSS_PATIENCE_BONUS_MAX
			var base_gold: int = int(orders.back().gold_reward)
			var expected_gold_bonus := roundi(base_gold * bonus_ratio)
			var expected_xp_bonus := roundi(float(orders.back().get("boss_fixed_xp_reward", 0)) * bonus_ratio)
			check(int(last.gold_reward) == base_gold + expected_gold_bonus and int(last.patience_bonus_gold) == expected_gold_bonus, "BOSS gold patience reward caps at fifty percent and eighty percent patience")
			check(int(last.xp_reward) == int(orders.back().get("boss_fixed_xp_reward", 0)) + expected_xp_bonus and int(last.patience_bonus_xp) == expected_xp_bonus, "Fixed BOSS XP is independent of the selected dishes and scales with patience")
			check(finished == 1 and not manager.special_guest_active, "Final course completes Boss exactly once")
			manager.complete_current_order(1)
			check(finished == 1 and completions.size() == orders.size(), "Repeated completion cannot award twice")
	prepare(&"scarab")
	# _process_special_guest updates the independent clock before customer
	# iteration. Serving in that interval must not resurrect the stale mirror.
	manager._process_special_guest(420.0)
	check(is_equal_approx(manager.special_guest_time_remaining, 180.0), "Independent timer decays before customer iteration")
	manager.complete_current_order(1)
	check(is_equal_approx(manager.special_guest_time_remaining, 192.0), "First BOSS small plate restores two percent after timer decay")
	check(manager.special_guest_pressure_active, "Restoring patience preserves triggered rage")
	prepare(&"scarab")
	manager._process_special_guest(600.0)
	check(manager.special_guest_overdue and manager.special_guest_pressure_active, "Zero patience enters overdue rage")
	var dessert: StringName = Items.DISH_QINGMEI_SWEET_BOWL_ID
	var signature: String = Items.get_recipe_signature(Items.get_recipe_for_dish(dessert))
	check(manager.offer_dessert(1, dessert, signature), "Boss accepts dessert at zero patience")
	check(is_equal_approx(manager.special_guest_time_remaining, 12.0), "Dessert restores two percent from zero, not stale full patience")
	check(is_equal_approx(float(manager.customers["slot:1"].time_remaining), 12.0), "Dessert synchronizes customer mirror")
	check(manager.special_guest_pressure_active and manager.special_guest_rage_triggered, "Dessert never cancels rage")
	check(not desserts.back().has("patience_bonus_gold_reward") and not desserts.back().has("patience_bonus_xp_reward"), "Dessert never pays completion bonus")
	check(not manager.offer_dessert(1, dessert, signature) and is_equal_approx(manager.special_guest_time_remaining, 12.0), "Second dessert cannot restore patience again")
	var cooldown: float = manager.special_guest_penalty_cooldown
	manager._process_special_guest(1.0)
	check(is_equal_approx(manager.special_guest_penalty_cooldown, cooldown), "Positive restored time pauses overdue penalties")
	prepare(&"scarab")
	manager.special_guest_time_remaining = 590.0
	check(manager.offer_dessert(1, dessert, signature), "Boss accepts dessert near full patience")
	check(is_equal_approx(manager.special_guest_time_remaining, 600.0), "Dessert restoration is capped at duration")
	manager.queue_free()
	await process_frame
	print("BOSS PATIENCE REWARDS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
