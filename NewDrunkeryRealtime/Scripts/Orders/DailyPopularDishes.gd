extends RefCounted

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
static func preview(menu: Array, day: int, run_seed: int) -> Array[StringName]:
	var candidates: Array[StringName] = []
	for value in menu:
		var id := StringName(value)
		if Items.is_dish(id) and not Items.is_boss_dish(id) and not Items.is_dessert(id) and id not in candidates:
			candidates.append(id)
	candidates.sort_custom(func(a: StringName, b: StringName) -> bool:
		return hash("popular:%d:%d:%s" % [run_seed, day, a]) < hash("popular:%d:%d:%s" % [run_seed, day, b]))
	var tiers: Array = [1, 1] if day < 2 else ([1, 2] if day < 4 else ([2, 2] if day < 6 else [2, 3]))
	var result: Array[StringName] = []
	for tier: int in tiers:
		var preference: Array[int] = [tier]
		for higher in range(tier + 1, 4): preference.append(higher)
		for lower in range(tier - 1, 0, -1): preference.append(lower)
		var selected := false
		for wanted: int in preference:
			for id: StringName in candidates:
				if id not in result and Items.get_dish_difficulty(id) == wanted:
					result.append(id)
					selected = true
					break
			if selected: break
	return result
