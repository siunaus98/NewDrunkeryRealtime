extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var main: Node
var flow: Node
var actor: Node
var manager: Node
var storage: Node
var failures: Array[String] = []
var days: Array[Dictionary] = []
var checks := 0
var test_seed: int = 20261126

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func frame() -> void:
	await process_frame
	await physics_frame

func process_component(entry: Dictionary) -> bool:
	actor.clear_held_item()
	var item_id: StringName = entry.item_id
	if Items.is_barrel_drink(item_id):
		return brew(item_id)
	check(storage.consume_stock(item_id), "Recipe consumes an ingredient from real inventory")
	actor.pick_up_item(item_id, Items.get_item_texture(item_id))
	var target_state: StringName = entry.get("process_state", &"")
	if Items.is_raw_state(target_state): return true
	var family := Items.get_process_family(target_state)
	var cooker: Node = main.get_node("CuttingStation" if family == &"cut" else "BakeCooker" if family == &"roast" else "GrindCooker")
	cooker.reset_state()
	actor.global_position = cooker.global_position + Vector2(0, 100)
	check(cooker.receive_item_from_player(actor), "Actual cooker accepts recipe input")
	for tick in range(1000):
		if cooker.item_process_state == target_state: break
		if family == &"cut": cooker.interact_with_player(actor)
		elif family == &"roast": cooker._process(0.05)
		else: cooker.process_hold_interaction(actor, 0.1)
	check(cooker.item_process_state == target_state, "Processing reaches requested maturity")
	return cooker.take_item_to_player(actor)

func brew(dish: StringName) -> bool:
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	barrel.reset_state()
	var ingredient: StringName = Items.get_barrel_input_item_id(dish)
	check(storage.consume_stock(ingredient), "Wine uses real stock")
	actor.pick_up_item(ingredient, Items.get_item_texture(ingredient))
	check(barrel.receive_item_from_player(actor), "Barrel accepts wine ingredient")
	barrel._advance_fill(20)
	return barrel.take_item_to_player(actor)

func cook_and_serve(order: Dictionary) -> void:
	actor.clear_held_item()
	var dish: StringName = order.dish_item_id
	if Items.is_barrel_drink(dish):
		check(brew(dish), "Brewed wine is taken without plate")
	else:
		var assembly: Node = main.get_node("AssemblyStation")
		assembly.reset_state()
		for entry: Dictionary in order.get("recipe_items", Items.get_recipe_for_dish(dish)):
			for portion in range(maxi(int(entry.get("count", 1)), 1)):
				check(await process_component(entry), "Processed ingredient can be explicitly picked up")
				check(assembly.receive_item_from_player(actor), "Assembly receives recipe component")
				actor.clear_held_item() # Surplus seasoning portions remain outside this exact recipe.
		actor.global_position = assembly.global_position + Vector2(0, 160)
		check(assembly.interact_with_player(actor), "Exact recipe assembles")
		check(assembly.stored_items.size() > 0 and assembly.stored_items[0].item_id == dish, "Assembly result matches ordered dish")
		var sink: Node = main.get_node("PlateSink")
		if not Items.is_drink(dish) and assembly.clean_plates == 0:
			check(sink.rack.take_item_to_player(actor), "Real rack supplies clean plate")
		check(assembly.take_item_to_player(actor), "Dish plates through actual carry rules")
	var slot: int = order.target_slot
	var counter: Node = main.get_node("TestServingCounter" + (str(slot) if slot > 1 else ""))
	counter.focused_slot_index = 0
	actor.global_position = counter.global_position + Vector2(120, 0)
	check(counter.receive_item_from_player(actor), "Correct food serves through actual counter")
	if flow.run_context.state == Context.LevelState.LEVEL_SUCCESS:
		# The final Boss course closes service immediately. A real player cannot
		# wash during the result screen; wait for its deferred kitchen return.
		for settle_frame in range(4): await frame()
		check(paused and actor.get_held_item_id() == Items.DIRTY_PLATE_ID, "Final Boss service freezes gameplay and preserves its returned dirty plate")
		check(main.get_node("PrototypeMap").get_kitchen_zone_bounds().has_point(actor.global_position), "Final Boss service returns the player to the kitchen before the next night")
		return
	if actor.get_held_item_id() == Items.DIRTY_PLATE_ID:
		var sink: Node = main.get_node("PlateSink")
		check(sink.receive_item_from_player(actor), "Used plate returns to basin")
		actor.global_position = sink.to_global(sink.WASH_OFFSET) + Vector2(0, 90)
		for wash in range(20):
			if sink.dirty_plates == 0: break
			sink.process_hold_interaction(actor, 0.5)
			await process_frame
		check(sink.dirty_plates == 0, "Washing recovers plate for later customers")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="): test_seed = argument.trim_prefix("--seed=").to_int()
	seed(test_seed)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frame()
	stop_ticks(main)
	paused = false
	flow = main.get_node("LevelFlowController")
	actor = main.get_node("Player")
	manager = main.get_node("OrderManager")
	storage = main.get_node("StorageManager")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	for day in range(7):
		flow.progression_state.day_index = day
		flow.progression_state.modifiers.resolved_global_day = day
		flow._refresh_order_groups_for_current_day()
		var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
		flow.run_context.initialize(group)
		flow._enter_prepare_phase()
		flow.customer_arrivals.reset(3, test_seed + day)
		flow._start_wave_phase()
		check(manager.customers.size() == 1, "Each service opens with a single guest")
		# Explicit resupply fixture prevents economy balance from masking workflow errors.
		storage.fill_test_stock(60)
		for id: StringName in Items.get_all_ingredient_ids():
			if Items.is_boss_ingredient(id): storage.add_stock(id, 5)
		var served := 0
		var elapsed := 0.0
		var duration: float = flow.day_time_remaining
		while elapsed < duration - 0.1:
			for guest: Dictionary in manager.customers.values():
				if not bool(guest.get("accepted", false)): manager.take_order_at_slot(int(guest.target_slot), actor)
			var active: Array = manager.get_active_orders()
			if not active.is_empty():
				await cook_and_serve(active[0])
				served += 1
			var step := minf(20, duration - elapsed - 0.1)
			manager._process(step)
			flow._process(step)
			elapsed += step
			if step <= 0.001: break
			check(flow.run_context.state == Context.LevelState.WAVE_ACTIVE, "Run remains playable before closing")
		flow._process(0.2)
		if bool(group.get("boss_special_guest", false)):
			check(flow.run_context.special_guest_arrived, "Boss guest actually arrives at close")
			manager.take_order_at_slot(1, actor)
			for course in range(3):
				var special: Dictionary = {}
				for candidate: Dictionary in manager.get_active_orders():
					if bool(candidate.get("special_guest", false)): special = candidate; break
				check(not special.is_empty(), "Boss presents the next sequential course")
				if not special.is_empty(): await cook_and_serve(special)
		check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "Day completes through real closing/Boss service")
		for settle_frame in range(4): await frame()
		days.append({"day": day + 1, "ordinary_courses_served": served, "boss": bool(group.get("boss_special_guest", false)), "reputation": flow.run_context.reputation})
		print("REAL RUN DAY: ", days.back())
		if day < 6:
			flow._begin_post_result_menu_updates()
			for overlay in range(20):
				if flow.run_context.state == Context.LevelState.MENU_DISH_SELECT:
					var menu: Node = flow.menu_dish_select_controller
					menu.focused_column = 0
					menu.handle_primary_action()
					if menu.needs_replacement: menu.handle_primary_action()
					await process_frame
					flow._confirm_selected_menu_dish()
				elif flow.run_context.state == Context.LevelState.GLOBAL_MODIFIER_SELECT:
					flow.global_modifier_select_controller.selected_group_index = 0
					flow._confirm_global_modifier()
					await process_frame
					flow._confirm_global_modifier()
				else: break
			check(flow.is_night_rest_active(), "Post-service menu/global choices return to night state=%d" % flow.run_context.state)
			paused = false
			stop_ticks(main)
	var report := FileAccess.open("res://_artifact_work/real_run_playthrough_%d.json" % test_seed, FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks": checks, "failures": failures, "days": days, "note": "Accelerated scripted scene integration with 60-stock resupply fixture; not a balance or uninterrupted keyboard playtest."}, "\t"))
	main.queue_free()
	await process_frame
	print("REAL RUN PLAYTHROUGH: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
