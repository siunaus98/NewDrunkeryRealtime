extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Snapshot = preload("res://Scripts/Orders/OrderSnapshot.gd")
const PromptState = preload("res://Scripts/UI/OrderPromptState.gd")
const DayOrders = preload("res://Scripts/Orders/ServiceDayOrders.gd")
const ItemView = preload("res://Scripts/Kitchen/CookerItemView.gd")
const Mark = preload("res://Scripts/Kitchen/ProcessStateMark.gd")

var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	check_order_copies()
	check_day_configuration()
	check_facility_view()
	print("RESPONSIBILITY BOUNDARIES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func check_order_copies() -> void:
	var order: Dictionary = {"customer_id": "first", "target_slot": 3, "customer_order_index": 1,
		"recipe_items": [{"item_id": Items.VEG_LEAF_ID}], "special_guest": true, "banquet_member": true}
	var customer: Dictionary = {"time_remaining": 90.0, "patience_duration": 180.0, "elite_customer": true}
	var before: Dictionary = order.duplicate(true)
	var data: Dictionary = Snapshot.build(order, customer, 48.0, 2, 1, 3, 1)
	check(data.time_remaining == 48.0 and data.banquet_completed == 2, "Banquet snapshot uses shared clock and completed count")
	check(data.elite_customer and data.customer_orders_remaining == 1, "Snapshot carries customer and course metadata")
	data.recipe_items[0].item_id = Items.MEAT_RED_ID
	data.time_remaining = 0.0
	check(order == before and customer.time_remaining == 90.0, "Mutating a nested display snapshot cannot change authoritative order or customer")
	var prompts: RefCounted = PromptState.new()
	var later: Dictionary = before.duplicate(true)
	later.customer_order_index = 2
	prompts.replace_waiting([later, before, {"target_slot": 1}, "ignore"], 2, 1)
	check(prompts.waiting_by_slot.size() == 1 and prompts.waiting_by_slot[0].customer_order_index == 1, "Waiting projection filters counter range and shows earliest course")
	var active: Dictionary = before.duplicate(true)
	prompts.replace_active([active], 2, 1)
	check(prompts.update_progress("first", 20.0, true) == -1, "Future waiting course cannot overwrite active course progress")
	check(prompts.update_progress("first", 30.0, false) == 0, "Active clock resolves the local display slot")
	check(prompts.active_by_slot[0].time_remaining == 30.0 and not active.has("time_remaining"), "Progress changes display copy only")
	check(prompts.update_progress("departed", 0.0, false) == -1, "A departed customer cannot update a replacement prompt")
	prompts.replace_active([], 2, 1)
	check(prompts.update_progress("first", 10.0, true) == 0, "Waiting prompt resumes after active course is removed")
	check(not before.has("order_take_time_remaining"), "Waiting clock remains detached from source")

func check_day_configuration() -> void:
	var progression: Progression = Progression.new()
	progression.modifiers.run_seed = 713
	var source: Dictionary = Groups.create_default_order_groups(0)[0]
	var before: Dictionary = source.duplicate(true)
	var multipliers: Dictionary = {&"enemy_move": 1.25, &"enemy_attack": 1.4}
	for day: int in range(7):
		progression.day_index = day
		var boss_id: StringName = &"monitor" if day == 6 else progression.get_boss_enhanced_map_mechanism_id()
		var slots: int = 5 if day >= 2 else 3
		var built: Dictionary = DayOrders.build(source, progression, boss_id, slots, multipliers, {"regular_service_duration": 180.0}, 713)
		DayOrders.remap_targets(built, slots)
		check(source == before, "Day %d does not modify input template" % (day + 1))
		check(built.day_index == day and built.run_multipliers == multipliers, "Day %d carries current day and explicit multipliers" % (day + 1))
		check(built.regular_menu_dish_ids.size() > 0, "Day %d retains a regular menu" % (day + 1))
		if boss_id != &"":
			check(built.boss_banquet and not built.boss_special_orders.is_empty(), "Boss day retains independently configured banquet orders")
		if day == 6:
			check(built.final_boss and built.boss_enhanced_map_mechanism_id == &"monitor", "Final day retains monitor banquet")
		for wave: Dictionary in built.waves:
			var customer_slots: Dictionary = {}
			for entry: Dictionary in wave.orders:
				check(int(entry.target_slot) >= 1 and int(entry.target_slot) <= slots, "Orders remain within unlocked tables")
				var batch: String = String(entry.customer_batch_id)
				check(not customer_slots.has(batch) or customer_slots[batch] == entry.target_slot, "One customer's courses retain the same table")
				customer_slots[batch] = entry.target_slot
	progression.day_index = 0
	var short: Dictionary = DayOrders.build(source, progression, &"", 3, multipliers,
		{"fast_business": true, "fast_prepare_duration": 2.0, "fast_service_duration": 30.0, "skill_upgrade_xp": 1000}, 713)
	check(short.prepare_duration == 2.0 and short.service_duration == 30.0, "Explicit development timing remains opt-in")
	check(short.waves.size() == 1 and short.waves[0].orders.size() == 1 and short.waves[0].orders[0].xp_reward == 1000, "Existing skill verification options preserve single-customer reward")
	var preview: Dictionary = DayOrders.build(source, progression, &"", 3, multipliers,
		{"briefing_short_days": true, "briefing_prepare_duration": 5.0, "briefing_service_duration": 20.0}, 713)
	check(preview.prepare_duration == 5.0 and preview.service_duration == 20.0, "Briefing override keeps final timing precedence")
	check(source == before, "Development configurations also leave source template unchanged")

func check_facility_view() -> void:
	var sprite: Sprite2D = Sprite2D.new()
	var mark: Node2D = Mark.new()
	root.add_child(sprite)
	sprite.add_child(mark)
	var texture: Texture2D = Items.get_item_texture(Items.VEG_LEAF_ID)
	var item: Dictionary = {"has_item": true, "item_id": Items.VEG_LEAF_ID,
		"process_state": Items.PROCESS_STATE_GRIND_COARSE, "texture": texture, "highlighted": true, "batch_servings": 2}
	var style: Dictionary = {"highlight_scale": Vector2(2, 2), "normal_scale": Vector2.ONE,
		"highlight_modulate": Color(1.2, 1.2, 1.2), "normal_modulate": Color.WHITE}
	var before: Dictionary = item.duplicate(true)
	ItemView.update_item(sprite, mark, item, style)
	check(sprite.visible and sprite.scale == Vector2(2, 2), "Facility view applies item visibility and highlight scale")
	check(sprite.texture == Items.get_item_texture(Items.SEASONING_BOX_ID) and mark.payload.servings == 2, "Ground ingredient displays current batch quantity without generating portions")
	check(item == before, "Facility view cannot rewrite processing snapshot")
	item.process_state = Items.PROCESS_STATE_CUT
	item.highlighted = false
	ItemView.update_item(sprite, mark, item, style)
	check(sprite.texture == texture and sprite.scale == Vector2.ONE and mark.item_id == Items.VEG_LEAF_ID, "Switching to cut ingredient clears seasoning display")
	item.has_item = false
	ItemView.update_item(sprite, mark, item, style)
	check(not sprite.visible and not mark.visible, "Empty facility clears both item and state mark")
	sprite.free()
