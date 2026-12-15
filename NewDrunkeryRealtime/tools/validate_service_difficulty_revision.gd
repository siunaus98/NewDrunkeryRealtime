extends "res://tools/validate_conveyor_auto_feed.gd"

const Groups := preload("res://Scripts/Orders/OrderGroupDefs.gd")
class HitRecorder extends Node2D:
	var damage := 0
	func receive_hit(amount: int, _direction: Vector2 = Vector2.ZERO) -> void: damage = amount
	func get_hit_position() -> Vector2: return global_position
	func get_hit_radius() -> float: return 10.0

class FakeScorpion extends Node2D:
	var is_dead := false

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	var flow: Node = main.get_node("LevelFlowController")
	var map: Node = main.get_node("PrototypeMap")
	var manager: Node = main.get_node("OrderManager")
	var kitchen: Rect2 = map.get_kitchen_zone_bounds()
	check(get_nodes_in_group("serving_counters").size() == 7, "Exactly seven authored serving tables")
	for day in range(7):
		flow.progression_state.day_index = day
		flow._sync_serving_counters_to_day()
		var expected: int = [3, 3, 5, 5, 7, 7, 7][day]
		check(flow._get_unlocked_serving_counter_count() == expected, "Day %d unlocks %d counters" % [day + 1, expected])
		var visible := 0
		for counter: Node2D in get_nodes_in_group("serving_counters"):
			if counter.visible: visible += 1
		check(visible == expected, "Visible counter count matches day progression")
	for counter: Node2D in get_nodes_in_group("serving_counters"):
		var forward := counter.global_transform.y.normalized()
		var bounds: Rect2 = counter.get_conveyor_input_rect_global()
		var half := bounds.size.x * 0.5 if absf(forward.x) > 0.5 else bounds.size.y * 0.5
		var edge := counter.global_position - forward * half
		var shape: CollisionShape2D = counter.get_node("CollisionShape2D")
		var rect: Rect2 = shape.global_transform * shape.shape.get_rect()
		check(not rect.intersects(kitchen), "Table collision does not intrude into walking space")
		player.position = edge - forward * 24.1
		player.aim_direction = forward
		var hit: Dictionary = counter.evaluate_pickup_drop_focus(player, player.get_interaction_origin_world(), forward, player.interaction_radius, deg_to_rad(28))
		check(hit.get("valid", false), "Actual unchanged interaction range reaches bottom counter")
		player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(), forward, player.interaction_radius, player.interaction_angle_degrees, player.floor_interaction_radius)
		check(player.interaction_controller.get_current_interaction_target() == counter, "Production focus selects the intended table")
		var order := Groups._order("table_%d" % counter.slot_number_offset, counter.slot_number_offset + 1, Items.DRINK_GOLD_ALE_ID, 0)
		manager.set_orders([order])
		check(manager.take_order_at_slot(counter.slot_number_offset + 1, player), "Take order at target table")
		player.pick_up_item(Items.DRINK_GOLD_ALE_ID, Items.get_item_texture(Items.DRINK_GOLD_ALE_ID))
		check(counter.can_receive_item(player) and counter.receive_item_from_player(player), "Serving through real table API succeeds")
	# Cross the whole bottom lane with a real player collision body.
	manager.clear_orders()
	player.position = Vector2(1300, kitchen.end.y - 24.1)
	for i in range(400):
		player.push_controller.move_with_axis_separation(Vector2(5, 0), Vector2(300, 0), 300, false)
		player.push_controller.clamp_to_map_bounds()
	check(player.position.x > 3250, "All five tables leave the lower walking lane open")
	check(is_equal_approx(flow.customers_per_minute, 2.5), "Ordinary arrival rate is two point five per minute")
	var schedule = load("res://Scripts/Orders/CustomerArrivalSchedule.gd").new()
	schedule.reset(2.5, 17)
	var total_gap := 0.0
	for i in range(100):
		schedule.arrived()
		total_gap += schedule.remaining
	check(absf(total_gap / 100.0 - 24.0) < 2.0, "Ordinary single-course arrival mean remains approximately twenty-four seconds")
	check(schedule.course_interval_multiplier(1) == 1.0 and schedule.course_interval_multiplier(2) == 1.2 and schedule.course_interval_multiplier(3) == 1.4, "Multi-course customers receive longer, bounded arrival intervals")
	var two: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CRISP_PLATE_ID]
	var three: Array[StringName] = two.duplicate()
	three.append(Items.DISH_ROYAL_ROAST_PLATE_ID)
	check(Groups.get_customer_patience(two) >= (Items.get_dish_patience_duration(two[0]) + Items.get_dish_patience_duration(two[1])) * 1.15, "Two-course guest gets all preparation time plus service buffer")
	check(Groups.get_customer_patience(three) > Groups.get_customer_patience(two), "Three-course guest has more time than two-course guest")
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in range(40):
		check(Groups.create_arriving_customer(three, 3, 1, i, rng, &"", false).size() == 1, "Protection after a three-course guest produces an ordinary guest")
	# Recipe quantities and real assembly matching stay consistent.
	var families := {}
	for recipe: Dictionary in Items.get_recipes():
		var id: StringName = recipe.output_item_id
		var count := 0
		var boss := false
		var inputs: Array[Dictionary] = []
		var family_tokens: Array[String] = []
		for entry: Dictionary in recipe.ingredients:
			count += int(entry.count)
			boss = boss or Items.is_boss_ingredient(entry.item_id)
			for i in range(int(entry.count)):
				inputs.append({"item_id": entry.item_id, "process_state": entry.process_state})
				family_tokens.append("%s:%s" % [entry.item_id, Items.get_process_family(entry.process_state)])
		if not boss and int(recipe.difficulty) >= 2:
			var expected := int(recipe.difficulty) if Items.is_drink(id) else int(recipe.difficulty) + 1
			check(count == expected, "Medium/high drinks use two/three inputs; food uses three/four: " + String(id))
		family_tokens.sort()
		var key := "|".join(family_tokens)
		check(not families.has(key), "No simplified recipe duplicates another dish: " + String(id))
		families[key] = id
		check(Items.find_matching_recipe(inputs).get("output_item_id", &"") == id, "Production assembly still creates intended dish: " + String(id))
	check(Items.get_dish_reward_breakdown(Items.DISH_DILL_FOWL_POT_ID).brew_servings == 1, "Dill fowl pot complexity is represented by its required drink")
	var small_rewards: Dictionary = Items.get_dish_reward_breakdown(Items.DISH_CRISP_PLATE_ID)
	var main_rewards: Dictionary = Items.get_dish_reward_breakdown(Items.DISH_RED_ROLL_ID)
	check(Items.SMALL_PLATE_BASE_GOLD_MULTIPLIER == 1.15 and Items.MAIN_DISH_BASE_XP_MULTIPLIER == 1.15, "Small plates gain base gold and main dishes gain base XP")
	check(Items.DISH_MATURATION_REWARD_WEIGHT == 2.0 and small_rewards.has("gold") and main_rewards.has("xp"), "Maturity flexibility is paid in the base reward formula")
	var day_three_recipes := preload("res://Scripts/Progression/DailyRecipeRewards.gd").select_recipes(3, [], 20261214)
	var day_four_recipes := preload("res://Scripts/Progression/DailyRecipeRewards.gd").select_recipes(4, day_three_recipes, 20261214)
	check(day_three_recipes.any(func(id: StringName) -> bool: return Items.get_item_category(id) == &"dessert" and Items.get_dish_difficulty(id) == 2), "Day three receives the medium dessert slot")
	check(day_four_recipes.any(func(id: StringName) -> bool: return Items.get_item_category(id) == &"drink" and Items.get_dish_difficulty(id) == 3), "Day four receives the high drink slot")
	check(Items.get_dish_reward_breakdown(Items.DISH_SUNRISE_BANQUET_ID).ingredient_kinds == 4, "Sunrise dessert uses four different inputs without quantity exceptions")
	# Verify actual light/heavy hit damage, rather than just exported defaults.
	player.position = kitchen.get_center()
	var target := HitRecorder.new()
	target.position = player.position + player.attack_origin_offset + Vector2(80, 0)
	main.add_child(target)
	target.add_to_group("damageables")
	var combat: RefCounted = player.combat_controller
	combat.attack_cooldown_remaining = 0
	combat.try_attack(Vector2.RIGHT, func(_point: Vector2) -> bool: return true)
	check(target.damage == 100, "Actual unbuffed light hit deals one hundred percent")
	combat.attack_cooldown_remaining = 0
	combat.try_attack(Vector2.RIGHT, func(_point: Vector2) -> bool: return true, 1.0)
	check(target.damage == 300, "Actual unbuffed fully charged heavy hit deals three hundred percent")
	var battle: Node = main.get_node("BattleManager")
	flow.progression_state.day_index = 3
	flow.run_context.initialize({"boss_enhanced_map_mechanism_id": &"quicksand", "map_mechanism_ids": [&"quicksand"]})
	flow._enter_prepare_phase()
	check(battle.has_active_boss() and flow.prepare_time_remaining == flow.prepare_phase_duration, "BOSS exists immediately at preparation start")
	var boss: Node = get_first_node_in_group("map_mechanism_bosses")
	check(boss.current_health == 10000, "First regional BOSS starts at ten thousand health")
	check(flow._get_service_duration() == 180.0, "BOSS day ordinary service uses the normal three-minute budget")
	battle.spawn_scheduled_boss()
	check(get_nodes_in_group("map_mechanism_bosses").size() == 1, "Preparation and service share the same BOSS without duplicate spawns")
	var scarabs: Node = main.get_node("ScarabMechanismController")
	check(scarabs.spawn_interval_min == 50.0 and scarabs.spawn_interval_max == 60.0, "Scarab timing is fifty to sixty seconds")
	for i in range(30):
		scarabs._reset_spawn_timer()
		check(scarabs.spawn_remaining >= 50.0 and scarabs.spawn_remaining <= 60.0, "Live scarab timer obeys new limits")
	check(scarabs.boss_burst_count == 3 and scarabs.boss_burst_rest == 40, "Scorpion summons three bugs with forty-second rests")
	var fake_scorpion := FakeScorpion.new()
	main.add_child(fake_scorpion)
	scarabs.active = true
	scarabs.business_running = true
	scarabs.boss_scarab_mode = true
	check(scarabs.begin_boss_burst(fake_scorpion) and scarabs.burst_remaining == 3, "Scorpion's first summon wave contains three scarabs")
	scarabs._cancel_boss_burst()
	check(scarabs.begin_boss_burst(fake_scorpion) and scarabs.burst_remaining == 4, "Scorpion's second summon wave adds one scarab")
	scarabs._cancel_boss_burst()
	check(scarabs.begin_boss_burst(fake_scorpion) and scarabs.burst_remaining == 5, "Scorpion's third summon wave adds another scarab")
	var flow_max_before: int = flow.magic_max
	flow._on_level_up_reached(3)
	check(flow.magic_max == flow_max_before, "Odd-numbered levels do not raise magic capacity")
	flow._on_level_up_reached(4)
	check(flow.magic_max == flow_max_before + 1, "Every second level raises magic capacity by one")
	var shop: Node = flow.night_shop_controller
	shop.progression_state = flow.progression_state
	shop._rebuild_merchant_shop_items()
	check(shop._get_shop_categories()[1].title == "强化" and not shop.merchant_shop_items.any(func(item: Dictionary) -> bool: return StringName(item.get("upgrade_id", &"")) == &"station_speed"), "Legacy generic kitchen upgrades are absent from the dedicated upgrade category")
	for path: String in ["sandworm_boss", "scorpion_boss", "vulture_boss", "monitor_boss"]:
		var instance: Node = load("res://Scenes/Enemies/%s.tscn" % path).instantiate()
		check(instance.max_health == (15000 if path == "monitor_boss" else 10000), "Scene health matches agreed BOSS tuning: " + path)
		if path == "scorpion_boss": check(instance.scorpion_escape_heal_per_item == 200, "Scorpion healing matches smaller health pool")
		instance.free()
	main.queue_free()
	await process_frame
	print("SERVICE DIFFICULTY REVISION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

