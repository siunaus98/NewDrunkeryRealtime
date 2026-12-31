extends RefCounted

const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")
const OrderGroupDefs = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const CustomerArrivalSchedule = preload("res://Scripts/Orders/CustomerArrivalSchedule.gd")
const CustomerArrivalTraffic = preload("res://Scripts/Orders/CustomerArrivalTraffic.gd")

enum FlyerResult { REJECTED, SEATED, QUEUED }

static func is_accepting_customers(manager: Node, context: LevelContext, day_remaining: float) -> bool:
	if context == null or context.state != LevelContext.LevelState.WAVE_ACTIVE or context.service_closing or not is_instance_valid(manager):
		return false
	if bool(context.selected_order_group.get("boss_special_guest", false)):
		if bool(context.selected_order_group.get("boss_banquet", false)) and context.special_guest_arrived: return false
		return not context.special_guest_arrived or manager.get("special_guest_active") == true
	return day_remaining > 0.0

var schedule: CustomerArrivalSchedule = CustomerArrivalSchedule.new()
var traffic: CustomerArrivalTraffic = CustomerArrivalTraffic.new()
var visits: int = 0
var previous_dish: StringName = &""
var previous_course_count: int = 1

func reset_day(customers_per_minute: float, seed_value: int = -1) -> void:
	visits = 0
	previous_dish = &""
	previous_course_count = 1
	schedule.reset(customers_per_minute, seed_value)
	traffic.reset()

func get_free_slot(manager: Node, context: LevelContext, unlocked_count: int) -> int:
	if not is_instance_valid(manager) or context == null:
		return -1
	var first: int = 2 if not bool(context.selected_order_group.get("boss_banquet", false)) and not Array(context.selected_order_group.get("boss_special_orders", [])).is_empty() else 1
	var available: Array[int] = []
	for slot: int in range(first, unlocked_count + 1):
		if manager.is_slot_available(slot):
			available.append(slot)
	if available.is_empty(): return -1
	return available[schedule.rng.randi_range(0, available.size() - 1)]

func tick(
	delta: float, manager: Node, context: LevelContext, progression: RunProgressionState,
	unlocked_count: int, day_remaining: float, patience_multiplier: float, decay_multiplier: float
) -> Array[Dictionary]:
	if not is_accepting_customers(manager, context, day_remaining):
		traffic.close()
		return []
	if not is_instance_valid(manager) or progression == null:
		return []
	var wait_duration: float = manager.default_order_take_patience_duration * patience_multiplier
	if manager.is_inside_tree() and preload("res://Scripts/Player/VanillaServiceRules.gd").patience_frozen(manager.get_tree()): decay_multiplier = 0.0
	# Bind only for this synchronous tick; retain no host, manager or run refs.
	return traffic.tick(delta, schedule,
		_can_seat.bind(manager, context, unlocked_count),
		seat_customer.bind(manager, context, progression, unlocked_count),
		wait_duration, decay_multiplier, maxf(day_remaining - CustomerArrivalTraffic.LAST_CALL_SECONDS, 0.0),
		func() -> bool: return not manager.has_active_order() and manager.customers.is_empty())

func seat_customer(guest: Dictionary, manager: Node, context: LevelContext, progression: RunProgressionState, unlocked_count: int) -> int:
	var slot: int = get_free_slot(manager, context, unlocked_count)
	if slot <= 0 or progression == null:
		return 1
	var menu: Array[StringName] = []
	menu.assign(context.selected_order_group.get("regular_menu_dish_ids", progression.get_menu_dish_ids()))
	menu = menu.filter(func(id: StringName) -> bool: return ItemDefinitions.is_dish(id) and not ItemDefinitions.is_dessert(id))
	if menu.is_empty():
		menu.append(ItemDefinitions.DISH_RED_ID)
	visits += 1
	var orders: Array[Dictionary] = OrderGroupDefs.create_arriving_customer(menu, progression.day_index, slot, visits, schedule.rng, previous_dish, previous_course_count < 3, progression.get_popular_dishes())
	for order: Dictionary in orders:
		# Outdoor waiting and seated order-taking use independent patience clocks.
		order["facility_reward_multiplier"] = float(guest.get("facility_reward_multiplier", 1.0))
		order["rewards_disabled"] = bool(context.special_guest_arrived)
	previous_dish = StringName(orders.back().dish_item_id)
	previous_course_count = orders.size()
	manager.add_orders(orders)
	return orders.size()

func can_summon_flyer(manager: Node, state: int, day_remaining: float, context: LevelContext = null) -> bool:
	if traffic.arrivals_closed or day_remaining <= CustomerArrivalTraffic.LAST_CALL_SECONDS: return false
	if context != null:
		return state == LevelContext.LevelState.WAVE_ACTIVE and is_accepting_customers(manager, context, day_remaining)
	return is_instance_valid(manager) and state == LevelContext.LevelState.WAVE_ACTIVE and day_remaining > 0.0

func summon_flyer(manager: Node, context: LevelContext, progression: RunProgressionState, unlocked_count: int, day_remaining: float, reward_multiplier: float = 1.1) -> FlyerResult:
	if context == null or not can_summon_flyer(manager, context.state, day_remaining, context):
		return FlyerResult.REJECTED
	var menu: Array[StringName] = progression.get_menu_dish_ids() if progression != null else [ItemDefinitions.DISH_RED_ID]
	menu = menu.filter(func(dish_id: StringName) -> bool: return not ItemDefinitions.is_dessert(dish_id))
	if menu.is_empty():
		return FlyerResult.REJECTED
	var slot: int = get_free_slot(manager, context, unlocked_count)
	if slot <= 0 or not traffic.waiting_guests.is_empty():
		# Flyers share uncapped FIFO and cannot bypass an already waiting guest.
		traffic.visits += 1
		var duration: float = manager.default_order_take_patience_duration
		traffic.waiting_guests.append({"visit": traffic.visits, "duration": duration, "remaining": duration, "facility_reward_multiplier": reward_multiplier})
		return FlyerResult.QUEUED
	var order: Dictionary = OrderGroupDefs._order("flyer_%d" % Time.get_ticks_usec(), slot, OrderGroupDefs._choose_weighted_dish(menu, schedule.rng, previous_dish, progression.day_index if progression != null else 0, progression.get_popular_dishes() if progression != null else []), 0)
	order["facility_reward_multiplier"] = reward_multiplier
	order["rewards_disabled"] = bool(context.special_guest_arrived)
	manager.add_orders([order])
	return FlyerResult.SEATED

func _can_seat(manager: Node, context: LevelContext, unlocked_count: int) -> bool:
	return get_free_slot(manager, context, unlocked_count) > 0
