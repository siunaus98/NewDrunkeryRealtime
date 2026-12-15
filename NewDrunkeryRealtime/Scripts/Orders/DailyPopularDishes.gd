extends RefCounted

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const WEIGHT_MULTIPLIER := 4.0

static func preview(menu: Array, day: int, run_seed: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var categories: Array[StringName] = [&"drink", &"small_plate", &"main_dish"]
	# Stable ranks for a day: reopening/reordering a menu is never a reroll.
	categories.sort_custom(func(a: StringName, b: StringName) -> bool:
		return hash("popular_category:%d:%d:%s" % [run_seed, day, a]) < hash("popular_category:%d:%d:%s" % [run_seed, day, b]))
	var level_weights := Groups.get_day_order_level_weights(day)
	var count := 2 if day < 2 else 3
	for category: StringName in categories:
		var best: StringName = &""
		var best_score := INF
		for value in menu:
			var id := StringName(value)
			if not Items.is_dish(id) or Items.is_boss_dish(id) or Items.get_item_category(id) != category: continue
			var level := clampi(Items.get_dish_difficulty(id) - 1, 0, 2)
			var weight := maxf(float(level_weights[level]), 0.01)
			var score := float(posmod(hash("popular:%d:%d:%s" % [run_seed, day, id]), 1000000) + 1) / weight
			if score < best_score:
				best_score = score
				best = id
		if best != &"": result.append(best)
		if result.size() == count: break
	return result
