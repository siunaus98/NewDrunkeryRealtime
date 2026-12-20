extends RefCounted

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const OrderGroupDefs = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")

# Owns no scene references. Boss menu selection belongs to the supplied progression.
static func build(group_data: Dictionary, progression_state: RunProgressionState, planned_boss_mechanism_id: StringName, unlocked_count: int, run_multipliers: Dictionary, options: Dictionary, random_seed: int = -1) -> Dictionary:
	var menu_dish_ids: Array[StringName] = [ItemDefinitions.DISH_WHITE_PLATE_ID]
	if progression_state != null:
		menu_dish_ids = progression_state.get_menu_dish_ids()
	var final_boss := progression_state != null and progression_state.day_index == 6
	# Each confirmed day gets a fresh order sequence. The generator still accepts
	# an explicit seed for deterministic validation, but gameplay should vary
	# between runs instead of replaying the same "random" first day.
	var source_group := group_data.duplicate(true)
	if progression_state != null:
		source_group["day_index"] = progression_state.day_index
		var planned_boss_mechanism := planned_boss_mechanism_id
		if planned_boss_mechanism != &"":
			progression_state.get_or_create_boss_menu_selection(planned_boss_mechanism, menu_dish_ids)
			menu_dish_ids = progression_state.get_menu_dish_ids()
	var built_group := OrderGroupDefs.build_group_for_menu(source_group, menu_dish_ids, random_seed)
	if progression_state != null:
		built_group["run_multipliers"] = {
			&"enemy_move": float(run_multipliers.get(&"enemy_move", 1.0)),
			&"enemy_attack": float(run_multipliers.get(&"enemy_attack", 1.0))}
	if bool(options.get("fast_business", false)):
		built_group["prepare_duration"] = float(options.get("fast_prepare_duration", 2.0))
		built_group["service_duration"] = float(options.get("fast_service_duration", 30.0))
		apply_skill_upgrade_playtest_group(built_group, progression_state, options)
	if progression_state != null and progression_state.events.PLAYTEST_BATCH > 0 and progression_state.day_index == 0:
		built_group["prepare_duration"] = 5.0
		built_group["service_duration"] = 90.0
	var event_multiday_test: bool = progression_state != null and (progression_state.events.SECOND_NIGHT_PLAYTEST or progression_state.events.ALL_EVENTS_PLAYTEST) and progression_state.day_index <= 4
	if event_multiday_test:
		built_group["prepare_duration"] = 5.0
		built_group["service_duration"] = 20.0
		# Every completed order can fund another blessing choice through the
		# normal reward path; keep the random menu, customers and day progression.
		for wave: Dictionary in built_group.get("waves", []):
			for order: Dictionary in wave.get("orders", []):
				order["xp_reward"] = 60
	if progression_state != null:
		built_group["map_mechanism_ids"] = progression_state.get_active_map_mechanism_ids()
		built_group["boss_enhanced_map_mechanism_id"] = progression_state.get_boss_enhanced_map_mechanism_id()
	else:
		built_group["map_mechanism_ids"] = []
		built_group["boss_enhanced_map_mechanism_id"] = &""
	if final_boss:
		built_group["boss_enhanced_map_mechanism_id"] = &"monitor"
		built_group["final_boss"] = true
		built_group["display_name"] = "第七日 · 沙海终宴"
	if bool(options.get("first_day_boss_disabled", false)) and progression_state != null and progression_state.day_index == 0:
		built_group["boss_enhanced_map_mechanism_id"] = &""
		built_group.erase("boss_special_orders")
		built_group.erase("boss_special_guest")
		built_group.erase("boss_special_guest_id")
	if event_multiday_test:
		built_group["boss_enhanced_map_mechanism_id"] = &""
		built_group.erase("boss_special_orders")
		built_group.erase("boss_special_guest")
		built_group.erase("boss_special_guest_id")
	if built_group.get("boss_enhanced_map_mechanism_id", &"") != &"":
		var boss_mechanism_id := StringName(built_group["boss_enhanced_map_mechanism_id"])
		var boss_menu_ids: Array[StringName] = progression_state.get_or_create_boss_menu_selection(boss_mechanism_id, menu_dish_ids) if progression_state != null else []
		built_group = OrderGroupDefs.append_boss_special_orders(built_group, boss_mechanism_id, boss_menu_ids)
		if progression_state != null:
			var xp_to_two_levels := maxi(progression_state.xp_for_next_level - progression_state.xp, 0) + progression_state._get_xp_requirement_for_level(progression_state.level + 1)
			var boss_orders: Array = built_group.get("boss_special_orders", [])
			if not boss_orders.is_empty(): boss_orders.back()["boss_fixed_xp_reward"] = xp_to_two_levels
		if not bool(options.get("tutorial_mode", false)):
			built_group["boss_special_orders"] = preload("res://Scripts/Orders/BossBanquetDefs.gd").build(built_group.get("boss_special_orders", []), final_boss, unlocked_count)
			built_group["boss_banquet"] = true
	elif not bool(options.get("fast_business", false)) and not event_multiday_test and progression_state.events.PLAYTEST_BATCH == 0:
		built_group["service_duration"] = float(options.get("regular_service_duration", 180.0))
	if bool(options.get("briefing_short_days", false)):
		built_group["prepare_duration"] = float(options.get("briefing_prepare_duration", 5.0))
		built_group["service_duration"] = float(options.get("briefing_service_duration", 20.0))
	return built_group

static func apply_skill_upgrade_playtest_group(built_group: Dictionary, progression_state: RunProgressionState, options: Dictionary) -> void:
	# Keep the first two days focused on progression testing: one customer is
	# enough to finish the day, while the large XP reward also creates blessing
	# points before the day-2 skill upgrade checkpoint.
	if progression_state == null or progression_state.day_index > 1:
		return
	var source_waves: Variant = built_group.get("waves", [])
	if not source_waves is Array or source_waves.is_empty():
		return
	var first_wave: Dictionary = source_waves[0].duplicate(true) if source_waves[0] is Dictionary else {}
	var source_orders: Variant = first_wave.get("orders", [])
	if not source_orders is Array or source_orders.is_empty():
		return
	var test_order: Dictionary = source_orders[0].duplicate(true)
	test_order["xp_reward"] = int(options.get("skill_upgrade_xp", 1000))
	test_order["gold_reward"] = maxi(int(test_order.get("gold_reward", 0)), 100)
	test_order["order_take_patience_duration"] = float(options.get("skill_upgrade_take_duration", 30.0))
	test_order["patience_duration"] = 120.0
	first_wave["orders"] = [test_order]
	first_wave["wave_number"] = 1
	built_group["waves"] = [first_wave]
	built_group["wave_break_duration"] = 0.2

static func remap_targets(group_data: Dictionary, unlocked_count: int) -> void:
	var waves: Variant = group_data.get("waves", [])
	if not (waves is Array):
		return
	var order_index: int = 0
	var special_orders: Array = group_data.get("boss_special_orders", [])
	var has_special_guest := not special_orders.is_empty()
	for order_data: Dictionary in special_orders:
		if not bool(group_data.get("boss_banquet", false)): order_data["target_slot"] = 1
	for wave_data in waves:
		if not (wave_data is Dictionary):
			continue
		for order_data in wave_data.get("orders", []):
			if order_data is Dictionary and bool(order_data.get("special_guest", false)):
				has_special_guest = true
				break
		if has_special_guest:
			break
	var reserve_special := has_special_guest and not bool(group_data.get("boss_banquet", false))
	var regular_slot_count: int = maxi(unlocked_count - (1 if reserve_special else 0), 1)
	for wave_data in waves:
		if not (wave_data is Dictionary):
			continue
		var orders: Variant = wave_data.get("orders", [])
		if not (orders is Array):
			continue
		var customer_slots: Dictionary = {}
		for order_data in orders:
			if not (order_data is Dictionary):
				continue
			if bool(order_data.get("special_guest", false)):
				order_data["target_slot"] = 1
				continue
			var batch_id := String(order_data.get("customer_batch_id", order_data.get("order_id", "")))
			if not customer_slots.has(batch_id):
				customer_slots[batch_id] = (order_index % regular_slot_count) + (2 if reserve_special else 1)
				order_index += 1
			order_data["target_slot"] = customer_slots[batch_id]
