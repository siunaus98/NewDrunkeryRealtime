extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Manager = preload("res://Scripts/Orders/OrderManager.gd")
var failures: Array[String] = []
var checks := 0
var manager: Node
var completions: Array[Dictionary] = []
var desserts: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error(text)

func signature(dish: StringName, state_override: StringName = &"") -> String:
	var parts: Array[Dictionary] = []
	for entry: Dictionary in Items.get_recipe_for_dish(dish):
		var copy := entry.duplicate(true)
		if state_override != &"" and Items.get_process_family(StringName(copy.process_state)) == &"roast": copy.process_state = state_override
		parts.append(copy)
	return Items.get_recipe_signature(parts)

func add_boss() -> void:
	manager.set_orders([{
		"order_id":"boss-1", "target_slot":1, "customer_name":"测试BOSS", "dish_item_id":Items.DISH_CRISP_PLATE_ID,
		"special_guest":true, "special_guest_id":"test", "special_guest_index":0, "special_guest_total":1,
		"special_guest_patience_duration":100.0, "patience_duration":100.0, "order_take_patience_duration":100.0,
		"gold_reward":100, "xp_reward":50, "recipe_items":Items.get_recipe_for_dish(Items.DISH_CRISP_PLATE_ID)
	}])
	check(manager.take_order_at_slot(1), "Boss accepts order")

func run() -> void:
	manager = Manager.new()
	root.add_child(manager)
	manager.order_completed.connect(func(data: Dictionary) -> void: completions.append(data))
	manager.dessert_served.connect(func(data: Dictionary) -> void: desserts.append(data))
	# Wrong material still follows the assembly contract and becomes trash.
	var wrong: Array[Dictionary] = [{"item_id":Items.EGG_ID, "process_state":Items.PROCESS_STATE_ROAST_WELL}, {"item_id":Items.EGG_ID, "process_state":Items.PROCESS_STATE_GRIND_FINE}]
	check(Items.find_matching_recipe(wrong, false).is_empty(), "Wrong material cannot match a dish recipe")
	check(Items.get_trash_item_data().item_id == Items.TRASH_ID, "Assembly has explicit trash output for invalid material")
	# Correct method family with a different roast stage is accepted by delivery.
	manager.set_orders([{"order_id":"normal-1", "target_slot":1, "dish_item_id":Items.DISH_GOLDEN_FLATBREAD_ID, "patience_duration":100.0, "gold_reward":20, "xp_reward":10, "recipe_items":Items.get_recipe_for_dish(Items.DISH_GOLDEN_FLATBREAD_ID)}])
	check(manager.take_order_at_slot(1), "Normal guest accepts order")
	var flexible: Dictionary = manager.get_active_order_for_delivery(1, Items.DISH_GOLDEN_FLATBREAD_ID, signature(Items.DISH_GOLDEN_FLATBREAD_ID, Items.PROCESS_STATE_ROAST_RARE))
	check(bool(flexible.get("quality_mismatch", false)), "Unrecorded roast maturity is accepted as a quality mismatch")
	manager.complete_current_order(1, true, "normal-1", {"quality_mismatch": true})
	check(int(completions.back().gold_reward) == 15 and int(completions.back().xp_reward) == 8, "Wrong maturity applies the 75 percent reward")
	manager.clear_orders()
	add_boss()
	manager.special_guest_time_remaining = 40.0
	manager.special_guest_patience_duration = 100.0
	manager.special_guest_rage_triggered = true
	manager.special_guest_overdue = true
	manager.special_guest_pressure_active = true
	var before: float = manager.special_guest_time_remaining
	var dessert := Items.DISH_QINGMEI_SWEET_BOWL_ID
	check(manager.can_offer_dessert(1, dessert, signature(dessert)), "Boss accepts dessert")
	check(manager.offer_dessert(1, dessert, signature(dessert)), "Boss dessert is served")
	check(is_equal_approx(manager.special_guest_time_remaining, before + 4.0) and manager.special_guest_pressure_active, "Boss dessert restores four percent but does not cancel rage")
	manager.complete_current_order(1, true, "boss-1")
	check(int(completions.back().gold_reward) in [127, 128] and int(completions.back().xp_reward) == 0, "Boss completion scales gold from 44 percent patience without inventing fixed XP: %s" % completions.back())
	var manual := preload("res://Scripts/UI/HelpSettingsPanel.gd").new()
	root.add_child(manual)
	for page in range(manual.PAGES.size()):
		manual.page = page
		var text := JSON.stringify(manual._page_entries())
		if page == 2: check(text.contains("垃圾") and text.contains("熟成度") and text.contains("收益"), "Manual explains trash, flexible maturity and quality rewards")
		if manual.PAGES[page][0] == "BOSS日": check(text.contains("BOSS") and text.contains("剩余耐心") and text.contains("共享耐心"), "Manual explains group hospitality and shared patience")
	manual.free()
	print("QUALITY AND BOSS HOSPITALITY: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
