extends RefCounted

# These are display copies. Authoritative order and customer clocks stay in OrderManager.
var waiting_by_slot: Dictionary = {}
var active_by_slot: Dictionary = {}

func replace_waiting(order_list: Array, slot_offset: int, slot_count: int) -> void:
	waiting_by_slot.clear()
	for order_data: Variant in order_list:
		if not order_data is Dictionary:
			continue
		var local_slot: int = int(order_data.get("target_slot", -1)) - slot_offset - 1
		if local_slot >= 0 and local_slot < slot_count:
			var current: Dictionary = waiting_by_slot.get(local_slot, {})
			var candidate_index: int = int(order_data.get("customer_order_index", order_data.get("special_guest_index", 0)))
			var current_index: int = int(current.get("customer_order_index", current.get("special_guest_index", 999999)))
			if current.is_empty() or candidate_index < current_index:
				waiting_by_slot[local_slot] = order_data.duplicate(true)

func replace_active(order_list: Array, slot_offset: int, slot_count: int) -> void:
	active_by_slot.clear()
	for order_data: Variant in order_list:
		if not order_data is Dictionary:
			continue
		var local_slot: int = int(order_data.get("target_slot", -1)) - slot_offset - 1
		if local_slot >= 0 and local_slot < slot_count:
			active_by_slot[local_slot] = order_data.duplicate(true)

func update_progress(customer_id: String, remaining: float, is_waiting: bool) -> int:
	var orders_by_slot: Dictionary = waiting_by_slot if is_waiting else active_by_slot
	for slot_index: int in orders_by_slot.keys():
		if is_waiting and active_by_slot.has(slot_index):
			continue
		var order_data: Dictionary = orders_by_slot[slot_index]
		if String(order_data.get("customer_id", "")) != customer_id:
			continue
		var remaining_key: String = "order_take_time_remaining" if is_waiting else "time_remaining"
		order_data[remaining_key] = remaining
		return slot_index
	return -1
