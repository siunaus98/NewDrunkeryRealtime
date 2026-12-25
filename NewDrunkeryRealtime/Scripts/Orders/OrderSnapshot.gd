extends RefCounted

static func build(order: Dictionary, customer: Dictionary, special_remaining: float, banquet_completed: int, sequence_index: int, sequence_total: int, courses_remaining: int) -> Dictionary:
	var result: Dictionary = order.duplicate(true)
	for key: String in ["patience_duration", "time_remaining", "order_take_patience_duration", "order_take_time_remaining"]:
		if customer.has(key):
			result[key] = customer[key]
	if bool(order.get("special_guest", false)):
		result["special_guest_time_remaining"] = special_remaining
		if bool(order.get("banquet_member", false)):
			result["time_remaining"] = special_remaining
			result["banquet_completed"] = banquet_completed
	if not customer.is_empty():
		result["rewards_disabled"] = bool(customer.get("rewards_disabled", result.get("rewards_disabled", false)))
		result["elite_customer"] = bool(customer.get("elite_customer", result.get("elite_customer", false)))
		result["special_guest"] = bool(customer.get("special_guest", result.get("special_guest", false)))
	result["customer_order_index"] = sequence_index
	result["customer_order_total"] = sequence_total
	result["customer_orders_remaining"] = courses_remaining
	return result
