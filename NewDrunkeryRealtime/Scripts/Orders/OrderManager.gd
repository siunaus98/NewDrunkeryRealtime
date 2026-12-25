extends Node

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const OrderGroupDefs = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const OrderSnapshot = preload("res://Scripts/Orders/OrderSnapshot.gd")
const Reputation = preload("res://Scripts/Progression/RunReputationState.gd")
const SERVED_DRINK_PATIENCE_FRACTION: float = 0.10
const SERVED_DISH_PATIENCE_FRACTION: float = 0.20
const WRONG_MATURITY_REWARD_MULTIPLIER: float = 0.75
const BOSS_RECOVERY_MULTIPLIER: float = preload("res://Scripts/Orders/BossBanquetDefs.gd").RECOVERY_MULTIPLIER

signal orders_changed(order_list: Array)
signal waiting_orders_changed(order_list: Array)
# Timer updates are shared by every dish of one customer; listeners fan out by
# customer_id instead of receiving the same clock once per dish.
signal customer_progress_changed(customer_id: String, time_remaining: float, patience_duration: float, is_waiting: bool)
signal order_progress_changed(order_id: String, time_remaining: float, patience_duration: float)
signal waiting_order_progress_changed(order_id: String, time_remaining: float, patience_duration: float)
signal order_completed(order_data: Dictionary)
signal dessert_served(dish_data: Dictionary)
signal order_expired(order_data: Dictionary)
signal special_guest_penalty_tick(amount: int)
signal special_guest_completed
signal dirty_plates_changed

@export var default_order_take_patience_duration: float = 75.0
@export var default_order_take_action_duration: float = 0.8

# Dish records keep recipe/reward data. Acceptance and timers belong only to
# the customer occupying a window; public dish snapshots mirror that state.
var waiting_orders: Array[Dictionary] = []
var active_orders: Array[Dictionary] = []
var day_completed_customers := 0
var customers: Dictionary = {}
var table_dirty_plates: Dictionary = {}

func is_slot_available(slot: int) -> bool:
	return not customers.has("slot:%d" % slot) and get_table_dirty_plates(slot) == 0

func get_table_dirty_plates(slot: int) -> int:
	return int(table_dirty_plates.get(slot, 0))

func add_table_dirty_plate(slot: int) -> void:
	table_dirty_plates[slot] = get_table_dirty_plates(slot) + 1
	dirty_plates_changed.emit()

func collect_table_dirty_plates(slot: int, actor: Node) -> bool:
	var amount := get_table_dirty_plates(slot)
	if amount <= 0 or not actor.can_pick_up_item(ItemDefinitions.DIRTY_PLATE_ID):
		return false
	if not actor.pick_up_item(ItemDefinitions.DIRTY_PLATE_ID, ItemDefinitions.get_item_texture(ItemDefinitions.DIRTY_PLATE_ID), &"", "", {"dirty_plate_count": amount}):
		return false
	table_dirty_plates.erase(slot)
	dirty_plates_changed.emit()
	return true
var day_customer_counter: int = 0
var special_guest_active: bool = false
var special_guest_time_remaining: float = 0.0
var special_guest_patience_duration: float = 0.0
var special_guest_pressure_active: bool = false
var special_guest_penalty_cooldown: float = 0.0
var special_guest_penalty_interval: float = 1.0
var special_guest_penalty_ticks: int = 0
var special_guest_overdue: bool = false
var special_guest_rage_triggered: bool = false
var banquet_active := false
var banquet_total := 0
var banquet_completed := 0
var banquet_reward_source: Dictionary = {}
var banquet_waiting_orders: Array[Dictionary] = []
var flame_chain_bonus := 0.0
const CLOSING_ACCELERATION_SECONDS := 20.0
var closing_active := false
var closing_elapsed := 0.0

func begin_closing() -> void:
	if closing_active:
		return
	closing_active = true
	closing_elapsed = 0.0
	# Unaccepted departures are failed visits too, with a fixed 30-point cost.
	var departing: Array[String] = []
	for id: String in customers:
		if not bool(customers[id].get("accepted", false)) and not bool(customers[id].get("special_guest", false)):
			departing.append(id)
	for id: String in departing:
		_expire_customer(id)
	if not departing.is_empty():
		_emit_waiting_orders_changed()
		_emit_orders_changed()

func _process(delta: float) -> void:
	if is_inside_tree() and get_tree().paused:
		return
	var elapsed := maxf(delta, 0.0)
	var frozen := is_inside_tree() and preload("res://Scripts/Player/VanillaServiceRules.gd").patience_frozen(get_tree())
	var regular_elapsed := elapsed
	if closing_active:
		# Integrate the rising rate over the frame: one extra normal-speed
		# multiplier per twenty seconds, without a forced closing deadline.
		regular_elapsed *= minf(1.0 + (closing_elapsed + elapsed * 0.5) / CLOSING_ACCELERATION_SECONDS, 1.5)
		closing_elapsed += elapsed
	if frozen: regular_elapsed = 0.0
	if not frozen: _process_special_guest(delta)
	_seat_waiting_banquet_guests()
	var expired_customers: Array[String] = []
	var flow: Node = null
	if is_inside_tree():
		var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(self)
		flow = refs.get_level_flow_controller() if refs != null else null
	for customer_id: String in customers:
		var customer: Dictionary = customers[customer_id]
		var accepted: bool = bool(customer.get("accepted", false))
		var remaining_key := "time_remaining" if accepted else "order_take_time_remaining"
		if bool(customer.get("special_guest", false)):
			if accepted:
				customer["time_remaining"] = special_guest_time_remaining
		else:
			var decay_multiplier: float = 1.25 if accepted and special_guest_pressure_active else 1.0
			if flow != null and flow.has_method("get_run_modifier_multiplier"):
				decay_multiplier *= float(flow.get_run_modifier_multiplier(&"patience_decay"))
			if flow != null and flow.has_method("get_patience_speed_playtest_multiplier"):
				decay_multiplier *= float(flow.get_patience_speed_playtest_multiplier())
			customer[remaining_key] = maxf(float(customer[remaining_key]) - regular_elapsed * decay_multiplier, 0.0)
			if not frozen and float(customer[remaining_key]) <= 0.0:
				expired_customers.append(customer_id)
		var action_frame := int(customer.get("order_take_action_frame", -2))
		if Engine.get_process_frames() - action_frame > 1:
			customer["order_take_action_progress"] = 0.0
		_publish_customer_progress(customer_id)
	for customer_id: String in expired_customers:
		if bool(customers.get(customer_id, {}).get("special_guest", false)):
			# BOSS guests remain available after zero; their penalty clock is
			# handled by _process_special_guest instead of leaving the venue.
			continue
		_expire_customer(customer_id)

func clear_orders() -> void:
	banquet_active = false
	banquet_total = 0
	banquet_completed = 0
	banquet_reward_source.clear()
	banquet_waiting_orders.clear()
	table_dirty_plates.clear()
	dirty_plates_changed.emit()
	closing_active = false
	closing_elapsed = 0.0
	waiting_orders.clear()
	active_orders.clear()
	customers.clear()
	day_completed_customers = 0
	special_guest_active = false
	special_guest_pressure_active = false
	special_guest_time_remaining = 0.0
	special_guest_patience_duration = 0.0
	special_guest_overdue = false
	special_guest_rage_triggered = false
	special_guest_penalty_cooldown = special_guest_penalty_interval
	special_guest_penalty_ticks = 0
	_emit_waiting_orders_changed()
	_emit_orders_changed()

func begin_banquet(order_list: Array, unlocked_slot_count: int = 7) -> void:
	if order_list.is_empty(): return
	banquet_active = true
	banquet_total = order_list.size()
	banquet_completed = 0
	banquet_reward_source.clear()
	banquet_waiting_orders.clear()
	special_guest_active = true
	special_guest_pressure_active = false
	special_guest_overdue = false
	special_guest_rage_triggered = false
	special_guest_penalty_cooldown = special_guest_penalty_interval
	special_guest_penalty_ticks = 0
	special_guest_patience_duration = maxf(float(order_list[0].get("special_guest_patience_duration", 180.0)), 1.0)
	special_guest_time_remaining = special_guest_patience_duration
	var members: Dictionary = {}
	for source: Dictionary in order_list:
		var member_key := str(source.get("target_slot", 1))
		if not members.has(member_key): members[member_key] = []
		members[member_key].append(source.duplicate(true))
	for member_key: String in members:
		var slot := _next_available_banquet_slot(unlocked_slot_count)
		if slot <= 0:
			banquet_waiting_orders.append({"member_key": member_key, "orders": members[member_key]})
		else:
			_add_banquet_member_orders(members[member_key], slot)

func _add_banquet_member_orders(orders: Array, slot: int) -> void:
	var assigned: Array[Dictionary] = []
	for source: Dictionary in orders:
		var order: Dictionary = source.duplicate(true)
		order["target_slot"] = slot
		assigned.append(order)
	add_orders(assigned)
	_take_banquet_order_at_slot(slot)
	_emit_orders_changed()
	_emit_waiting_orders_changed()

func get_banquet_waiting_count() -> int:
	return banquet_waiting_orders.size()

func _next_available_banquet_slot(unlocked_slot_count: int) -> int:
	for slot in range(1, unlocked_slot_count + 1):
		if is_slot_available(slot): return slot
	return -1

func _take_banquet_order_at_slot(slot: int) -> void:
	var waiting := get_waiting_order_for_slot(slot)
	if not waiting.is_empty(): take_order_at_slot(slot)

func _seat_waiting_banquet_guests() -> void:
	if not banquet_active or banquet_waiting_orders.is_empty(): return
	var unlocked := 0
	if is_inside_tree():
		var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(self)
		var flow: Node = refs.get_level_flow_controller() if refs != null else null
		if flow != null and flow.has_method("_get_unlocked_serving_counter_count"):
			unlocked = int(flow._get_unlocked_serving_counter_count())
	if unlocked <= 0: unlocked = 7
	while not banquet_waiting_orders.is_empty():
		var slot := _next_available_banquet_slot(unlocked)
		if slot <= 0: break
		var member: Dictionary = banquet_waiting_orders.pop_front()
		_add_banquet_member_orders(member.get("orders", []), slot)
	_emit_orders_changed()
	_emit_waiting_orders_changed()

func set_orders(order_list: Array) -> void:
	clear_orders()
	add_orders(order_list)

func add_orders(order_list: Array) -> void:
	# Arrival must not clear existing customers, claims, acceptance or timers.
	var occupied_customers := customers.keys()
	var blessing_runtime := _get_blessing_runtime()
	var run_patience: float = _run_patience_multiplier()
	for source_order: Variant in order_list:
		if not source_order is Dictionary:
			continue
		var order: Dictionary = source_order.duplicate(true)
		var slot: int = int(order.get("target_slot", -1))
		var customer_id := "slot:%d" % slot if slot > 0 else "order:%s" % String(order.get("order_id", ""))
		if occupied_customers.has(customer_id):
			push_error("Cannot add a customer to an occupied window: %s" % customer_id)
			continue
		if not customers.has(customer_id) and get_table_dirty_plates(slot) > 0:
			continue
		var cook_patience: float = maxf(float(order.get("patience_duration", ItemDefinitions.get_dish_patience_duration(StringName(order.get("dish_item_id", &""))))), 0.001)
		if not bool(order.get("special_guest", false)):
			cook_patience *= run_patience
		if not customers.has(customer_id):
			var customer: Dictionary = order.duplicate(true)
			customer["day_customer_index"] = day_customer_counter
			day_customer_counter += 1
			if blessing_runtime != null and not bool(customer.get("special_guest", false)):
				customer = blessing_runtime.modify_waiting_order(customer)
			var take_patience: float = maxf(float(customer.get("order_take_patience_duration", default_order_take_patience_duration)) * float(customer.get("order_take_patience_multiplier", 1.0)), 0.001)
			if not bool(customer.get("special_guest", false)):
				take_patience *= run_patience
			customer["accepted"] = false
			customer["rewards_disabled"] = bool(order.get("rewards_disabled", false)) or (special_guest_overdue and not bool(customer.get("special_guest", false)))
			customer["patience_duration"] = cook_patience
			customer["time_remaining"] = cook_patience
			customer["order_take_patience_duration"] = take_patience
			customer["order_take_time_remaining"] = take_patience
			if bool(customer.get("special_guest", false)):
				var initialize_clock := not special_guest_active
				special_guest_active = true
				special_guest_patience_duration = maxf(float(customer.get("special_guest_patience_duration", OrderGroupDefs.SPECIAL_GUEST_PATIENCE_DURATION)), 1.0)
				if initialize_clock:
					special_guest_time_remaining = special_guest_patience_duration
					special_guest_penalty_cooldown = special_guest_penalty_interval
					special_guest_penalty_ticks = 0
				customer["patience_duration"] = special_guest_patience_duration
				customer["time_remaining"] = special_guest_time_remaining
			customers[customer_id] = customer
			AudioCue.play_sfx(&"boss_alert" if bool(customer.get("special_guest", false)) else &"event", -7.0)
		elif not bool(customers[customer_id].get("special_guest", false)):
			# The countdown belongs to the customer. Adding another course must
			# never reset the clock that has already started for that customer.
			customers[customer_id]["patience_duration"] = maxf(float(customers[customer_id]["patience_duration"]), cook_patience)
			customers[customer_id]["time_remaining"] = minf(float(customers[customer_id]["time_remaining"]), customers[customer_id]["patience_duration"])
		order["customer_id"] = customer_id
		order["day_customer_index"] = customers[customer_id]["day_customer_index"]
		order["customer_name"] = customers[customer_id].get("customer_name", "客人")
		if bool(customers[customer_id].get("rewards_disabled", false)):
			order["gold_reward"] = 0
			order["xp_reward"] = 0
		if bool(order.get("rewards_disabled", false)):
			order["gold_reward"] = 0
			order["xp_reward"] = 0
		if not order.has("recipe_items"):
			order["recipe_items"] = ItemDefinitions.instantiate_order_recipe_for_dish(StringName(order.get("dish_item_id", &"")))
		waiting_orders.append(order)
	_emit_waiting_orders_changed()
	_emit_orders_changed()

func has_active_order() -> bool:
	return not waiting_orders.is_empty() or not active_orders.is_empty() or not banquet_waiting_orders.is_empty()

func has_active_order_for_slot(slot_number: int) -> bool:
	return not get_active_order_for_slot(slot_number).is_empty()

func has_waiting_order_for_slot(slot_number: int) -> bool:
	return not get_waiting_order_for_slot(slot_number).is_empty()

func get_active_order_for_slot(slot_number: int) -> Dictionary:
	for order: Dictionary in active_orders:
		if int(order.get("target_slot", -1)) == slot_number:
			return _order_snapshot(order)
	return {}

func get_waiting_order_for_slot(slot_number: int) -> Dictionary:
	var candidate: Dictionary = {}
	for order: Dictionary in waiting_orders:
		if int(order.get("target_slot", -1)) != slot_number:
			continue
		if candidate.is_empty() or _order_sequence_index(order) < _order_sequence_index(candidate):
			candidate = order
	return _order_snapshot(candidate) if not candidate.is_empty() else {}

func get_active_order_for_delivery(slot_number: int, dish_id: StringName, signature: String) -> Dictionary:
	for order: Dictionary in active_orders:
		if int(order.get("target_slot", -1)) != slot_number or StringName(order.get("dish_item_id", &"")) != dish_id:
			continue
		if ItemDefinitions.is_barrel_drink(dish_id) or ItemDefinitions.signature_matches_recipe(signature, order.get("recipe_items", [])):
			var exact := _order_snapshot(order)
			exact["quality_mismatch"] = false
			return exact
		if ItemDefinitions.signature_matches_recipe_process_family(signature, order.get("recipe_items", [])):
			var flexible := _order_snapshot(order)
			flexible["quality_mismatch"] = true
			return flexible
	return {}

func get_first_unresolved_order() -> Dictionary:
	if not waiting_orders.is_empty():
		return _order_snapshot(waiting_orders[0])
	return _order_snapshot(active_orders[0]) if not active_orders.is_empty() else {}

func take_order_at_slot(slot_number: int, player: Node = null) -> bool:
	var order := get_waiting_order_for_slot(slot_number)
	if slot_number <= 0 or order.is_empty():
		return false
	var customer_id: String = order.customer_id
	var customer: Dictionary = customers[customer_id]
	if bool(customer.get("accepted", false)):
		return false
	if player != null and player.has_method("get_blessing_controller"):
		player.get_blessing_controller().on_order_taken(customer, bool(customer.get("quick_service_started", float(customer.order_take_patience_duration) - float(customer.order_take_time_remaining) <= 5.0)))
	if not bool(customer.get("special_guest", false)):
		var was_quick := bool(customer.get("quick_service_started", float(customer.order_take_patience_duration) - float(customer.order_take_time_remaining) <= 5.0))
		var blessing_runtime: RefCounted = player.get_blessing_controller() if player != null and player.has_method("get_blessing_controller") else _get_blessing_runtime()
		if blessing_runtime != null and player == null:
			customer = blessing_runtime.on_order_taken(customer, was_quick)
		customer["time_remaining"] = customer["patience_duration"]
	else:
		# The independent cooking clock starts only after accepting the guest.
		customer["time_remaining"] = special_guest_time_remaining
	customer["accepted"] = true
	customers[customer_id] = customer
	var accepted: Array[Dictionary] = []
	var sequential_guest := _is_sequential_customer(customer)
	if sequential_guest:
		# get_waiting_order_for_slot returns a snapshot; remove the matching
		# live record so Array.erase can actually move it to active_orders.
		for pending: Dictionary in waiting_orders:
			if String(pending.get("order_id", "")) == String(order.get("order_id", "")):
				accepted.append(pending)
				break
	else:
		for pending: Dictionary in waiting_orders:
			if String(pending.customer_id) == customer_id:
				accepted.append(pending)
	for pending: Dictionary in accepted:
		waiting_orders.erase(pending)
		active_orders.append(pending)
	_emit_waiting_orders_changed()
	_emit_orders_changed()
	preload("res://Scripts/Player/UltimateEnergyRules.gd").award(player, &"order")
	preload("res://Scripts/Player/PlayerWorkEvents.gd").completed(player, &"order")
	return true

func process_take_order_at_slot(slot_number: int, delta: float, player: Node = null) -> bool:
	var order := get_waiting_order_for_slot(slot_number)
	if order.is_empty():
		return false
	var customer: Dictionary = customers[order.customer_id]
	if bool(customer.get("accepted", false)):
		return false
	var required := _get_take_action_duration(customer)
	if not customer.has("quick_service_started"):
		customer["quick_service_started"] = float(customer.order_take_patience_duration) - float(customer.order_take_time_remaining) <= 5.0
		var runtime: RefCounted = player.get_blessing_controller() if player != null and player.has_method("get_blessing_controller") else null
		if runtime != null and runtime.has_title("热情好客") and runtime.roll(0.5):
			runtime.notify_effect("热情好客", "接单瞬间完成！")
			customer["order_take_action_progress"] = required
			return take_order_at_slot(slot_number, player)
	if player != null and player.has_method("consume_instant_work") and (float(customer.get("order_take_action_progress", 0.0)) <= 0.001 or player.has_divine_instant_work()) and player.consume_instant_work(&"order", &"", {}, required - float(customer.get("order_take_action_progress", 0.0))):
		customer["order_take_action_progress"] = required
		customer["order_take_action_frame"] = Engine.get_process_frames()
		return take_order_at_slot(slot_number, player)
	var speed: float = float(player.get_work_progress_multiplier()) if player != null and player.has_method("get_work_progress_multiplier") else 1.0
	customer["order_take_action_progress"] = minf(float(customer.get("order_take_action_progress", 0.0)) + maxf(delta, 0.0) * maxf(speed, 0.0), required)
	customer["order_take_action_frame"] = Engine.get_process_frames()
	return take_order_at_slot(slot_number, player) if float(customer.order_take_action_progress) >= required else true

func get_take_order_action_progress(slot_number: int) -> Dictionary:
	var order := get_waiting_order_for_slot(slot_number)
	if order.is_empty():
		return {}
	var customer: Dictionary = customers[order.customer_id]
	var progress: float = float(customer.get("order_take_action_progress", 0.0))
	return {"visible": progress > 0.0, "progress": clampf(progress / _get_take_action_duration(customer), 0.0, 1.0)}

func _get_take_action_duration(customer: Dictionary) -> float:
	return maxf(default_order_take_action_duration * float(customer.get("order_take_action_multiplier", 1.0)), 0.05)

func _divine_candidates(slot: int, menu: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	var customer: Dictionary = customers.get("slot:%d" % slot, {})
	if customer.is_empty() or not bool(customer.get("accepted", false)) or _is_sequential_customer(customer): return result
	var current := get_active_order_for_slot(slot)
	if current.is_empty(): return result
	for dish: StringName in menu:
		if dish != StringName(current.get("dish_item_id", &"")) and not ItemDefinitions.is_dessert(dish) and not ItemDefinitions.is_boss_dish(dish): result.append(dish)
	return result

func can_divine_reroll(slot: int, menu: Array[StringName]) -> bool:
	return not _divine_candidates(slot, menu).is_empty()

func divine_reroll(slot: int, menu: Array[StringName], recovery_fraction: float, random: RandomNumberGenerator) -> Dictionary:
	var candidates := _divine_candidates(slot, menu)
	if candidates.is_empty(): return {}
	var id := "slot:%d" % slot
	var customer: Dictionary = customers[id]
	var ratio := float(customer.time_remaining) / maxf(float(customer.patience_duration), 0.001)
	var dish := candidates[random.randi_range(0, candidates.size() - 1)]
	var duration := ItemDefinitions.get_dish_patience_duration(dish) * _run_patience_multiplier()
	customer.patience_duration = duration
	customer.time_remaining = minf(ratio + recovery_fraction, 1.0) * duration
	for order: Dictionary in active_orders:
		if String(order.get("customer_id", "")) != id: continue
		order.dish_item_id = dish
		order["dish_name"] = ItemDefinitions.get_item_display_name(dish)
		order.recipe_items = ItemDefinitions.instantiate_order_recipe_for_dish(dish)
		order.patience_duration = duration
		order.gold_reward = ItemDefinitions.get_dish_gold_reward(dish)
		order.xp_reward = ItemDefinitions.get_dish_xp_reward(dish)
		# Keep visit identity, delivery ownership and all customer modifiers.
		for key: String in ["quality_mismatch", "quality_multiplier"]: order.erase(key)
	_emit_orders_changed()
	_publish_customer_progress(id)
	return {"customer_id": id, "day_customer_index": customer.day_customer_index}

func complete_current_order(slot_number: int = -1, exact_recipe: bool = true, order_id: String = "", dish_payload: Dictionary = {}) -> void:
	if not exact_recipe:
		return
	var target: Dictionary = {}
	for order: Dictionary in active_orders:
		if slot_number > 0 and int(order.get("target_slot", -1)) != slot_number:
			continue
		if not order_id.is_empty() and String(order.get("order_id", "")) != order_id:
			continue
		target = order
		break
	if target.is_empty():
		return
	var completed := _order_snapshot(target)
	if dish_payload.has("reward_world_position"):
		completed["reward_world_position"] = dish_payload.reward_world_position
	if dish_payload.has("serving_player_id"):
		completed["serving_player_id"] = dish_payload.serving_player_id
	_apply_served_dish_facility_rewards(completed, dish_payload)
	active_orders.erase(target)
	var customer_id: String = completed.customer_id
	var banquet_order := bool(completed.get("banquet_member", false))
	if banquet_order:
		banquet_completed += 1
		var fraction: float = SERVED_DRINK_PATIENCE_FRACTION if ItemDefinitions.is_drink(StringName(completed.dish_item_id)) else SERVED_DISH_PATIENCE_FRACTION
		_restore_customer_patience(customers[customer_id], fraction * _serving_patience_multiplier(customers[customer_id], dish_payload))
	var sequential_customer := _is_sequential_order(completed)
	if sequential_customer:
		_promote_next_sequential_order(customer_id)
	var customer_finished := not active_orders.any(func(order: Dictionary) -> bool: return String(order.customer_id) == customer_id) and not waiting_orders.any(func(order: Dictionary) -> bool: return String(order.customer_id) == customer_id)
	completed["customer_completed"] = customer_finished
	completed["day_completed_customer_index"] = day_completed_customers
	if customer_finished: day_completed_customers += 1
	completed["automated_delivery"] = bool(dish_payload.get("automated_delivery", false))
	completed["exact_recipe"] = true
	var quality_mismatch := bool(completed.get("quality_mismatch", false)) or bool(dish_payload.get("quality_mismatch", false))
	if quality_mismatch:
		for reward: String in ["gold_reward", "xp_reward"]:
			completed[reward] = roundi(float(completed.get(reward, 0)) * WRONG_MATURITY_REWARD_MULTIPLIER)
		completed["quality_multiplier"] = WRONG_MATURITY_REWARD_MULTIPLIER
	if banquet_order and bool(completed.get("banquet_finale", false)):
		# The signature can finish before the other tables. Keep its fixed
		# completion reward until the entire banquet has been served.
		banquet_reward_source = {"gold_reward": int(completed.get("gold_reward", 0)),
			"boss_fixed_xp_reward": int(completed.get("boss_fixed_xp_reward", 0))}
		completed.erase("boss_fixed_xp_reward")
	var banquet_finished := banquet_order and banquet_completed >= banquet_total
	if (banquet_finished if banquet_order else customer_finished) and bool(completed.get("special_guest", false)):
		# BOSS patience adds at most half of the course's normal gold value.
		# Fixed guest XP is paid once on the final course and scales identically.
		var remaining_ratio := clampf(special_guest_time_remaining / maxf(special_guest_patience_duration, 0.001), 0.0, 1.0)
		var bonus_ratio := minf(remaining_ratio / OrderGroupDefs.BOSS_PATIENCE_BONUS_CAP_RATIO, 1.0) * OrderGroupDefs.BOSS_PATIENCE_BONUS_MAX
		var reward_source: Dictionary = banquet_reward_source if banquet_order else completed
		var gold_bonus := roundi(float(reward_source.get("gold_reward", 0)) * bonus_ratio)
		completed["patience_bonus_gold"] = gold_bonus
		completed["gold_reward"] = int(completed.get("gold_reward", 0)) + gold_bonus
		var fixed_xp := int(reward_source.get("boss_fixed_xp_reward", 0))
		if banquet_order: completed["boss_fixed_xp_reward"] = fixed_xp
		var xp_bonus := roundi(float(fixed_xp) * bonus_ratio)
		completed["patience_bonus_xp"] = xp_bonus
		completed["xp_reward"] = fixed_xp + xp_bonus
		completed["boss_patience_bonus_ratio"] = bonus_ratio
	if customer_finished:
		customers.erase(customer_id)
	elif not banquet_order:
		var customer: Dictionary = customers[customer_id]
		var fraction: float = SERVED_DRINK_PATIENCE_FRACTION if ItemDefinitions.is_drink(StringName(completed.dish_item_id)) else SERVED_DISH_PATIENCE_FRACTION
		_restore_customer_patience(customer, fraction * _serving_patience_multiplier(customer, dish_payload))
	if is_inside_tree():
		preload("res://Scripts/Player/UltimateEnergyRules.gd").award_team(get_tree(), &"serve", completed)
	order_completed.emit(completed)
	_emit_waiting_orders_changed()
	_emit_orders_changed()
	if bool(completed.get("special_guest", false)) and (banquet_finished if banquet_order else customer_finished):
		special_guest_active = false
		special_guest_pressure_active = false
		banquet_active = false
		special_guest_completed.emit()

func get_active_orders() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for order: Dictionary in active_orders:
		result.append(_order_snapshot(order))
	return result

func get_waiting_orders() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for order: Dictionary in waiting_orders:
		result.append(_order_snapshot(order))
	return result

func _order_snapshot(order: Dictionary) -> Dictionary:
	var customer: Dictionary = customers.get(String(order.get("customer_id", "")), {})
	return OrderSnapshot.build(order, customer, special_guest_time_remaining, banquet_completed,
		_order_sequence_index(order), _order_sequence_total(order), _get_customer_orders_remaining(order))

func _is_sequential_customer(customer: Dictionary) -> bool:
	return bool(customer.get("special_guest", false)) or bool(customer.get("elite_customer", false)) or bool(customer.get("sequential_guest", false))

func _is_sequential_order(order: Dictionary) -> bool:
	return bool(order.get("special_guest", false)) or bool(order.get("elite_customer", false)) or int(order.get("customer_order_total", 1)) > 1

func _order_sequence_index(order: Dictionary) -> int:
	if order.has("customer_order_index"):
		return maxi(int(order.get("customer_order_index", 0)), 0)
	return maxi(int(order.get("special_guest_index", 0)), 0)

func _order_sequence_total(order: Dictionary) -> int:
	if order.has("customer_order_total"):
		return maxi(int(order.get("customer_order_total", 1)), 1)
	return maxi(int(order.get("special_guest_total", 1)), 1)

func _get_customer_orders_remaining(order: Dictionary) -> int:
	if not _is_sequential_order(order):
		return 0
	var customer_id := String(order.get("customer_id", ""))
	var remaining := 0
	for pending: Dictionary in waiting_orders:
		if String(pending.get("customer_id", "")) == customer_id:
			remaining += 1
	for active: Dictionary in active_orders:
		if String(active.get("customer_id", "")) == customer_id:
			remaining += 1
	# The counter describes courses still waiting after the one currently shown.
	return maxi(remaining - 1, 0)

func _promote_next_sequential_order(customer_id: String) -> void:
	var next_order: Dictionary = {}
	for pending: Dictionary in waiting_orders:
		if String(pending.get("customer_id", "")) != customer_id:
			continue
		if next_order.is_empty() or _order_sequence_index(pending) < _order_sequence_index(next_order):
			next_order = pending
	if next_order.is_empty():
		return
	waiting_orders.erase(next_order)
	active_orders.append(next_order)

func _publish_customer_progress(customer_id: String) -> void:
	var customer: Dictionary = customers[customer_id]
	var accepted: bool = bool(customer.get("accepted", false))
	var remaining: float = float(customer.time_remaining if accepted else customer.order_take_time_remaining)
	var duration: float = float(customer.patience_duration if accepted else customer.order_take_patience_duration)
	customer_progress_changed.emit(customer_id, remaining, duration, not accepted)

func adjust_order_time(order_id: String, seconds: float, is_waiting: bool = false) -> bool:
	var orders: Array[Dictionary] = waiting_orders if is_waiting else active_orders
	for order: Dictionary in orders:
		if String(order.get("order_id", "")) != order_id:
			continue
		var customer: Dictionary = customers.get(String(order.get("customer_id", "")), {})
		if customer.is_empty() or bool(customer.get("special_guest", false)):
			return false
		var duration_key := "order_take_patience_duration" if is_waiting else "patience_duration"
		var remaining_key := "order_take_time_remaining" if is_waiting else "time_remaining"
		customer[remaining_key] = clampf(float(customer[remaining_key]) + seconds, 0.0, float(customer[duration_key]))
		_publish_customer_progress(String(order.customer_id))
		return true
	return false

func restore_all_active_order_patience_fraction(fraction: float) -> void:
	for customer_id: String in customers:
		var customer: Dictionary = customers[customer_id]
		if not bool(customer.get("accepted", false)) or bool(customer.get("special_guest", false)):
			continue
		var duration: float = float(customer.patience_duration)
		customer["time_remaining"] = minf(float(customer.time_remaining) + duration * maxf(fraction, 0.0), duration)
	_emit_orders_changed()

func can_offer_dessert(slot: int, dish_id: StringName, signature: String) -> bool:
	var customer: Dictionary = customers.get("slot:%d" % slot, {})
	var recipe: Array = ItemDefinitions.get_recipe_for_dish(dish_id)
	var valid_recipe := ItemDefinitions.signature_matches_recipe(signature, recipe) or ItemDefinitions.signature_matches_recipe_process_family(signature, recipe)
	return not customer.is_empty() and bool(customer.get("accepted", false)) and not bool(customer.get("dessert_received", false)) and ItemDefinitions.is_dessert(dish_id) and valid_recipe

func offer_dessert(slot: int, dish_id: StringName, signature: String, dish_payload: Dictionary = {}) -> bool:
	if not can_offer_dessert(slot, dish_id, signature):
		return false
	var id := "slot:%d" % slot
	var customer: Dictionary = customers[id]
	customer["dessert_received"] = true
	# Dessert has its own dish value, independent of the guest's requested dishes
	# and boss-order bonuses. Reward eligibility is fixed when the guest arrives.
	var reward_data: Dictionary = {
		"order_id": "dessert:%s:%s" % [id, customer.get("day_customer_index", 0)],
		"customer_id": id,
		"dish_item_id": dish_id,
		"gold_reward": 0 if bool(customer.get("rewards_disabled", false)) else ItemDefinitions.get_dish_gold_reward(dish_id),
		"xp_reward": 0 if bool(customer.get("rewards_disabled", false)) else ItemDefinitions.get_dish_xp_reward(dish_id),
		"day_customer_index": customer.get("day_customer_index", 0),
		"facility_reward_multiplier": customer.get("facility_reward_multiplier", 1.0),
		"exact_recipe": true,
		"customer_completed": false,
		"rewards_disabled": bool(customer.get("rewards_disabled", false)),
		"automated_delivery": bool(dish_payload.get("automated_delivery", false)),
	}
	var dessert_quality_mismatch := not ItemDefinitions.signature_matches_recipe(signature, ItemDefinitions.get_recipe_for_dish(dish_id))
	if dessert_quality_mismatch and ItemDefinitions.signature_matches_recipe_process_family(signature, ItemDefinitions.get_recipe_for_dish(dish_id)):
		reward_data["quality_mismatch"] = true
		reward_data["quality_multiplier"] = WRONG_MATURITY_REWARD_MULTIPLIER
		reward_data["gold_reward"] = roundi(float(reward_data.gold_reward) * WRONG_MATURITY_REWARD_MULTIPLIER)
		reward_data["xp_reward"] = roundi(float(reward_data.xp_reward) * WRONG_MATURITY_REWARD_MULTIPLIER)
	_apply_served_dish_facility_rewards(reward_data, dish_payload)
	if dish_payload.has("reward_world_position"):
		reward_data["reward_world_position"] = dish_payload.reward_world_position
	if dish_payload.has("serving_player_id"):
		reward_data["serving_player_id"] = dish_payload.serving_player_id
	_restore_customer_patience(customer, SERVED_DISH_PATIENCE_FRACTION * _serving_patience_multiplier(customer, dish_payload))
	if is_inside_tree():
		preload("res://Scripts/Player/UltimateEnergyRules.gd").award_team(get_tree(), &"serve", reward_data)
	dessert_served.emit(reward_data)
	_publish_customer_progress(id)
	_emit_orders_changed()
	return true

func _restore_customer_patience(customer: Dictionary, fraction: float) -> void:
	var special: bool = bool(customer.get("special_guest", false))
	if special: fraction *= BOSS_RECOVERY_MULTIPLIER
	var duration: float = special_guest_patience_duration if special else float(customer.patience_duration)
	# Boss cooking time advances independently; the customer mirror can still
	# contain the previous frame's time when a dish or dessert is delivered.
	var remaining: float = special_guest_time_remaining if special else float(customer.time_remaining)
	customer["time_remaining"] = minf(remaining + duration * fraction, duration)
	if special:
		special_guest_time_remaining = customer["time_remaining"]
		for member: Dictionary in customers.values():
			if bool(member.get("special_guest", false)): member["time_remaining"] = special_guest_time_remaining
		# Positive patience pauses penalties. Keep the escalation and partial tick.

func _apply_served_dish_facility_rewards(dish_data: Dictionary, dish_payload: Dictionary) -> void:
	var tokens := preload("res://Scripts/Player/VanillaServiceRules.gd").collect_tokens(dish_payload)
	if not tokens.is_empty(): dish_data["divine_ingredient_tokens"] = tokens
	if bool(dish_payload.get("flame_blessed", false)):
		var upgrades = preload("res://Scripts/Progression/FacilityUpgradeDefs.gd")
		var step := 0.10 if upgrades.has(self, &"furnace_stack") else 0.05
		var cap := 0.50 if upgrades.has(self, &"furnace_cap") else 0.30
		flame_chain_bonus = minf(flame_chain_bonus + step, cap) if flame_chain_bonus > 0.0 else 0.10
	else:
		flame_chain_bonus = 0.0
	var multiplier := float(dish_data.get("facility_reward_multiplier", 1.0)) * (1.0 + flame_chain_bonus)
	for reward: String in ["gold_reward", "xp_reward"]:
		dish_data[reward] = roundi(float(dish_data.get(reward, 0)) * multiplier)

func can_offer_water(slot: int) -> bool:
	var customer: Dictionary = customers.get("slot:%d" % slot, {})
	return not customer.is_empty() and bool(customer.get("accepted", false)) and not bool(customer.get("special_guest", false)) and not bool(customer.get("water_received", false))

func offer_water(slot: int, payload: Dictionary = {}) -> bool:
	return offer_water_to_customer("slot:%d" % slot, payload)

func get_automatic_water_target() -> String:
	var best_id := ""
	var best_ratio := INF
	for customer_id: String in customers:
		var customer: Dictionary = customers[customer_id]
		if not bool(customer.get("accepted", false)) or bool(customer.get("special_guest", false)) or bool(customer.get("water_received", false)):
			continue
		var ratio := float(customer.get("time_remaining", 0.0)) / maxf(float(customer.get("patience_duration", 1.0)), 0.001)
		if ratio < best_ratio:
			best_ratio = ratio
			best_id = customer_id
	return best_id

func offer_water_to_customer(customer_id: String, payload: Dictionary = {}) -> bool:
	if not can_offer_water_customer(customer_id, int(payload.get("day_customer_index", -1))): return false
	var customer: Dictionary = customers[customer_id]
	var lost := maxf(float(customer.patience_duration) - float(customer.time_remaining), 0)
	var restored := float(customer.patience_duration) * 0.5 if bool(payload.get("max_patience_water", false)) else lost * 0.5
	restored *= float(payload.get("recovery_multiplier", 1.0))
	customer["time_remaining"] = minf(float(customer.time_remaining) + restored, float(customer.patience_duration))
	customer["water_received"] = true
	_publish_customer_progress(customer_id)
	_emit_orders_changed()
	_emit_waiting_orders_changed()
	return true

func can_offer_water_customer(customer_id: String, expected_day_customer_index: int = -1) -> bool:
	var customer: Dictionary = customers.get(customer_id, {})
	return not customer.is_empty() and bool(customer.get("accepted", false)) and not bool(customer.get("special_guest", false)) and not bool(customer.get("water_received", false)) and (expected_day_customer_index < 0 or int(customer.get("day_customer_index", -2)) == expected_day_customer_index)

func _expire_customer(customer_id: String) -> void:
	AudioCue.play_sfx(&"warning", -5.0)
	var customer: Dictionary = customers.get(customer_id, {})
	var expired: Array[Dictionary] = []
	for orders: Array[Dictionary] in [waiting_orders, active_orders]:
		for index in range(orders.size() - 1, -1, -1):
			if String(orders[index].customer_id) == customer_id:
				expired.push_front(_order_snapshot(orders[index]))
				orders.remove_at(index)
	var penalty := preload("res://Scripts/Progression/RunReputationState.gd").failure_penalty(expired, bool(customer.get("accepted", false)), bool(customer.get("elite_customer", false)))
	customers.erase(customer_id)
	for index in range(expired.size()):
		# Resolve every outstanding dish, but charge one lost customer once.
		expired[index]["customer_resolved"] = index == expired.size() - 1
		expired[index]["customer_failure_charge"] = index == 0
		expired[index]["reputation_penalty"] = penalty if index == 0 else 0
		order_expired.emit(expired[index])
	_emit_waiting_orders_changed()
	_emit_orders_changed()

func _process_special_guest(delta: float) -> void:
	if not special_guest_active:
		return
	if banquet_active:
		_process_banquet_clock(delta)
		return
	var elapsed := maxf(delta, 0.0)
	var previous_remaining := 0.0
	var special_guest_accepted := false
	for customer: Dictionary in customers.values():
		if not bool(customer.get("special_guest", false)):
			continue
		special_guest_accepted = bool(customer.get("accepted", false))
		if special_guest_accepted:
			previous_remaining = special_guest_time_remaining
			special_guest_time_remaining = maxf(previous_remaining - elapsed, 0.0)
		else:
			previous_remaining = float(customer.order_take_time_remaining)
			customer["order_take_time_remaining"] = maxf(previous_remaining - elapsed, 0.0)
		break
	var overdue_elapsed := maxf(elapsed - previous_remaining, 0.0)
	if previous_remaining <= elapsed:
		special_guest_overdue = true
	special_guest_rage_triggered = special_guest_rage_triggered or (special_guest_accepted and special_guest_time_remaining <= special_guest_patience_duration * 0.5)
	special_guest_pressure_active = special_guest_accepted and special_guest_rage_triggered
	if not special_guest_overdue or previous_remaining > elapsed:
		return
	_tick_special_guest_penalty(overdue_elapsed)

func _process_banquet_clock(delta: float) -> void:
	var elapsed := maxf(delta, 0.0)
	var previous := special_guest_time_remaining
	var threshold := special_guest_patience_duration * 0.5
	var real_seconds_to_zero := previous / 1.25 if special_guest_rage_triggered else maxf(previous - threshold, 0.0) + minf(previous, threshold) / 1.25
	# The old rage accelerated other customers. In a private group there are
	# no unrelated guests, so that same 25% pressure accelerates the shared clock.
	if special_guest_rage_triggered:
		elapsed *= 1.25
	elif previous - elapsed < threshold:
		var calm_seconds := maxf(previous - threshold, 0.0)
		elapsed = calm_seconds + maxf(elapsed - calm_seconds, 0.0) * 1.25
	special_guest_time_remaining = maxf(previous - elapsed, 0.0)
	special_guest_rage_triggered = special_guest_rage_triggered or special_guest_time_remaining <= special_guest_patience_duration * 0.5
	special_guest_pressure_active = special_guest_rage_triggered
	if special_guest_time_remaining > 0.0: return
	special_guest_overdue = true
	var overdue_elapsed := maxf(delta - real_seconds_to_zero, 0.0)
	_tick_special_guest_penalty(overdue_elapsed)

func _tick_special_guest_penalty(overdue_elapsed: float) -> void:
	special_guest_penalty_cooldown -= maxf(overdue_elapsed, 0.0)
	while special_guest_penalty_cooldown <= 0.000001 and special_guest_active:
		special_guest_penalty_cooldown += special_guest_penalty_interval
		var loss := Reputation.boss_penalty(special_guest_penalty_ticks)
		special_guest_penalty_ticks += 1
		special_guest_penalty_tick.emit(loss)

func get_special_guest_clock() -> Dictionary:
	if banquet_active:
		return {"accepted": true, "banquet": true, "remaining": special_guest_time_remaining,
			"duration": special_guest_patience_duration, "overdue": special_guest_overdue,
			"completed": banquet_completed, "total": banquet_total, "rage": special_guest_rage_triggered,
			"waiting": banquet_waiting_orders.size()}
	if special_guest_active:
		for customer: Dictionary in customers.values():
			if bool(customer.get("special_guest", false)):
				var accepted := bool(customer.get("accepted", false))
				return {
					"accepted": accepted,
					"remaining": special_guest_time_remaining if accepted else float(customer.order_take_time_remaining),
					"duration": special_guest_patience_duration if accepted else float(customer.order_take_patience_duration),
					"overdue": special_guest_overdue
				}
	return {}

func reset_day_tracking() -> void:
	flame_chain_bonus = 0.0
	day_customer_counter = 0

func _run_patience_multiplier() -> float:
	if not is_inside_tree():
		return 1.0
	var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(self)
	var flow: Node = refs.get_level_flow_controller() if refs != null else null
	return float(flow.get_run_modifier_multiplier(&"patience")) if flow != null and flow.has_method("get_run_modifier_multiplier") else 1.0

func _get_blessing_runtime() -> RefCounted:
	if not is_inside_tree():
		return null
	var player := get_tree().get_first_node_in_group("player")
	return player.get_blessing_controller() if player != null and player.has_method("get_blessing_controller") else null

func _emit_orders_changed() -> void:
	orders_changed.emit(get_active_orders())

func _emit_waiting_orders_changed() -> void:
	waiting_orders_changed.emit(get_waiting_orders())

func _serving_patience_multiplier(customer: Dictionary, payload: Dictionary) -> float:
	var actor: Node = null
	var id := int(payload.get("serving_player_id", 0))
	if id > 0 and is_instance_id_valid(id): actor = instance_from_id(id)
	var runtime: RefCounted = actor.get_blessing_controller() if actor != null and actor.has_method("get_blessing_controller") else null
	return runtime.patience_recovery_multiplier(customer) if runtime != null else 1.0

func restore_all_lost_patience_fraction(fraction: float) -> void:
	var restored_special := false
	for id in customers:
		var customer: Dictionary = customers[id]
		var accepted := bool(customer.get("accepted", false))
		if bool(customer.get("special_guest", false)):
			if not restored_special:
				_restore_customer_patience(customer, maxf(special_guest_patience_duration - special_guest_time_remaining, 0) / maxf(special_guest_patience_duration, 0.001) * fraction)
				restored_special = true
		else:
			var duration := "patience_duration" if accepted else "order_take_patience_duration"
			var remaining := "time_remaining" if accepted else "order_take_time_remaining"
			customer[remaining] = float(customer[remaining]) + maxf(float(customer[duration]) - float(customer[remaining]), 0) * fraction
		_publish_customer_progress(String(id))
	_emit_orders_changed()
	_emit_waiting_orders_changed()
