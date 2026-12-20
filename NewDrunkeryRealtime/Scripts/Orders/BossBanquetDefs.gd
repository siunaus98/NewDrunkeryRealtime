extends RefCounted

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const RECOVERY_MULTIPLIER := 0.10

static func build(source: Array, final_boss: bool, available_tables: int) -> Array[Dictionary]:
	var regular: Array[Dictionary] = []
	var signature: Dictionary = {}
	for order: Dictionary in source:
		if Items.is_boss_dish(StringName(order.get("dish_item_id", &""))): signature = order.duplicate(true)
		else: regular.append(order)
	if regular.is_empty() or signature.is_empty(): return []
	var members := mini(5 if final_boss else 3, available_tables)
	var rounds := 3 if final_boss else 2
	var duration := 240.0 if final_boss else 180.0
	var result: Array[Dictionary] = []
	for repeat in range(rounds):
		for template: Dictionary in regular:
			var order := template.duplicate(true)
			var gold := int(template.get("gold_reward", 0))
			order["gold_reward"] = gold / rounds + (1 if repeat < gold % rounds else 0)
			order["xp_reward"] = 0
			order.erase("boss_fixed_xp_reward")
			result.append(order)
	result.append(signature)
	var member_totals := {}
	for index in range(result.size()):
		var slot := 1 if index == result.size() - 1 else index % members + 1
		member_totals[slot] = int(member_totals.get(slot, 0)) + 1
	var member_indices := {}
	var guest_name := String(source[0].get("customer_name", "BOSS"))
	for index in range(result.size()):
		var order: Dictionary = result[index]
		var slot := 1 if index == result.size() - 1 else index % members + 1
		var sequence := int(member_indices.get(slot, 0))
		order.merge({"order_id": "BANQUET-%02d" % (index + 1), "target_slot": slot,
			"customer_name": "%s·%s" % [guest_name, "主宾" if slot == 1 else "随行%d" % slot],
			"special_guest": true, "banquet_member": true, "banquet_members": members,
			"banquet_total": result.size(), "banquet_finale": index == result.size() - 1,
			"special_guest_index": sequence, "special_guest_total": member_totals[slot],
			"customer_order_index": sequence, "customer_order_total": member_totals[slot],
			"special_guest_patience_duration": duration, "patience_duration": duration,
			"reputation_penalty": 0}, true)
		member_indices[slot] = sequence + 1
	return result
