extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Requirements = preload("res://Scripts/Core/MenuRequirementsQuery.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const Modifiers = preload("res://Scripts/Progression/RunModifierDefs.gd")
const Events = preload("res://Scripts/Progression/NightEventDefs.gd")
const Orders = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5): await process_frame

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func run() -> void:
	for tier in range(1, 4):
		check(is_equal_approx(Modifiers.effect(&"xp", tier, true).multiplier, 1.0 + [0.10, 0.20, 0.30][tier - 1]), "Permanent global XP reward tier updated")
	var xp_offers := 0
	for seed_value in range(100):
		var xp_rng := RandomNumberGenerator.new()
		xp_rng.seed = seed_value
		for offer: Dictionary in Modifiers.difficulty_offers(2, xp_rng):
			if offer.get("reward", &"") == &"xp":
				xp_offers += 1
				check(is_equal_approx(offer.reward_multiplier, 1.0 + [0.15, 0.30, 0.45][int(offer.tier) - 1]), "Daily difficulty XP reward tier updated")
	check(xp_offers > 0, "Sampled daily difficulty XP reward")
	var xp_progression := preload("res://Scripts/Core/RunProgressionState.gd").new()
	var xp_curve: Array[int] = []
	for current_level in range(1, 11): xp_curve.append(xp_progression._get_xp_requirement_for_level(current_level))
	check(xp_curve == [20, 30, 40, 50, 65, 80, 95, 110, 130, 150], "XP gates follow the approved early, middle and late curve")
	var previous_level_threshold: int = xp_progression._get_xp_requirement_for_level(2)
	xp_progression.xp = previous_level_threshold - 1
	xp_progression.add_xp(1)
	check(xp_progression.level == 2 and xp_progression.xp_for_next_level == 30, "Level-up adopts the next XP gate and awards the existing progression normally")
	for tier in range(1, 4):
		check(is_equal_approx(Modifiers.effect(&"gold", tier, true).multiplier, 1.0 + [0.05, 0.10, 0.15][tier - 1]), "Permanent gold tiers reduced")
	var gold_offers := 0
	var event_gold_offers := 0
	for seed_value in range(100):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for offer: Dictionary in Modifiers.difficulty_offers(2, rng):
			if offer.get("reward", &"") == &"gold":
				gold_offers += 1
				check(is_equal_approx(offer.reward_multiplier, 1.0 + [0.10, 0.20, 0.30][int(offer.tier) - 1]), "Daily gold tiers reduced")
		for offer: Dictionary in Events.chaos_choices(seed_value):
			if offer.buff.key == &"gold":
				event_gold_offers += 1
				check(is_equal_approx(offer.buff.multiplier, [1.05, 1.10, 1.20][int(offer.tier) - 1]), "Prankster gold tiers reduced")
	check(gold_offers > 0 and event_gold_offers > 0, "Sampled both gold offer sources")
	for argument: String in OS.get_cmdline_user_args():
		if not argument.begins_with("--baseline="): continue
		var baseline: Array = JSON.parse_string(FileAccess.get_file_as_string(argument.trim_prefix("--baseline=")))
		for row: Dictionary in baseline:
			var id := StringName(row.id)
			check(absf(float(Items.get_dish_gold_reward(id)) - float(row.gold) * 1.5) <= 1.0, "Base gold increased by 50% before rounding: " + String(id))
			check(Items.get_dish_xp_reward(id) == int(row.xp), "XP unchanged: " + String(id))
	for id: StringName in Items.get_all_dish_ids():
		var order := Orders._order("economy-audit", 1, id, 0)
		check(order.gold_reward == Items.get_dish_gold_reward(id), "Orders use the shared base gold template")
		var required := Requirements.collect_ingredient_ids([id])
		check(required.size() == required.reduce(func(total: Dictionary, ingredient: StringName) -> Dictionary: total[ingredient] = true; return total, {}).size(), "Raw dependencies are unique")
		for component: Dictionary in Items.get_display_recipe_for_dish(id):
			var component_id := StringName(component.item_id)
			if Items.is_barrel_drink(component_id):
				check(Items.get_barrel_input_item_id(component_id) in required, "Wine component retains brewing ingredient: " + String(id))
	for id: StringName in Items.BARREL_DRINK_IDS:
		check(Requirements.collect_ingredient_ids([id]) == [Items.get_barrel_input_item_id(id)], "Standalone wine retains exactly its brewing ingredient")
	var advanced: Array[StringName] = [Items.DRINK_SCORCH_DOUBLE_FERMENT_ID]
	check(Requirements.collect_ingredient_ids(advanced).has(Items.RICE_ID), "Advanced wine retains wheat through its ale input")
	var expected := Requirements.collect_ingredient_ids(advanced)
	expected.sort()
	check(Rules.collect_raw_ingredients(advanced) == expected, "Flavor and cabinet requirements share dependency expansion")
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	var state: RefCounted = flow.progression_state
	state.day_index = 1
	flow.run_context.state = Context.LevelState.NIGHT_REST
	var cabinets := {}
	for cabinet: Node in get_nodes_in_group("storage_facilities"):
		cabinets[cabinet.stored_item_id] = cabinet
	state.menu_drink_ids.clear()
	state.menu_non_drink_ids.clear()
	state.menu_dish_ids.clear()
	flow._sync_storage_cabinets_to_current_menu()
	var sync: Node = flow.get_node("CabinetRevealController")
	for id: StringName in Items.BARREL_DRINK_IDS:
		state.menu_drink_ids.assign([id])
		flow._sync_storage_cabinets_to_current_menu()
		var raw := Items.get_barrel_input_item_id(id)
		check(cabinets[raw].visible and cabinets[raw].menu_item_enabled, "Actual wine-only menu keeps raw cabinet visible: " + String(raw))
	state.menu_drink_ids.assign(advanced)
	flow._sync_storage_cabinets_to_current_menu()
	var wheat_box: Node = cabinets[Items.RICE_ID]
	check(wheat_box.visible and wheat_box.menu_item_enabled, "Actual advanced-wine-only menu keeps wheat cabinet")
	var hint: Node = wheat_box.get_node_or_null("NewCabinetHighlight")
	check(is_instance_valid(hint), "New cabinet is highlighted during its reveal night")
	if is_instance_valid(hint):
		hint._process(600.0)
		check(not hint.is_queued_for_deletion(), "Unmoved cabinet stays highlighted throughout night")
	# Simulate a reveal whose location search is still pending at sunrise.
	sync.pending[-1] = {"highlight": true}
	var day_before: int = state.day_index
	flow._enter_prepare_phase()
	check(state.day_index == day_before, "Sunrise uses same day index as preceding night")
	check(not bool(sync.pending[-1].highlight), "Delayed reveal cannot restore expired sunrise highlight")
	sync.pending.erase(-1)
	if is_instance_valid(hint):
		check(hint.is_queued_for_deletion() and not hint.visible, "Sunrise immediately dismisses unmoved cabinet highlight")
	await settle()
	flow._sync_storage_cabinets_to_current_menu()
	check(wheat_box.visible and not wheat_box.has_node("NewCabinetHighlight"), "Daytime resync keeps wine source without restarting highlight")
	var before_gold: int = state.gold
	state.modifiers.global_multipliers = {&"gold": 1.15}
	state.events.event_multipliers = {&"gold": 1.20}
	flow._apply_served_dish_rewards({"gold_reward": 100, "xp_reward": 0, "customer_completed": false})
	check(state.gold - before_gold == 135, "Actual serving adds contract and event gold percentages once")
	paused = false
	main.queue_free()
	await process_frame
	print("ECONOMY AND CABINET REVISION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
