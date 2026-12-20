extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	var families := {}
	for recipe: Dictionary in Items.get_recipes():
		var id: StringName = recipe.output_item_id
		var total := 0
		var kinds := {}
		var inputs: Array[Dictionary] = []
		var tokens: Array[String] = []
		for entry: Dictionary in recipe.ingredients:
			total += int(entry.count)
			kinds[entry.item_id] = true
			for portion in range(int(entry.count)):
				inputs.append({"item_id": entry.item_id, "process_state": entry.process_state})
				tokens.append("%s:%s" % [entry.item_id, Items.get_process_family(entry.process_state)])
		if recipe.difficulty >= 2:
			var expected := 5 if Items.is_boss_dish(id) else (int(recipe.difficulty) if Items.is_drink(id) else int(recipe.difficulty) + 1)
			check(total == expected and kinds.size() == expected, "Drink/food tiers require their agreed distinct input counts: " + String(id))
		tokens.sort()
		var key := "|".join(tokens)
		check(not families.has(key), "Recipes stay distinguishable even with wrong maturity: " + String(id))
		families[key] = id
		check(Items.find_matching_recipe(inputs).get("output_item_id", &"") == id, "Actual assembly recognizes canonical recipe: " + String(id))
		check(Items.get_dish_gold_reward(id) > 0 and Items.get_dish_xp_reward(id) > 0, "Dish pays positive base gold and XP: " + String(id))
		var signed := Items.get_recipe_signature(recipe.ingredients)
		check(Items.signature_matches_recipe_process_family(signed, recipe.ingredients), "Recipe signatures stay valid: " + String(id))
		for sample in range(10):
			var requested: Array = Items.instantiate_order_recipe_for_dish(id)
			var actual: Array[Dictionary] = []
			for entry: Dictionary in requested:
				for i in range(int(entry.get("count", 1))):
					actual.append({"item_id": entry.item_id, "process_state": entry.process_state})
			check(Items.find_matching_recipe(actual).get("output_item_id", &"") == id, "Order maturity variants still assemble the requested dish: " + String(id))
		var order: Dictionary = Groups._order("audit", 1, id, 0)
		check(order.gold_reward == Items.get_dish_gold_reward(id) and order.xp_reward == Items.get_dish_xp_reward(id), "Actual order uses re-evaluated rewards: " + String(id))
	check(Items.get_process_work_cost(Items.PROCESS_STATE_ROAST_RARE) > Items.get_process_work_cost(Items.PROCESS_STATE_GRIND_FINE) and Items.get_process_work_cost(Items.PROCESS_STATE_GRIND_COARSE) >= Items.get_process_work_cost(Items.PROCESS_STATE_CUT), "Roast always costs more than grind, which costs at least cutting")
	check(Items.get_process_precision_cost(Items.PROCESS_STATE_ROAST_RARE) > Items.get_process_precision_cost(Items.PROCESS_STATE_GRIND_FINE), "Timing-sensitive roasting adds a larger attention budget than grinding")
	check(Items.get_ingredient_acquisition_cost(Items.EGG_ID) > Items.get_ingredient_acquisition_cost(Items.RICE_ID), "Low-yield fruit costs more than abundant grain from the same region")
	check(Items.get_ingredient_acquisition_cost(Items.CAMEL_MEAT_ID) > Items.get_ingredient_acquisition_cost(Items.MEAT_RED_ID) and Items.get_ingredient_acquisition_cost(Items.SHRIMP_ID) > Items.get_ingredient_acquisition_cost(Items.MEAT_WHITE_ID), "Stronger enemies and fewer meat drops cost more")
	check(Items.get_dish_reward_breakdown(Items.DRINK_GOLD_ALE_ID).brew_gold_premium == 0, "Standalone drinks do not get an assembled-dish dependency premium")
	# Compare otherwise identical synthetic recipes through the production API.
	# Restore the static cache after each case so no game data is left modified.
	var probe: Dictionary = Items.get_recipes()[0]
	var saved: Array = probe.ingredients.duplicate(true)
	var id: StringName = probe.output_item_id
	var variants: Array[StringName] = [Items.PROCESS_STATE_CUT, Items.PROCESS_STATE_GRIND_FINE, Items.PROCESS_STATE_ROAST_RARE]
	var payouts: Array[Dictionary] = []
	for state in variants:
		probe.ingredients = [Items._ingredient(Items.RICE_ID, state), Items._ingredient(Items.EGG_ID, Items.PROCESS_STATE_CUT)]
		payouts.append(Items.get_dish_reward_breakdown(id))
	check(payouts[2].gold > payouts[1].gold and payouts[1].gold >= payouts[0].gold and payouts[2].xp > payouts[1].xp and payouts[1].xp >= payouts[0].xp, "Actual same-dish rewards follow roast > grind >= cut in both gold and XP")
	probe.ingredients = [Items._ingredient(Items.DRINK_GOLD_ALE_ID, Items.PROCESS_STATE_NONE), Items._ingredient(Items.EGG_ID, Items.PROCESS_STATE_CUT)]
	var brewed := Items.get_dish_reward_breakdown(id)
	check(brewed.gold > payouts[0].gold and brewed.xp > payouts[0].xp, "Replacing a cut grain with its brewed drink increases both actual rewards")
	check(brewed.brew_gold_premium == Items.BREW_GOLD_PREMIUM_PER_SERVING and brewed.brew_xp_premium == Items.BREW_XP_PREMIUM_PER_SERVING, "Required basic drink includes one explicit dependency premium")
	probe.ingredients = [Items._ingredient(Items.DRINK_GOLD_ALE_ID, Items.PROCESS_STATE_NONE)]
	var drink_cost := Items.get_dish_reward_breakdown(id)
	probe.ingredients = [Items._ingredient(Items.RICE_ID, Items.PROCESS_STATE_GRIND_FINE)]
	var grind_cost := Items.get_dish_reward_breakdown(id)
	check(is_equal_approx(drink_cost.acquisition_cost, Items.get_ingredient_acquisition_cost(Items.RICE_ID) / 2.0) and is_equal_approx(grind_cost.acquisition_cost, Items.get_ingredient_acquisition_cost(Items.RICE_ID) / 4.0), "Brew and grind raw acquisition costs respect actual two/four serving yields")
	probe.ingredients = [Items._ingredient(Items.RICE_ID, Items.PROCESS_STATE_ROAST_RARE)]
	var fixed_cost := Items.get_dish_reward_breakdown(id)
	probe.ingredients = [Items._ingredient(Items.RICE_ID, Items.PROCESS_STATE_ROAST_RARE, 1, [Items.PROCESS_STATE_ROAST_RARE, Items.PROCESS_STATE_ROAST_MEDIUM, Items.PROCESS_STATE_ROAST_WELL])]
	var variable_cost := Items.get_dish_reward_breakdown(id)
	check(variable_cost.gold > fixed_cost.gold and variable_cost.xp >= fixed_cost.xp, "Order-specific maturity possibilities add planning cost rather than silently relaxing an exact customer request")
	probe.ingredients = saved
	await validate_acquisition_and_serving()
	print("RECIPE WORKLOAD ECONOMY: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func validate_acquisition_and_serving() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in range(3): await process_frame
	paused = false
	stop(main)
	var battle: Node = main.get_node("BattleManager")
	var sources = preload("res://Scripts/Core/IngredientSourceDefs.gd")
	for id: StringName in [Items.MEAT_WHITE_ID, Items.SHRIMP_ID, Items.MEAT_RED_ID, Items.CAMEL_MEAT_ID]:
		var region: StringName = &"near" if id in [Items.MEAT_WHITE_ID, Items.SHRIMP_ID] else &"right"
		var enemy_id: StringName = &""
		for entry: Dictionary in sources.get_enemy_drop_entries(region):
			if entry.item_id == id: enemy_id = entry.enemy_id
		var enemy: Node = battle._get_enemy_scene_for_id(enemy_id).instantiate()
		main.add_child(enemy)
		stop(enemy)
		enemy.set_meta("enemy_type", enemy_id)
		battle._apply_region_difficulty(enemy, region)
		var spec: Dictionary = Items.INGREDIENT_ACQUISITION_PROFILE[id]
		check(enemy.max_health == int(spec.health), "Acquisition budget matches real regional health: " + String(id))
		var expected_drop := (float(enemy.drop_count_min) + float(enemy.drop_count_max)) * 0.5 + float(Items.INGREDIENT_VALUE_PROFILE[id].battle_drop_bonus)
		check(is_equal_approx(expected_drop, float(spec["yield"])), "Acquisition budget matches real expected meat drops: " + String(id))
		enemy.free()
	for id: StringName in Items.INGREDIENT_ACQUISITION_PROFILE:
		var spec: Dictionary = Items.INGREDIENT_ACQUISITION_PROFILE[id]
		if spec.source != &"forage": continue
		var range := Items.get_forage_yield_range(id)
		check(is_equal_approx((range.x + range.y) * 0.5, float(spec["yield"])), "Acquisition budget matches actual forage yield: " + String(id))
		var fastest := INF
		for region: String in ["Near", "Left", "Right"]:
			var node: Node = main.get_node("ForageRegion" + region)
			if id in node.forage_item_ids: fastest = minf(fastest, node.search_duration)
		check(is_equal_approx(fastest, float(spec.action_seconds)), "Acquisition budget matches fastest available gathering route: " + String(id))
	for mechanism: StringName in [&"quicksand", &"scarab", &"sandstorm", &"monitor"]:
		battle.reset_runtime_state()
		await process_frame
		battle.configure_for_order_group({"boss_enhanced_map_mechanism_id": mechanism, "final_boss": mechanism == &"monitor"})
		battle.enter_prepare_phase()
		battle.spawn_scheduled_boss()
		var boss: Node = get_first_node_in_group("map_mechanism_bosses")
		check(is_instance_valid(boss), "Real battle manager spawns budgeted BOSS: " + String(mechanism))
		if is_instance_valid(boss):
			stop(boss)
			var spec: Dictionary = Items.INGREDIENT_ACQUISITION_PROFILE[boss.drop_item_id]
			check(boss.max_health == int(spec.health) and boss.drop_count == int(spec["yield"]), "BOSS acquisition budget matches runtime overrides, not stale scene defaults: " + String(mechanism))
	battle.reset_runtime_state()
	await process_frame
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = preload("res://Scripts/Core/LevelContext.gd").LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 100
	var actor: Node = main.get_node("Player")
	actor.set_meta("selected_character_id", &"economy_test")
	actor.blessing_controller.reset_run()
	flow.progression_state.xp_for_next_level = 100000
	check(main.get_node("FixedBarrelLeftA").servings_per_fill == int(Items.BASE_BREW_YIELD) and preload("res://Scripts/Kitchen/CarryItemRules.gd").GRIND_SERVINGS == int(Items.BASE_GRIND_YIELD), "Reward model amortizes actual normal barrel and grinder yields")
	var manager: Node = main.get_node("OrderManager")
	var counter: Node = main.get_node("TestServingCounter")
	counter.show()
	counter.focused_slot_index = 0
	for dish: StringName in [Items.DISH_DILL_FOWL_POT_ID, Items.DISH_SUNRISE_BANQUET_ID]:
		manager.set_orders([Groups._order("serve", 1, dish, 0)])
		manager.take_order_at_slot(1)
		var request: Dictionary = manager.get_active_order_for_slot(1)
		var before_gold: int = flow.progression_state.gold
		var before_xp: int = flow.progression_state.xp
		actor.clear_held_item()
		actor.pick_up_item(dish, Items.get_item_texture(dish), &"", Items.get_recipe_signature(request.recipe_items), {"uses_plate": true})
		check(counter.receive_item_from_player(actor), "Actual table accepts redesigned dish/dessert: " + String(dish))
		check(flow.progression_state.gold - before_gold == Items.get_dish_gold_reward(dish) and flow.progression_state.xp - before_xp == Items.get_dish_xp_reward(dish), "Actual settlement pays new gold and XP exactly once: " + String(dish))
	main.queue_free()
	await process_frame
