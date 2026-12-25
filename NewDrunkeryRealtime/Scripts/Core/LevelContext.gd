class_name LevelContext
extends RefCounted

enum LevelState {
	OUT_OF_LEVEL,
	NIGHT_REST,
	NIGHT_SHOP,
	NIGHT_PLANNING,
	ORDER_GROUP_SELECT,
	MENU_DISH_SELECT,
	PREPARE_PHASE,
	WAVE_ACTIVE,
	WAVE_BREAK,
	BLESSING_SELECT,
	LEVEL_SUCCESS,
	LEVEL_FAILED,
	GLOBAL_MODIFIER_SELECT,
	NIGHT_EVENT,
	RECIPE_REWARDS
}

var state: LevelState = LevelState.OUT_OF_LEVEL
var selected_order_group: Dictionary = {}
var current_wave_index: int = 0
var completed_orders: int = 0
var failed_orders: int = 0
const Reputation = preload("res://Scripts/Progression/RunReputationState.gd")
var reputation_state := Reputation.new()
var reputation_max: int:
	get: return reputation_state.maximum
	set(value): reputation_state.maximum = maxi(value, 1)
var reputation: int:
	get: return reputation_state.current
	set(value): reputation_state.current = clampi(value, 0, reputation_max)
var reputation_recovered := 0
var perfect_reputation_recovered := 0
var perfect_service := true
var perfect_service_awarded := false
var served_real_guest := false
var reputation_settled := false
var _served_reputation_keys: Dictionary = {}
var _failed_reputation_keys: Dictionary = {}
var danger_active: bool = false
var danger_time_remaining: float = 0.0
var active_map_mechanism_ids: Array[StringName] = []
var boss_enhanced_map_mechanism_id: StringName = &""
var special_guest_arrived: bool = false
var service_closing: bool = false
var boss_arrival_countdown_remaining: float = -1.0

func initialize(order_group: Dictionary, new_reputation_max: int = 1000) -> void:
	selected_order_group = order_group.duplicate(true)
	current_wave_index = 0
	completed_orders = 0
	failed_orders = 0
	special_guest_arrived = false
	service_closing = false
	boss_arrival_countdown_remaining = -1.0
	reputation_max = max(new_reputation_max, 1)
	reputation = reputation_max
	reset_reputation_tracking()
	danger_active = false
	danger_time_remaining = 0.0
	active_map_mechanism_ids.clear()
	var mechanism_values: Variant = selected_order_group.get("map_mechanism_ids", [])
	if mechanism_values is Array:
		for mechanism_value in mechanism_values:
			active_map_mechanism_ids.append(StringName(mechanism_value))
	boss_enhanced_map_mechanism_id = StringName(selected_order_group.get("boss_enhanced_map_mechanism_id", &""))
	state = LevelState.ORDER_GROUP_SELECT

func get_selected_group_name() -> String:
	return String(selected_order_group.get("display_name", ""))

func get_active_map_mechanism_ids() -> Array[StringName]:
	return active_map_mechanism_ids.duplicate()

func get_boss_enhanced_map_mechanism_id() -> StringName:
	return boss_enhanced_map_mechanism_id

func get_waves() -> Array:
	var waves: Variant = selected_order_group.get("waves", [])
	return waves if waves is Array else []

func has_remaining_waves() -> bool:
	return current_wave_index < get_waves().size()

func get_current_wave() -> Dictionary:
	if not has_remaining_waves():
		return {}
	var waves: Array = get_waves()
	var wave_data: Variant = waves[current_wave_index]
	return wave_data.duplicate(true) if wave_data is Dictionary else {}

func advance_wave() -> void:
	current_wave_index += 1

func get_total_order_count() -> int:
	var total: int = 0
	for wave_data in get_waves():
		var orders: Variant = wave_data.get("orders", [])
		if orders is Array:
			total += orders.size()
	return total

func record_order_completed(order_data: Dictionary) -> void:
	completed_orders += 1

func record_order_failed(order_data: Dictionary) -> void:
	failed_orders += 1
	perfect_service = false
	# All remaining courses still resolve, but a visit only loses reputation once.
	if not bool(order_data.get("customer_failure_charge", true)): return
	var key := String(order_data.get("reputation_failure_key", ""))
	if key.is_empty() and order_data.has("customer_id"):
		key = "%s:%s" % [order_data.customer_id, order_data.get("day_customer_index", order_data.get("order_id", ""))]
	if not key.is_empty():
		if _failed_reputation_keys.has(key): return
		_failed_reputation_keys[key] = true
	reputation = max(reputation - int(order_data.get("reputation_penalty", 0)), 0)

func reset_reputation_tracking() -> void:
	reputation_recovered = 0
	perfect_reputation_recovered = 0
	perfect_service = true
	perfect_service_awarded = false
	served_real_guest = false
	reputation_settled = false
	_served_reputation_keys.clear()
	_failed_reputation_keys.clear()

func claim_serving(order: Dictionary) -> bool:
	# Order IDs are unique per visit/course. Desserts also receive an explicit ID.
	var key := "%s:%s:%s" % [order.get("customer_id", ""), order.get("day_customer_index", ""), order.get("order_id", "")]
	if order.has("order_id"):
		if _served_reputation_keys.has(key): return false
		_served_reputation_keys[key] = true
	var amount := Reputation.serving_recovery(order)
	if amount > 0:
		served_real_guest = true
		reputation_recovered += reputation_state.recover(amount)
	return true

func settle_reputation(success: bool, all_guests_served: bool, boss_finished: bool) -> void:
	if reputation_settled: return
	reputation_settled = true
	if success and served_real_guest and perfect_service and all_guests_served and boss_finished:
		perfect_service_awarded = true
		perfect_reputation_recovered = reputation_state.recover(Reputation.PERFECT_RECOVERY)
