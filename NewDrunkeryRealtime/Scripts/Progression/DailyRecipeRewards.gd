extends RefCounted

## Keys are completed business days (one-based); recipes are used next day.
## Each entry is [category, difficulty, quantity]. These are grants, not offers.
const SCHEDULE := {
	1: [[&"small_plate", 1, 1], [&"main_dish", 1, 2]],
	2: [[&"drink", 2, 1], [&"small_plate", 2, 1], [&"main_dish", 2, 1]],
	3: [[&"drink", 2, 1], [&"small_plate", 2, 1], [&"dessert", 2, 1]],
	4: [[&"main_dish", 2, 1], [&"drink", 3, 1], [&"main_dish", 3, 1]],
	5: [[&"main_dish", 2, 1], [&"small_plate", 3, 1], [&"dessert", 3, 1]],
	6: [[&"drink", 3, 1], [&"small_plate", 3, 1], [&"main_dish", 3, 1]]
}
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Sources = preload("res://Scripts/Core/IngredientSourceDefs.gd")

static func select_recipes(completed_day: int, unlocked: Array[StringName], run_seed: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("daily_recipes:%d:%d" % [run_seed, completed_day])
	for requirement: Array in SCHEDULE.get(completed_day, []):
		var candidates: Array[StringName] = []
		for id: StringName in Items.get_all_dish_ids():
			if id in unlocked or id in result or Items.is_boss_dish(id): continue
			if Items.get_item_category(id) != requirement[0] or Items.get_dish_difficulty(id) != requirement[1]: continue
			if not Sources.is_menu_recipe_available(id, completed_day): continue
			candidates.append(id)
		# Stable ordering keeps rewards independent of catalog iteration order.
		candidates.sort()
		for index in range(mini(int(requirement[2]), candidates.size())):
			var chosen := rng.randi_range(0, candidates.size() - 1)
			result.append(candidates[chosen])
			candidates.remove_at(chosen)
	return result
