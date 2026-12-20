extends "res://tools/validate_conveyor_serving.gd"

const OrderGroups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Sources = preload("res://Scripts/Core/IngredientSourceDefs.gd")

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	var battle: Node = main.get_node("BattleManager")
	for fixture: Array in [
		[&"near", &"chaser", 300], [&"near", &"sprinter", 400],
		[&"left", &"ranged", 900], [&"left", &"sniper", 1200], [&"left", &"orbiter", 900],
		[&"right", &"slammer", 1600], [&"right", &"bruiser", 2200],
		[&"right", &"bullet_fan", 1600], [&"right", &"splitter", 1600]
	]:
		battle.reset_runtime_state()
		await settle()
		battle.enemy_pool.assign([fixture[1]])
		battle.enemy_spawn_drought.clear()
		for candidate in battle._get_region_enemy_candidates(fixture[0]):
			battle.enemy_spawn_drought[candidate] = 3 if candidate == fixture[1] else 0
		battle.current_wave_index = 0
		battle._spawn_enemy(fixture[0])
		var spawned: Array[Node] = get_nodes_in_group("battle_spawned_enemies")
		check(spawned.size() == 1, "Actual spawner creates " + String(fixture[1]))
		if spawned.size() != 1: continue
		var enemy: Node = spawned[0]
		stop(enemy)
		check(enemy.max_health == fixture[2] and enemy.current_health == fixture[2], "Final full-health target: " + String(fixture[1]))
		var source: Node = battle._get_enemy_scene_for_id(fixture[1]).instantiate()
		var speed_factor := 1.12 if fixture[0] == &"left" else (1.18 if fixture[0] == &"right" else 1.0)
		check(is_equal_approx(enemy.move_speed, source.move_speed * speed_factor), "Existing regional speed retained: " + String(fixture[1]))
		battle._apply_region_difficulty(enemy, fixture[0])
		check(enemy.max_health == fixture[2], "Repeated balance does not multiply health: " + String(fixture[1]))
		source.free()
	battle.reset_runtime_state()
	await settle()
	battle.enemy_pool.assign([&"bruiser"])
	battle.enemy_spawn_drought[&"slammer"] = 0
	battle.enemy_spawn_drought[&"bruiser"] = 3
	battle.current_wave_index = 3
	battle._spawn_enemy(&"right")
	var spawned: Array[Node] = get_nodes_in_group("battle_spawned_enemies")
	check(spawned.size() == 1 and spawned[0].max_health == 2200 + 3 * battle.enemy_health_wave_bonus, "Existing wave health bonus added once")
	for fixture: Array in [[&"near", [&"chaser", &"sprinter"]], [&"left", [&"ranged", &"sniper", &"orbiter"]], [&"right", [&"slammer", &"bruiser", &"bullet_fan", &"splitter"]]]:
		battle.enemy_pool.assign(fixture[1])
		for enemy_id in fixture[1]:
			check(battle._get_enemy_scene_for_id(enemy_id).resource_path != "", "Configured enemy resolves to a concrete scene: " + String(enemy_id))
	check(battle._get_enemy_scene_for_id(&"unknown_enemy").resource_path.is_empty(), "Unknown enemy ids are rejected instead of silently spawning chickens")
	var expected_near: Array[StringName] = [&"chaser", &"sprinter"]
	var expected_left: Array[StringName] = [&"ranged", &"sniper", &"orbiter"]
	var expected_right: Array[StringName] = [&"slammer", &"bruiser", &"bullet_fan", &"splitter"]
	for day_index in [0, 1, 2, 3, 4, 5, 6]:
		for group: Dictionary in OrderGroups.create_default_order_groups(day_index):
			battle.configure_for_order_group(group)
			var configured_near: Array[StringName] = battle._get_region_enemy_candidates(&"near")
			var configured_left: Array[StringName] = battle._get_region_enemy_candidates(&"left")
			var configured_right: Array[StringName] = battle._get_region_enemy_candidates(&"right")
			check(configured_near == expected_near, "Near-region roster remains day-independent in %s" % group.id)
			check(configured_left == expected_left, "Left-region roster remains day-independent in %s" % group.id)
			check(configured_right == expected_right, "Right-region roster remains day-independent in %s" % group.id)
	check(battle.REGION_DEFEAT_EXPERIENCE == {&"near": 1, &"left": 2, &"right": 3}, "Regional enemy XP is 1 / 2 / 3")
	check(battle.REGION_BATTLE_DROP_BONUS == {&"near": 0, &"left": 1, &"right": 2}, "Western and eastern enemies drop more ingredients")
	check(Sources.get_forage_items(&"left") == [Items.CABBAGE_ID, Items.TOFU_ID, Items.MUSHROOM_ID], "Western forage replaces sunny berry with dill")
	check(Sources.get_forage_items(&"right") == [Items.VEG_ROOT_ID, Items.SUN_SEED_ID], "Eastern forage no longer duplicates dill")
	var leaf_sources := Sources.get_sources_for_item(Items.VEG_LEAF_ID)
	var leaf_forage_regions := leaf_sources.filter(func(source: Dictionary) -> bool: return "采集" in Array(source.get("methods", [])))
	var leaf_enemy_regions := leaf_sources.filter(func(source: Dictionary) -> bool: return "战斗" in Array(source.get("methods", [])))
	check(leaf_forage_regions.size() == 1 and leaf_forage_regions[0].region == &"near", "Crisp sprout is forageable only in the near region")
	check(leaf_enemy_regions.size() == 1 and leaf_enemy_regions[0].region == &"left", "Crisp sprout has one battle-drop source in the left region")
	for region_id in Sources.REGION_ORDER:
		var region_node: Node = main.get_node("ForageRegion" + String(region_id).capitalize()) if region_id != &"near" else main.get_node_or_null("ForageRegionNear")
		if region_node != null:
			check(Items.VEG_LEAF_ID not in region_node.forage_item_ids or region_id == &"near", "Crisp sprout does not appear in a second forage region")
	# The real day-3 rush pool omits chicken and sand armor beetle. Regional base
	# enemies must still remain eligible for inventory balance.
	battle.enemy_pool.assign([&"sprinter", &"splitter", &"ranged"])
	var near_candidates: Array[StringName] = battle._get_region_enemy_candidates(&"near")
	var left_candidates: Array[StringName] = battle._get_region_enemy_candidates(&"left")
	check(&"chaser" in near_candidates and &"sprinter" in near_candidates, "Near region retains chicken and hare when a day pool omits chicken")
	check(&"ranged" in left_candidates and &"sniper" in left_candidates and &"orbiter" in left_candidates, "Left region retains all beetles when a day pool omits them")
	var storage: Node = battle.level_refs.get_storage_manager()
	storage.clear_all()
	storage.add_stock(preload("res://Scripts/Kitchen/ItemDefinitions.gd").MEAT_WHITE_ID, 0)
	storage.add_stock(preload("res://Scripts/Kitchen/ItemDefinitions.gd").SHRIMP_ID, 30)
	var chicken_picks := 0
	for index in range(1000):
		if battle._pick_enemy_id(&"near") == &"chaser": chicken_picks += 1
	check(chicken_picks >= 750, "Thirty-item meat deficit strongly favors its source enemy (%d/1000)" % chicken_picks)
	for enemy_id in [&"sprinter", &"sprinter", &"sprinter"]: battle._register_enemy_spawn(enemy_id, &"near")
	check(battle._pick_enemy_id(&"near") == &"chaser", "Three-spawn drought protection guarantees the missing chicken next")
	for enemy_id in [&"ranged", &"ranged", &"ranged"]: battle._register_enemy_spawn(enemy_id, &"left")
	var guaranteed_left_pick: StringName = battle._pick_enemy_id(&"left")
	check(guaranteed_left_pick in [&"sniper", &"orbiter"], "Three-spawn drought protection guarantees an unspawned left-region enemy")
	var progression: RefCounted = battle.level_refs.get_level_flow_controller().progression_state
	var unlocked_before: Array[StringName] = progression.unlocked_dish_ids.duplicate()
	progression.unlocked_dish_ids.clear()
	battle._refresh_unlocked_recipe_battle_ingredients()
	check(is_equal_approx(battle._get_inventory_weighted_enemy_weight(&"chaser"), 1.0), "Ununlocked drop ingredients do not receive a refresh bonus")
	progression.unlocked_dish_ids.assign(unlocked_before)
	battle._refresh_unlocked_recipe_battle_ingredients()
	for path: String in ["sandworm_boss", "scorpion_boss", "vulture_boss", "monitor_boss"]:
		var boss: Node = load("res://Scenes/Enemies/" + path + ".tscn").instantiate()
		main.add_child(boss)
		stop(boss)
		var before: int = boss.max_health
		battle._apply_region_difficulty(boss, &"right")
		check(boss.max_health == before, "Boss health unchanged: " + path)
		boss.free()
	print("REGION ENEMY HEALTH: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)
