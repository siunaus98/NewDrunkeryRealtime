extends "res://tools/validate_conveyor_auto_feed.gd"

const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Banquet = preload("res://Scripts/Orders/BossBanquetDefs.gd")
const Carry = preload("res://Scripts/Kitchen/CarryItemRules.gd")
var flow: Node
var manager: Node
var assembly: Node
var shop: Node

func begin_service(remaining: float = 10.0) -> void:
	paused = false
	manager.clear_orders()
	manager.reset_day_tracking()
	flow.customer_arrival_controller.reset_day(2.5, 18)
	flow.progression_state.day_index = 0
	flow.progression_state.events.reset()
	flow.progression_state.modifiers.reset(19)
	flow.run_context.initialize({"regular_menu_dish_ids": [Items.DRINK_GOLD_ALE_ID]})
	flow.run_context.reputation_state = flow.progression_state.reputation_state
	flow.run_context.reputation = 500
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = remaining
	flow.day_transition_active = false
	flow.input_release_guard_active = false
	flow.boss_arrival_countdown_remaining = -1.0
	flow.service_started = true
	player.clear_held_item()

func order(id: String, slot: int = 1) -> Dictionary:
	return Groups._order(id, slot, Items.DRINK_GOLD_ALE_ID, 0)

func select_plate() -> Dictionary:
	shop._rebuild_merchant_shop_items()
	for i in range(shop.merchant_shop_items.size()):
		if shop.merchant_shop_items[i].id == &"extra_plate":
			shop.selected_shop_category_index = 2
			shop.selected_shop_index = i
			return shop.merchant_shop_items[i]
	return {}

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	assembly = main.get_node("AssemblyStation")
	shop = flow.night_shop_controller
	begin_service()
	flow.customer_arrivals.remaining = 8.0
	flow._process(4.99)
	check(manager.customers.is_empty(), "Final scheduled visitor is not moved earlier than the five-second boundary")
	flow._process(0.01)
	check(manager.customers.size() == 1 and is_equal_approx(flow.day_time_remaining, 5.0), "A visitor scheduled inside the last five seconds arrives at exactly five seconds remaining")
	check(flow.customer_traffic.arrivals_closed and not flow.can_summon_flyer_customer(), "Final visitor closes further scheduled and flyer arrivals")
	flow._process(5.0)
	check(manager.customers.size() == 1 and not manager.get_waiting_orders().is_empty(), "Unaccepted final visitor remains after closing")
	check(flow.run_context.state == Context.LevelState.WAVE_ACTIVE and flow.run_context.reputation == 500, "Closing neither expires the visitor nor settles the day early")
	var slot: int = manager.get_waiting_orders().front().target_slot
	check(manager.take_order_at_slot(slot), "Final visitor can be accepted after closing")
	manager.complete_current_order(slot)
	check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS and flow.run_context.perfect_service_awarded, "Serving the retained visitor can earn a perfect day")
	begin_service()
	flow.overlay_controller.hide_toast()
	flow.customer_arrivals.remaining = 100.0
	flow._process(10.0)
	check(not flow.overlay_controller.toast_label.visible, "Empty ordinary closing goes to settlement without a service-remaining toast")
	begin_service()
	manager.add_orders([order("pending")])
	flow.customer_arrivals.remaining = 8.0
	flow._process(5.0)
	check(manager.customers.size() == 1 and flow.customer_traffic.visits == 0, "Pending untaken order suppresses the final visitor")
	manager.take_order_at_slot(1)
	manager.complete_current_order(1)
	flow._process(1.0)
	check(manager.customers.is_empty() and flow.customer_traffic.visits == 0, "Finishing an order during the last five seconds cannot reopen arrivals")
	begin_service()
	manager.add_orders([order("accepted")])
	manager.take_order_at_slot(1)
	flow.customer_arrivals.remaining = 8.0
	flow._process(5.0)
	check(flow.customer_traffic.visits == 0, "Pending accepted order also suppresses the final visitor")
	begin_service()
	flow.customer_arrivals.remaining = 11.0
	flow._process(10.0)
	check(manager.customers.is_empty() and flow.customer_traffic.visits == 0, "No visitor is invented if the next deadline was after closing")
	begin_service(8.0)
	flow.customer_arrivals.remaining = 6.0
	flow._process(8.0)
	check(manager.customers.size() == 1 and flow.customer_traffic.visits == 1 and flow.run_context.service_closing, "A single frame crossing both deadlines still admits exactly one last visitor")
	begin_service()
	manager.add_orders([order("pending-a", 1), order("pending-b", 2)])
	manager.take_order_at_slot(1)
	flow.customer_arrivals.remaining = 100.0
	flow.overlay_controller.hide_toast()
	flow._process(10.0)
	check(manager.customers.size() == 2 and flow.run_context.reputation == 500, "Closing preserves accepted and unaccepted seated visitors together")
	check(flow.overlay_controller.toast_label.visible and flow.overlay_controller.toast_label.text.contains("停止迎客"), "Retained seated visitors justify the closing service reminder")
	manager._process(1000.0)
	check(flow.run_context.reputation == 440 and flow.run_context.failed_orders == 2, "Natural post-closing timeouts still penalize each failed visit")
	# BOSS buffer preserves untaken visits as well; BOSS never takes their seats.
	begin_service(0.0)
	manager.add_orders([order("boss-buffer-pending")])
	flow.run_context.selected_order_group = {"boss_special_guest": true, "boss_banquet": true}
	flow._begin_service_closing()
	check(manager.customers.size() == 1 and flow.boss_arrival_countdown_remaining == 30.0, "BOSS thirty-second buffer retains untaken ordinary visitors")
	for final_boss: bool in [false, true]:
		var banquet := Banquet.build(Groups.get_boss_special_orders(&"scarab"), final_boss, 5)
		check(is_equal_approx(banquet.front().special_guest_patience_duration, 240.0 if final_boss else 210.0), "Fourth-day patience is 210 and final-day patience stays 240")
	# Persistent capacity and price, immediate grant, no charge on failure.
	begin_service()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	flow.progression_state.reset(1000)
	shop.reset_persistent_state(flow.progression_state)
	assembly.reset_state()
	check(assembly.clean_plates == 3 and select_plate().cost == 150, "Single player starts with three plates and permanent shop offer costs 150")
	check(shop.purchase_selected() and flow.progression_state.gold == 850 and assembly.clean_plates == 4, "First real shop purchase grants one clean plate immediately")
	check(select_plate().cost == 250 and shop.purchase_selected() and assembly.clean_plates == 5 and flow.progression_state.gold == 600, "Second purchase costs 250 and grants exactly one plate")
	var saved: Dictionary = flow.progression_state.get_snapshot()
	var restored := Progression.new()
	restored.apply_snapshot(saved)
	check(restored.get_plate_capacity() == 5 and restored.get_next_plate_price() == 350, "Snapshot preserves purchased capacity and next price")
	assembly.reset_state()
	assembly.reset_state()
	check(assembly.clean_plates == 5, "Phase resets neither lose nor duplicate shop plates")
	flow.progression_state.events.extra_plates = -1
	assembly.reset_state()
	check(assembly.clean_plates == 4, "Porcelain sale remains independent of shop purchases")
	flow.progression_state.events.extra_plates = 0
	flow.progression_state.party_size = 3
	assembly.reset_state()
	check(assembly.clean_plates == 7, "Three players receive two extra initial plates in addition to purchases")
	flow.progression_state.gold = 349
	select_plate()
	check(not shop.purchase_selected() and assembly.clean_plates == 7 and flow.progression_state.gold == 349, "Insufficient gold cannot grant a plate or change the price")
	flow.progression_state.apply_snapshot(saved)
	assembly.reset_state()
	select_plate()
	check(shop.purchase_selected() and assembly.clean_plates == 6 and flow.progression_state.gold == 250, "Restoring capacity and buying uses the saved next price exactly once")
	# Wrong combinations consume ingredients and time, but no new plate.
	begin_service()
	assembly.clean_plates = 0
	assembly.stored_items.assign([Carry.portion(Items.VEG_LEAF_ID, Items.PROCESS_STATE_NONE)])
	check(assembly.interact_with_player(player), "Invalid combination produces trash through the real assembly API")
	check(assembly.stored_items.front().item_id == Items.TRASH_ID and assembly.take_item_to_player(player), "Trash can be collected with zero plates")
	check(player.get_held_item_id() == Items.TRASH_ID and not player.get_held_item_payload().get("uses_plate", false), "Fresh failed combination garbage has no invented plate")
	var bin: Node = get_nodes_in_group("pickup_drop_targets").filter(func(node: Node) -> bool: return node.get_script() == load("res://Scripts/Kitchen/TrashBin.gd")).front()
	check(bin.receive_item_from_player(player) and not player.is_holding_item(), "Discarding unplated trash never generates a dirty plate")
	player.pick_up_item(Items.TRASH_ID, Items.get_item_texture(Items.TRASH_ID), &"", "", {"uses_plate": true})
	check(bin.receive_item_from_player(player) and player.get_held_item_id() == Items.DIRTY_PLATE_ID, "Previously plated garbage still returns its existing plate")
	player.clear_held_item()
	flow.progression_state.reset(100)
	check(flow.progression_state.get_plate_capacity() == 3 and flow.progression_state.get_next_plate_price() == 150, "New run resets purchased plates and party size")
	await settle()
	main.free()
	set_meta("run_setup", {"player_count": 3})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	check(main.get_node("LevelFlowController").progression_state.party_size == 3 and main.get_node("AssemblyStation").clean_plates == 5, "Real three-player run setup provisions five initial plates")
	main.free()
	print("CLOSING AND PLATES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
