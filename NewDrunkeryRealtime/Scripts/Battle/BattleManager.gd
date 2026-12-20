extends Node

signal boss_defeated(mechanism_id: StringName)

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const IngredientSourceDefs = preload("res://Scripts/Core/IngredientSourceDefs.gd")
const LevelRefs = preload("res://Scripts/Core/LevelRefs.gd")
const MapMechanismDefs = preload("res://Scripts/Core/MapMechanismDefs.gd")
const CHICKEN_ENEMY_SCENE := preload("res://Scenes/Enemies/chicken_enemy.tscn")
const PIG_ENEMY_SCENE := preload("res://Scenes/Enemies/pig_enemy.tscn")
const SLAM_ENEMY_SCENE := preload("res://Scenes/Enemies/slam_enemy.tscn")
const RANGED_ENEMY_SCENE := preload("res://Scenes/Enemies/ranged_enemy.tscn")
const BULLET_HELL_ENEMY_SCENE := preload("res://Scenes/Enemies/bullet_hell_enemy.tscn")
const BRUISER_ENEMY_SCENE := preload("res://Scenes/Enemies/bruiser_enemy.tscn")
const SNIPER_ENEMY_SCENE := preload("res://Scenes/Enemies/sniper_enemy.tscn")
const ORBITER_ENEMY_SCENE := preload("res://Scenes/Enemies/orbiter_enemy.tscn")
const SPLITTER_ENEMY_SCENE := preload("res://Scenes/Enemies/splitter_enemy.tscn")
const SANDWORM_BOSS_SCENE := preload("res://Scenes/Enemies/sandworm_boss.tscn")
const SCORPION_BOSS_SCENE := preload("res://Scenes/Enemies/scorpion_boss.tscn")
const VULTURE_BOSS_SCENE := preload("res://Scenes/Enemies/vulture_boss.tscn")
const MONITOR_BOSS_SCENE := preload("res://Scenes/Enemies/monitor_boss.tscn")
const BATTLE_DROP_SCENE := preload("res://Scenes/Battle/battle_drop.tscn")
const DropSpawnPlacement := preload("res://Scripts/Battle/DropSpawnPlacement.gd")

# Final regional base health, before the existing per-wave health bonus.
const REGION_ENEMY_HEALTH: Dictionary = {
	&"near": {&"ordinary": 300, &"strong": 400},
	&"left": {&"ordinary": 900, &"strong": 1200},
	&"right": {&"ordinary": 1600, &"strong": 2200}
}
const REGION_DEFEAT_EXPERIENCE: Dictionary = {&"near": 1, &"left": 2, &"right": 3}
const REGION_BATTLE_DROP_BONUS: Dictionary = {&"near": 0, &"left": 1, &"right": 2}
const STRONG_ENEMY_TYPES: Array[StringName] = [&"sprinter", &"sniper", &"bruiser"]

@export var base_enemies_per_wave: int = 4
@export var extra_enemies_per_order: int = 1
@export var max_concurrent_enemies: int = 6
@export var maintained_enemies_per_region: int = 1
@export var spawn_interval: float = 1.4
@export var drop_speed_min: float = 180.0
@export var drop_speed_max: float = 340.0
@export var enemy_speed_wave_bonus: float = 14.4
@export var enemy_health_wave_bonus: int = 10
@export_range(0.0, 1.0, 0.01) var non_meat_drop_chance: float = 0.28

var prototype_map: Node2D
var level_refs: LevelRefs
var spawn_points: Array[Vector2] = []
var spawn_points_by_region: Dictionary = {}
var battle_bounds: Rect2 = Rect2()
var allowed_meats: Array[StringName] = []
var allowed_drop_items: Array[StringName] = []
var allowed_non_meat_drops: Array[StringName] = []
var enemy_pool: Array[StringName] = []
var enemy_spawn_drought: Dictionary = {}
var unlocked_recipe_battle_ingredients: Array[StringName] = []
var unlocked_recipe_ingredients_cached := false
var boss_mechanism_id: StringName = &""
var boss_health_override: int = 0
var run_multipliers: Dictionary = {}
var boss_spawned: bool = false
var current_wave_index: int = -1
var target_spawn_count: int = 0
var spawned_count: int = 0
var spawn_cooldown_remaining: float = 0.0
var wave_active: bool = false
var rng := RandomNumberGenerator.new()
var recent_defeats: Array[Dictionary] = []
const RESPAWN_SAFE_RADIUS := 300.0
const RESPAWN_SAFE_SECONDS := 12.0

func _ready() -> void:
	rng.randomize()
	_resolve_scene_nodes()
	_refresh_battle_bounds()
	_refresh_spawn_points()

func _process(delta: float) -> void:
	for defeat: Dictionary in recent_defeats:
		defeat["remaining"] = float(defeat.remaining) - maxf(delta, 0.0)
	recent_defeats = recent_defeats.filter(func(defeat: Dictionary) -> bool: return float(defeat.remaining) > 0)
	if not wave_active:
		return

	spawn_cooldown_remaining = maxf(spawn_cooldown_remaining - delta, 0.0)
	if _get_active_enemy_count() >= max_concurrent_enemies:
		return
	if spawn_cooldown_remaining > 0.0:
		return

	_spawn_enemy(_get_region_needing_enemy())
	spawn_cooldown_remaining = spawn_interval

func configure_for_order_group(group_data: Dictionary) -> void:
	_refresh_unlocked_recipe_battle_ingredients()
	run_multipliers = Dictionary(group_data.get("run_multipliers", {})).duplicate(true)
	allowed_meats.clear()
	allowed_drop_items.clear()
	allowed_non_meat_drops.clear()
	var raw_allowed_meats: Variant = group_data.get("allowed_meats", [])
	if raw_allowed_meats is Array:
		for item_id in raw_allowed_meats:
			var ingredient_id := StringName(item_id)
			allowed_meats.append(ingredient_id)
			if ItemDefinitions.can_drop_ingredient_from_battle(ingredient_id):
				allowed_drop_items.append(ingredient_id)
				if not _is_meat_item(ingredient_id):
					allowed_non_meat_drops.append(ingredient_id)
	var raw_allowed_veggies: Variant = group_data.get("allowed_veggies", [])
	if raw_allowed_veggies is Array:
		for item_id in raw_allowed_veggies:
			var ingredient_id := StringName(item_id)
			if ItemDefinitions.can_drop_ingredient_from_battle(ingredient_id) and ingredient_id not in allowed_drop_items:
				allowed_drop_items.append(ingredient_id)
				if not _is_meat_item(ingredient_id):
					allowed_non_meat_drops.append(ingredient_id)
	enemy_pool.clear()
	boss_mechanism_id = StringName(group_data.get("boss_enhanced_map_mechanism_id", &""))
	boss_health_override = maxi(int(group_data.get("boss_health_override", 0)), 0)
	var raw_enemy_pool: Variant = group_data.get("enemy_pool", [])
	if raw_enemy_pool is Array:
		for enemy_id in raw_enemy_pool:
			var id := StringName(enemy_id)
			if id not in enemy_pool and not _get_enemy_scene_for_id(id).resource_path.is_empty():
				enemy_pool.append(id)
func reset_runtime_state() -> void:
	recent_defeats.clear()
	wave_active = false
	current_wave_index = -1
	target_spawn_count = 0
	spawned_count = 0
	boss_mechanism_id = &""
	boss_health_override = 0
	boss_spawned = false
	spawn_cooldown_remaining = 0.0
	_clear_spawned_enemies()
	_clear_battle_drops()

func enter_prepare_phase() -> void:
	_resolve_scene_nodes()
	_refresh_battle_bounds()
	_refresh_spawn_points()
	current_wave_index = -1
	target_spawn_count = max(base_enemies_per_wave, 1)
	spawned_count = _get_active_enemy_count()
	spawn_cooldown_remaining = 0.0
	wave_active = true

func start_wave(wave_index: int, wave_data: Dictionary, group_data: Dictionary) -> void:
	_resolve_scene_nodes()
	_refresh_battle_bounds()
	_refresh_spawn_points()
	configure_for_order_group(group_data)
	if wave_index == 0:
		_spawn_boss_if_needed()

	current_wave_index = wave_index
	target_spawn_count = _calculate_target_spawn_count(wave_data)
	spawned_count = _get_active_enemy_count()
	spawn_cooldown_remaining = 0.0
	wave_active = true

func end_wave() -> void:
	wave_active = false
	current_wave_index = -1
	target_spawn_count = 0
	spawned_count = _get_active_enemy_count()
	spawn_cooldown_remaining = 0.0

func end_level() -> void:
	reset_runtime_state()

func _resolve_scene_nodes() -> void:
	level_refs = LevelRefs.find_from(self)
	if level_refs == null:
		push_warning("BattleManager requires a LevelRefs node in the scene.")
		return
	prototype_map = level_refs.get_prototype_map() as Node2D

func _refresh_battle_bounds() -> void:
	if prototype_map != null and prototype_map.has_method("get_battle_zone_bounds"):
		battle_bounds = prototype_map.get_battle_zone_bounds()

func _refresh_spawn_points() -> void:
	spawn_points.clear()
	spawn_points_by_region.clear()
	if level_refs != null:
		spawn_points = level_refs.get_battle_spawn_points()

	if spawn_points.is_empty() and prototype_map != null and prototype_map.has_method("get_frontline_spawn_points"):
		var fallback_points: Array = prototype_map.get_frontline_spawn_points()
		for point in fallback_points:
			if point is Vector2:
				spawn_points.append(point)

	if prototype_map != null and prototype_map.has_method("get_battle_region_for_point"):
		for point in spawn_points:
			var region_id: StringName = prototype_map.get_battle_region_for_point(point)
			if region_id == &"":
				continue
			if not spawn_points_by_region.has(region_id):
				spawn_points_by_region[region_id] = []
			var region_points: Array = spawn_points_by_region[region_id]
			region_points.append(point)
			spawn_points_by_region[region_id] = region_points

func _calculate_target_spawn_count(wave_data: Dictionary) -> int:
	var order_count: int = 0
	var orders: Variant = wave_data.get("orders", [])
	if orders is Array:
		order_count = orders.size()
	return max(base_enemies_per_wave + order_count * extra_enemies_per_order + max(current_wave_index, 0), 1)

func _spawn_enemy(preferred_region_id: StringName = &"") -> void:
	var scene_root: Node = level_refs.get_runtime_root() if level_refs != null else get_parent()
	if scene_root == null or spawn_points.is_empty():
		return

	var enemy_id: StringName = _pick_enemy_id(preferred_region_id)
	var home_region_id: StringName = preferred_region_id if preferred_region_id != &"" else _get_home_region_for_enemy(enemy_id)
	var enemy_bounds: Rect2 = _get_bounds_for_region(home_region_id)
	var spawn_at := _pick_spawn_point_for_region(home_region_id, enemy_id)
	if spawn_at == Vector2.INF:
		return
	var enemy_scene: PackedScene = _get_enemy_scene_for_id(enemy_id)
	var enemy: CharacterBody2D = enemy_scene.instantiate()
	scene_root.add_child(enemy)
	enemy.add_to_group("battle_spawned_enemies")
	enemy.set_meta("enemy_type", enemy_id)
	enemy.set_meta("spawn_region", home_region_id)
	_register_enemy_spawn(enemy_id, home_region_id)
	enemy.global_position = spawn_at
	_play_spawn_reveal(enemy)

	var drop_item_id: StringName = _get_drop_item_for_enemy(enemy_id)
	if enemy.has_method("setup_for_battle"):
		enemy.setup_for_battle(drop_item_id, enemy_bounds, current_wave_index, enemy_speed_wave_bonus, enemy_health_wave_bonus)
	else:
		if enemy.has_method("set_movement_bounds"):
			enemy.set_movement_bounds(enemy_bounds)
		enemy.set("drop_item_id", drop_item_id)
	preload("res://Scripts/Progression/RunModifierDefs.gd").apply_enemy(enemy, run_multipliers)
	_apply_region_difficulty(enemy, home_region_id)

	if enemy.has_signal("defeated") and not enemy.defeated.is_connected(_on_enemy_defeated):
		enemy.defeated.connect(_on_enemy_defeated)

	spawned_count += 1

func _apply_region_difficulty(enemy: Node, region: StringName) -> void:
	if enemy.has_meta("region_difficulty_applied") or enemy.is_in_group("bosses") or not REGION_ENEMY_HEALTH.has(region):
		return
	var enemy_type := StringName(enemy.get_meta("enemy_type", &""))
	var health_kind: StringName = &"strong" if enemy_type in STRONG_ENEMY_TYPES else &"ordinary"
	var base_health: int = int(REGION_ENEMY_HEALTH[region][health_kind])
	enemy.set_meta("region_difficulty_applied", true)
	enemy.max_health = base_health + maxi(current_wave_index, 0) * maxi(enemy_health_wave_bonus, 0)
	enemy.current_health = enemy.max_health
	var attack_multiplier := 1.35 if region == &"left" else (1.7 if region == &"right" else 1.0)
	var speed_multiplier := 1.12 if region == &"left" else (1.18 if region == &"right" else 1.0)
	for property: Dictionary in enemy.get_property_list():
		var key := StringName(property.name)
		if key in [&"move_speed", &"projectile_speed"]:
			enemy.set(key, float(enemy.get(key)) * speed_multiplier)
		elif key in [&"contact_damage", &"dash_damage", &"slam_damage", &"lingering_hazard_damage", &"projectile_damage", &"bullet_damage"]:
			enemy.set(key, roundi(float(enemy.get(key)) * attack_multiplier))
	enemy._update_health_label()

func spawn_scheduled_boss() -> void:
	_spawn_boss_if_needed()

func _spawn_boss_if_needed() -> void:
	if boss_spawned or boss_mechanism_id == &"":
		return
	var scene_root: Node = level_refs.get_runtime_root() if level_refs != null else get_parent()
	if scene_root == null or prototype_map == null:
		return
	var boss_scene: PackedScene
	match boss_mechanism_id:
		MapMechanismDefs.QUICKSAND:
			boss_scene = SANDWORM_BOSS_SCENE
		MapMechanismDefs.SCARAB:
			boss_scene = SCORPION_BOSS_SCENE
		MapMechanismDefs.SANDSTORM:
			boss_scene = VULTURE_BOSS_SCENE
		&"monitor":
			boss_scene = MONITOR_BOSS_SCENE
		_:
			return
	var boss: CharacterBody2D = boss_scene.instantiate()
	var boss_at := _pick_spawn_point_for_region(&"top")
	if boss_at == Vector2.INF:
		boss_at = _get_bounds_for_region(&"top").get_center()
	if boss_health_override > 0:
		boss.set("max_health", boss_health_override)
	scene_root.add_child(boss)
	boss.add_to_group("battle_spawned_enemies")
	boss.set_meta("enemy_type", &"map_mechanism_boss")
	boss.set_meta("spawn_region", &"top")
	var boss_bounds := _get_bounds_for_region(&"top")
	boss.global_position = boss_at
	if boss.has_method("setup_for_battle"):
		boss.setup_for_battle(_get_boss_drop_item(boss_mechanism_id), boss_bounds)
	preload("res://Scripts/Progression/RunModifierDefs.gd").apply_enemy(boss, run_multipliers)
	if boss.has_method("set"):
		boss.set("drop_count", 3)
	if boss.has_signal("defeated") and not boss.defeated.is_connected(_on_enemy_defeated):
		boss.defeated.connect(_on_enemy_defeated)
	boss_spawned = true
	preload("res://Scripts/Audio/AudioCue.gd").play_sfx(&"boss_alert", -2.0)
	spawned_count += 1

func has_active_boss() -> bool:
	for boss in get_tree().get_nodes_in_group("map_mechanism_bosses"):
		if is_instance_valid(boss) and not boss.is_dead and not boss.is_queued_for_deletion():
			return true
	return false

func _pick_enemy_id(preferred_region_id: StringName = &"") -> StringName:
	if preferred_region_id != &"":
		var regional_candidates := _get_region_enemy_candidates(preferred_region_id)
		if not regional_candidates.is_empty():
			return _pick_inventory_weighted_enemy(regional_candidates)
	if not enemy_pool.is_empty():
		var candidates: Array[StringName] = []
		for enemy_id in enemy_pool:
			if _get_enemy_scene_for_id(enemy_id).resource_path != "":
				candidates.append(enemy_id)
		if not candidates.is_empty():
			return _pick_inventory_weighted_enemy(candidates)
		if preferred_region_id != &"":
			match preferred_region_id:
				&"left":
					return &"ranged"
				&"right":
					return &"slammer"
				&"near":
					return &"chaser"
	if current_wave_index >= 0 and rng.randf() < 0.14:
		return &"bullet_fan"
	if current_wave_index >= 0 and rng.randf() < 0.2:
		return &"ranged"
	if current_wave_index >= 0 and rng.randf() < 0.22:
		return &"slammer"
	if current_wave_index >= 0 and rng.randf() < 0.35:
		return &"sprinter"
	match preferred_region_id:
		&"left":
			return &"ranged"
		&"right":
			return &"slammer"
		&"near":
			return &"chaser"
		_:
			return &"chaser"

func _get_region_needing_enemy() -> StringName:
	var maintained_regions: Array[StringName] = [&"near", &"left", &"right"]
	var underfilled: Array[StringName] = []
	for region_id in maintained_regions:
		if _get_active_enemy_count_for_region(region_id) < maintained_enemies_per_region:
			underfilled.append(region_id)
	if not underfilled.is_empty():
		return _pick_inventory_weighted_region(underfilled)
	return _pick_inventory_weighted_region(maintained_regions)

func _get_region_enemy_candidates(region_id: StringName) -> Array[StringName]:
	# Ordinary enemy composition belongs to the map regions, not the selected
	# day's customer group. Order groups can vary customers without changing
	# which regular food sources are available to fight.
	var candidates: Array[StringName] = []
	match region_id:
		&"near": candidates = [&"chaser", &"sprinter"]
		&"left": candidates = [&"ranged", &"sniper", &"orbiter"]
		&"right": candidates = [&"slammer", &"bruiser", &"bullet_fan", &"splitter"]
	candidates = candidates.filter(func(id: StringName) -> bool: return not _get_enemy_scene_for_id(id).resource_path.is_empty())
	return candidates

func _pick_inventory_weighted_region(regions: Array[StringName]) -> StringName:
	if regions.size() <= 1:
		return regions[0] if not regions.is_empty() else &"near"
	var weights: Array[float] = []
	var total := 0.0
	for region_id in regions:
		var candidates := _get_region_enemy_candidates(region_id)
		var region_weight := 1.0
		if not candidates.is_empty():
			# Scarce ingredients should affect region allocation strongly enough
			# to avoid being crowded out by other regions' stocked drops.
			for enemy_id in candidates:
				region_weight = maxf(region_weight, _get_inventory_weighted_enemy_weight(enemy_id))
		weights.append(region_weight)
		total += region_weight
	var roll := rng.randf() * total
	for index in regions.size():
		roll -= weights[index]
		if roll <= 0.0:
			return regions[index]
	return regions.back()

func _pick_inventory_weighted_enemy(candidates: Array[StringName]) -> StringName:
	if candidates.size() <= 1:
		return candidates[0] if not candidates.is_empty() else &"chaser"
	var least_recent_candidates: Array[StringName] = []
	var greatest_drought := -1
	for enemy_id in candidates:
		var drought := int(enemy_spawn_drought.get(enemy_id, 0))
		if drought > greatest_drought:
			greatest_drought = drought
			least_recent_candidates.clear()
			least_recent_candidates.append(enemy_id)
		elif drought == greatest_drought:
			least_recent_candidates.append(enemy_id)
	# A variant left out for three successful regional spawns bypasses random
	# weighting once. This prevents a long random drought from blocking recipes.
	if greatest_drought >= 3:
		return least_recent_candidates[rng.randi_range(0, least_recent_candidates.size() - 1)]
	var weights: Array[float] = []
	var total := 0.0
	for enemy_id in candidates:
		var weight := _get_inventory_weighted_enemy_weight(enemy_id)
		weights.append(weight)
		total += weight
	var roll := rng.randf() * total
	for index in candidates.size():
		roll -= weights[index]
		if roll <= 0.0:
			return candidates[index]
	return candidates.back()

func _register_enemy_spawn(enemy_id: StringName, region_id: StringName) -> void:
	for candidate in _get_region_enemy_candidates(region_id):
		enemy_spawn_drought[candidate] = 0 if candidate == enemy_id else int(enemy_spawn_drought.get(candidate, 0)) + 1

func _get_inventory_weighted_enemy_weight(enemy_id: StringName) -> float:
	var item_id := IngredientSourceDefs.get_enemy_drop_item(enemy_id)
	if item_id == &"" or item_id not in _get_unlocked_recipe_battle_ingredients():
		return 1.0
	var storage := level_refs.get_storage_manager() if level_refs != null else null
	if not is_instance_valid(storage) or not storage.has_method("get_stock"):
		return 1.0
	var own_stock := int(storage.get_stock(item_id))
	var scarcity_bonus := 0.0
	var compared_items: Array[StringName] = []
	for region_id in [&"near", &"left", &"right"]:
		for other_item in IngredientSourceDefs.get_enemy_drop_items(region_id):
			if other_item != item_id and other_item in _get_unlocked_recipe_battle_ingredients() and other_item not in compared_items:
				compared_items.append(other_item)
	for other_item in compared_items:
		var stock_gap := int(storage.get_stock(other_item)) - own_stock
		if stock_gap >= 10:
			# A ten-item deficit doubles the weight. Larger gaps increase it
			# gradually, capped so scarce loot does not monopolize every spawn.
			scarcity_bonus = maxf(scarcity_bonus, minf(float(stock_gap) / 10.0, 4.0))
	return 1.0 + scarcity_bonus

func _get_unlocked_recipe_battle_ingredients() -> Array[StringName]:
	if not unlocked_recipe_ingredients_cached:
		_refresh_unlocked_recipe_battle_ingredients()
	return unlocked_recipe_battle_ingredients

func _refresh_unlocked_recipe_battle_ingredients() -> void:
	unlocked_recipe_battle_ingredients.clear()
	var flow: Node = level_refs.get_level_flow_controller() if level_refs != null else null
	var progression: Variant = flow.get("progression_state") if is_instance_valid(flow) else null
	if progression == null or not progression.has_method("get_unlocked_dish_ids"):
		unlocked_recipe_ingredients_cached = true
		return
	for dish_id: StringName in progression.get_unlocked_dish_ids():
		if ItemDefinitions.is_boss_dish(dish_id):
			continue
		for entry: Dictionary in ItemDefinitions.get_display_recipe_for_dish(dish_id):
			var item_id := StringName(entry.get("item_id", &""))
			if ItemDefinitions.is_barrel_drink(item_id):
				item_id = ItemDefinitions.get_barrel_input_item_id(item_id)
			if ItemDefinitions.is_ingredient(item_id) and not ItemDefinitions.is_boss_ingredient(item_id) and IngredientSourceDefs.get_sources_for_item(item_id).any(func(source: Dictionary) -> bool: return "战斗" in Array(source.get("methods", []))) and item_id not in unlocked_recipe_battle_ingredients:
				unlocked_recipe_battle_ingredients.append(item_id)
	unlocked_recipe_ingredients_cached = true

func _get_active_enemy_count_for_region(region_id: StringName) -> int:
	var count := 0
	for enemy in get_tree().get_nodes_in_group("battle_spawned_enemies"):
		if not is_instance_valid(enemy) or not enemy is Node2D:
			continue
		var enemy_region := StringName(enemy.get_meta("spawn_region", &""))
		if enemy_region == region_id:
			count += 1
	return count

func _pick_spawn_point_for_region(region_id: StringName, _enemy_id: StringName = &"") -> Vector2:
	var bounds := _get_bounds_for_region(region_id)
	var safe := bounds.grow(-84.0)
	var candidates: Array[Vector2] = []
	for index in range(32):
		var side := index % 4
		var t := rng.randf_range(.1, .9)
		var point := safe.position + Vector2(safe.size.x * t, 0)
		match side:
			1: point = safe.position + Vector2(safe.size.x, safe.size.y * t)
			2: point = safe.position + Vector2(safe.size.x * t, safe.size.y)
			3: point = safe.position + Vector2(0, safe.size.y * t)
		if _spawn_is_safe(point):
			candidates.append(point)
	if candidates.is_empty():
		return Vector2.INF
	return candidates[rng.randi_range(0, candidates.size() - 1)]

func _spawn_is_safe(point: Vector2) -> bool:
	if prototype_map != null and not prototype_map.is_point_in_battle_zone(point, Vector2(44, 44)):
		return false
	if prototype_map != null and prototype_map.is_environment_blocked(point, Vector2(44, 44)):
		return false
	for player_node: Node2D in get_tree().get_nodes_in_group("player"):
		if player_node.global_position.distance_to(point) < RESPAWN_SAFE_RADIUS:
			return false
	for defeat: Dictionary in recent_defeats:
		if Vector2(defeat.position).distance_to(point) < RESPAWN_SAFE_RADIUS:
			return false
	return true

func _play_spawn_reveal(enemy: Node2D) -> void:
	var dust := preload("res://Scripts/Battle/SpawnDust.gd").new()
	get_parent().add_child(dust)
	dust.global_position = enemy.global_position
	var sprite := enemy.get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null:
		var start_scale := sprite.scale
		sprite.scale = Vector2(start_scale.x * .6, start_scale.y * .2)
		enemy.create_tween().tween_property(sprite, "scale", start_scale, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _get_home_region_for_enemy(enemy_id: StringName) -> StringName:
	return IngredientSourceDefs.get_enemy_home_region(enemy_id)

func _get_bounds_for_region(region_id: StringName) -> Rect2:
	if prototype_map != null and prototype_map.has_method("get_region_bounds"):
		var region_bounds: Variant = prototype_map.get_region_bounds(region_id)
		if region_bounds is Rect2 and region_bounds.size.x > 0.0 and region_bounds.size.y > 0.0:
			return region_bounds
	return battle_bounds

func _get_enemy_scene_for_id(enemy_id: StringName) -> PackedScene:
	match enemy_id:
		&"chaser":
			return CHICKEN_ENEMY_SCENE
		&"sprinter":
			return PIG_ENEMY_SCENE
		&"slammer":
			return SLAM_ENEMY_SCENE
		&"ranged":
			return RANGED_ENEMY_SCENE
		&"bullet_fan":
			return BULLET_HELL_ENEMY_SCENE
		&"bruiser":
			return BRUISER_ENEMY_SCENE
		&"sniper":
			return SNIPER_ENEMY_SCENE
		&"orbiter":
			return ORBITER_ENEMY_SCENE
		&"splitter":
			return SPLITTER_ENEMY_SCENE
		_:
			return PackedScene.new()

func _pick_drop_item_id() -> StringName:
	if allowed_drop_items.is_empty():
		return ItemDefinitions.MEAT_RED_ID
	if not allowed_non_meat_drops.is_empty() and rng.randf() < non_meat_drop_chance:
		return allowed_non_meat_drops[rng.randi_range(0, allowed_non_meat_drops.size() - 1)]
	if not allowed_meats.is_empty():
		return allowed_meats[rng.randi_range(0, allowed_meats.size() - 1)]
	return allowed_drop_items[rng.randi_range(0, allowed_drop_items.size() - 1)]

func _get_drop_item_for_enemy(enemy_id: StringName) -> StringName:
	var defined_drop := IngredientSourceDefs.get_enemy_drop_item(enemy_id)
	return defined_drop if defined_drop != &"" else _pick_drop_item_id()

func _get_boss_drop_item(mechanism_id: StringName) -> StringName:
	match mechanism_id:
		MapMechanismDefs.QUICKSAND:
			return ItemDefinitions.SANDWORM_CORE_ID
		MapMechanismDefs.SCARAB:
			return ItemDefinitions.SCORPION_CLAW_ID
		MapMechanismDefs.SANDSTORM:
			return ItemDefinitions.VULTURE_FEATHERHEART_ID
		&"monitor":
			return ItemDefinitions.MONITOR_TENDERLOIN_ID
		_:
			return ItemDefinitions.MEAT_RED_ID

func _is_meat_item(item_id: StringName) -> bool:
	return item_id in [
		ItemDefinitions.MEAT_RED_ID,
		ItemDefinitions.MEAT_WHITE_ID,
		ItemDefinitions.SHRIMP_ID,
		ItemDefinitions.CAMEL_MEAT_ID
	]

func _on_enemy_defeated(enemy: Node2D, drop_item_id: StringName, drop_count: int, defeat_position: Vector2) -> void:
	recent_defeats.append({"position": defeat_position, "remaining": RESPAWN_SAFE_SECONDS})
	var reward_magic := 1
	if enemy != null and (enemy.is_in_group("map_mechanism_bosses") or enemy.is_in_group("bosses")):
		reward_magic = 3
	for actor: Node in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(actor) and actor.has_method("add_magic"):
			actor.add_magic(reward_magic)
	var spawn_region := StringName(enemy.get_meta("spawn_region", &"")) if enemy != null else &""
	if not enemy.is_in_group("map_mechanism_bosses") and not enemy.is_in_group("bosses"):
		var xp_reward := int(REGION_DEFEAT_EXPERIENCE.get(spawn_region, 0))
		var flow: Node = level_refs.get_level_flow_controller() if level_refs != null else null
		var progression: Variant = flow.get("progression_state") if is_instance_valid(flow) else null
		if xp_reward > 0 and progression != null and progression.has_method("add_xp"):
			progression.add_xp(xp_reward)
	if enemy.is_in_group("map_mechanism_bosses"):
		boss_defeated.emit(enemy.boss_kind)
	var blessing_runtime := _get_blessing_runtime()
	var blessed_drop_count: int = int(blessing_runtime.on_unit_killed(enemy, drop_count)) if blessing_runtime != null else drop_count
	if drop_item_id == &"" or blessed_drop_count <= 0:
		return
	var attract_range_multiplier: float = float(blessing_runtime.get_drop_attract_range_multiplier(defeat_position)) if blessing_runtime != null else 1.0
	var actual_drop_count := ItemDefinitions.get_battle_drop_quantity(drop_item_id, blessed_drop_count)
	if ItemDefinitions.is_boss_ingredient(drop_item_id):
		_spawn_boss_ingredient_drops(drop_item_id, actual_drop_count, defeat_position)
		return
	var flow: Node = level_refs.get_level_flow_controller() if level_refs != null else null
	actual_drop_count += int(REGION_BATTLE_DROP_BONUS.get(spawn_region, 0))
	var drop_multiplier: float = float(flow.get_run_modifier_multiplier(&"ordinary_drop")) if flow != null else 1.0
	actual_drop_count = _ordinary_drop_count(actual_drop_count, drop_multiplier)
	for _i in range(actual_drop_count):
		var drop: Area2D = BATTLE_DROP_SCENE.instantiate()
		var runtime_root: Node = level_refs.get_runtime_root() if level_refs != null else get_parent()
		if runtime_root == null:
			return
		runtime_root.add_child(drop)
		drop.global_position = defeat_position
		var angle: float = rng.randf_range(0.0, TAU)
		var speed: float = rng.randf_range(drop_speed_min, drop_speed_max)
		var burst_velocity := Vector2.RIGHT.rotated(angle) * speed
		if drop.has_method("setup_drop"):
			var drop_bounds := battle_bounds
			if enemy != null and enemy.has_method("get_movement_bounds"):
				var enemy_bounds: Variant = enemy.get_movement_bounds()
				if enemy_bounds is Rect2:
					drop_bounds = enemy_bounds
			drop.setup_drop(drop_item_id, burst_velocity, drop_bounds, attract_range_multiplier)

func _ordinary_drop_count(base_count: int, multiplier: float) -> int:
	# Fractional bonuses roll once per original portion. Fixed base drops stay
	# intact; e.g. +40% means each portion has a 40% chance to add one more.
	var extra: float = maxf(multiplier - 1.0, 0.0)
	var result: int = base_count * (1 + floori(extra))
	var chance: float = extra - floorf(extra)
	if chance > 0.0:
		for index in range(base_count):
			if rng.randf() < chance:
				result += 1
	return result

func _spawn_boss_ingredient_drops(item_id: StringName, count: int, origin: Vector2) -> void:
	var runtime_root: Node = level_refs.get_runtime_root() if level_refs != null else get_parent()
	if runtime_root == null:
		return
	var drop_bounds := battle_bounds
	var items: Array[StringName] = []
	for index in range(maxi(count, 0)): items.append(item_id)
	DropSpawnPlacement.spawn_batch(runtime_root, items, origin, drop_bounds)

func _get_blessing_runtime() -> RefCounted:
	var player := get_tree().get_first_node_in_group("player")
	return player.get_blessing_controller() if player != null and player.has_method("get_blessing_controller") else null

func _get_active_enemy_count() -> int:
	var count: int = 0
	for enemy in get_tree().get_nodes_in_group("battle_spawned_enemies"):
		if is_instance_valid(enemy):
			count += 1
	return count

func _clear_spawned_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("battle_spawned_enemies"):
		if is_instance_valid(enemy):
			enemy.queue_free()

func _clear_battle_drops() -> void:
	for drop in get_tree().get_nodes_in_group("battle_drops"):
		if is_instance_valid(drop):
			drop.queue_free()
