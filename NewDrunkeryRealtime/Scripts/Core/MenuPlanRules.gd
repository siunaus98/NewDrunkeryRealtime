extends RefCounted

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const CATEGORIES: Array[StringName] = [&"drink", &"small_plate", &"main_dish", &"dessert"]
const CAPACITIES := {&"drink": 3, &"small_plate": 2, &"main_dish": 2, &"dessert": 1}
const NAMES := {&"drink": "酒水", &"small_plate": "小菜", &"main_dish": "主菜", &"dessert": "甜品"}
const INITIAL: Array[StringName] = [Items.DRINK_OASIS_WINE_ID, Items.DRINK_GOLD_ALE_ID, Items.DRINK_QINGMEI_WINE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_SAND_POTATO_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_RED_DOUBLE_ROAST_ID]

static func all_recipes_playtest_enabled() -> bool:
	return bool(ProjectSettings.get_setting("playtest/unlock_all_menu_recipes", false))

static func is_first_day_fixed(day_index: int) -> bool:
	return day_index == 0 and not all_recipes_playtest_enabled()

# Day indices are zero-based. High dishes can replace medium dishes.
static func requirements(day_index: int) -> Dictionary:
	var mixed: int = [0, 0, 2, 3, 3, 3, 4][clampi(day_index, 0, 6)]
	var high: int = [0, 0, 0, 0, 1, 2, 2][clampi(day_index, 0, 6)]
	return {"mixed": mixed, "high": high}

static func category_ids(ids: Array, category: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for value in ids:
		var id := StringName(value)
		if Items.get_item_category(id) == category: result.append(id)
	return result

static func normalize(ids: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for category in CATEGORIES:
		for id in category_ids(ids, category):
			if Items.is_dish(id) and not Items.is_boss_dish(id) and id not in result:
				result.append(id)
	return result

static func inspect(ids: Array, unlocked: Array, day_index: int) -> Dictionary:
	var errors: Array[String] = []
	var counts := {}
	var medium := 0
	var high := 0
	var seen := {}
	for value in ids:
		var id := StringName(value)
		if seen.has(id): errors.append("菜品不能重复")
		seen[id] = true
		if id not in unlocked or not Items.is_dish(id) or Items.is_boss_dish(id): errors.append("只能选择本局已解锁菜谱")
		var category := Items.get_item_category(id)
		counts[category] = int(counts.get(category, 0)) + 1
		if category != &"dessert":
			var tier := Items.get_dish_difficulty(id)
			if tier == 2: medium += 1
			if tier >= 3: high += 1
	for category in CATEGORIES:
		var count := int(counts.get(category, 0))
		var capacity := int(CAPACITIES[category])
		if count > capacity or (category != &"dessert" and count != capacity):
			errors.append("%s需%d道" % [NAMES[category], capacity] if category != &"dessert" else "甜品最多一道")
	if is_first_day_fixed(day_index) and normalize(ids) != INITIAL: errors.append("第一日菜单固定")
	var needed := requirements(day_index)
	var tier_valid: bool = medium + high >= int(needed.mixed) and high >= int(needed.high)
	return {"composition_valid": errors.is_empty(), "valid": errors.is_empty() and tier_valid, "errors": errors, "counts": counts, "medium": medium, "high": high, "mixed": medium + high, "required": needed, "tier_valid": tier_valid}

static func collect_raw_ingredients(ids: Array, include_dessert: bool = false) -> Array[StringName]:
	var dishes: Array[StringName] = []
	for value in ids:
		var id := StringName(value)
		if Items.is_boss_dish(id) or (not include_dessert and Items.is_dessert(id)): continue
		dishes.append(id)
	var result := preload("res://Scripts/Core/MenuRequirementsQuery.gd").collect_ingredient_ids(dishes)
	result = result.filter(func(id: StringName) -> bool: return not Items.is_boss_ingredient(id))
	result.sort()
	return result

static func flavor(ids: Array) -> Dictionary:
	var raw := collect_raw_ingredients(ids)
	var variety := 0
	if raw.size() >= 7: variety = [4, 8, 13, 18, 24, 30][mini(raw.size() - 7, 5)]
	var tier_bonus := 0
	for value in ids:
		var id := StringName(value)
		if Items.is_dessert(id) or Items.is_boss_dish(id): continue
		var tier := Items.get_dish_difficulty(id)
		tier_bonus += 2 if tier == 2 else (3 if tier >= 3 else 0)
	return {"raw_ids": raw, "variety_percent": variety, "tier_percent": tier_bonus, "total_percent": variety + tier_bonus}

## Future metaprogression handoff; no payout formula is defined yet.
static func final_challenge_record(ids: Array) -> Dictionary:
	var menu := normalize(ids)
	var bonus := flavor(menu)
	var medium := 0
	var high := 0
	for id in menu:
		if Items.is_dessert(id): continue
		var tier := Items.get_dish_difficulty(id)
		if tier == 2: medium += 1
		elif tier >= 3: high += 1
	return {"version": 1, "menu_ids": menu, "raw_ingredient_count": bonus.raw_ids.size(), "medium_count": medium, "high_count": high, "variety_percent": bonus.variety_percent, "tier_percent": bonus.tier_percent, "flavor_percent": bonus.total_percent}
