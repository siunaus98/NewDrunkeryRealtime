extends RefCounted

const CAPACITY: float = 400.0
const PASSIVE_PER_SECOND: float = 0.5
const PROCESS_REWARDED: String = "process_energy_rewarded"
const REWARDS: Dictionary = {
	&"light_hit": 1, &"heavy_hit": 4, &"kill": 10,
	&"forage": 6, &"process": 5, &"assemble": 8,
	&"serve": 10, &"order": 3, &"wash": 3, &"barrel": 2
}

static func reward_for(event: StringName, quality: Dictionary = {}) -> float:
	var base: float = float(REWARDS.get(event, 0))
	if quality.is_empty():
		return base
	var Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
	if event == &"serve":
		var dish := StringName(quality.get("dish_item_id", &""))
		if Items.is_barrel_drink(dish):
			return 5.0
		var portions := 0
		for entry: Dictionary in Items.get_recipe_for_dish(dish):
			portions += maxi(int(entry.get("count", 1)), 1)
		var tier := Items.get_dish_difficulty(dish)
		return clampf(8 + portions * 3 + maxi(tier - 1, 0) * 4, 11, 36)
	if event == &"forage":
		var stage: int = preload("res://Scripts/Core/IngredientSourceDefs.gd").get_ingredient_stage(StringName(quality.get("item_id", &"")))
		return base + clampi(stage - 1, 0, 2) * 3 + mini(maxi(int(quality.get("yield_amount", 1)) - 1, 0), 3)
	if event == &"kill":
		var type := StringName(quality.get("enemy_type", &""))
		if String(type).ends_with("boss"):
			return 55
		return float({&"chaser": 8, &"sprinter": 10, &"ranged": 16, &"sniper": 20, &"slammer": 24, &"bruiser": 30, &"bullet_fan": 20, &"orbiter": 26, &"splitter": 22}.get(type, 10))
	return base

static func award(player: Node, event: StringName, quality: Dictionary = {}) -> void:
	if is_instance_valid(player) and player.has_method("award_ultimate_energy"):
		player.award_ultimate_energy(event, quality)

static func claim_processing(player: Node, payload: Dictionary) -> void:
	if bool(payload.get(PROCESS_REWARDED, false)):
		return
	payload[PROCESS_REWARDED] = true
	award(player, &"process")

static func award_team(tree: SceneTree, event: StringName, quality: Dictionary = {}) -> void:
	for player: Node in tree.get_nodes_in_group("player"):
		award(player, event, quality)
