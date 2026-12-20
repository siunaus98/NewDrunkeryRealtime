extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Sources = preload("res://Scripts/Core/IngredientSourceDefs.gd")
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
	var counts := {}
	var alcoholic := {}
	var high_single: Array[StringName] = []
	var high_double: Array[StringName] = []
	for id: StringName in Items.get_all_dish_ids():
		var recipe: Array = Items.get_recipe_for_dish(id)
		if recipe.any(func(entry: Dictionary) -> bool: return Items.is_boss_ingredient(entry.item_id)): continue
		var category: StringName = Items.get_item_category(id)
		var level: int = Items.get_dish_difficulty(id)
		if level <= 2:
			check(Sources.get_dish_stage(id) <= level, "Beginner dishes use central ingredients only; medium dishes exclude eastern ingredients: " + String(id))
		var key := "%s:%d" % [category, level]
		counts[key] = int(counts.get(key, 0)) + 1
		var drink_count := 0
		var total := 0
		var kinds := {}
		for entry: Dictionary in recipe:
			total += int(entry.count)
			kinds[entry.item_id] = true
			if Items.is_barrel_drink(entry.item_id): drink_count += int(entry.count)
		if drink_count > 0: alcoholic[key] = int(alcoholic.get(key, 0)) + 1
		if category == &"drink" and level >= 2:
			check(total == level and kinds.size() == level, "Assembled drink uses exactly two/three different inputs: " + String(id))
			check(drink_count == 1 if level == 2 else drink_count in [1, 2], "Drink has required wine/non-wine composition: " + String(id))
			if level == 3:
				(high_double if drink_count == 2 else high_single).append(id)
		if category == &"dessert": check(level in [2, 3] and total == level + 1 and drink_count >= 1, "Desserts follow three/four-input tiers and always contain wine: " + String(id))
	var expected := {"drink:1": 3, "drink:2": 4, "drink:3": 3, "small_plate:1": 4, "small_plate:2": 4, "small_plate:3": 4, "main_dish:1": 5, "main_dish:2": 5, "main_dish:3": 4, "dessert:2": 3, "dessert:3": 2}
	check(counts == expected, "Catalog counts match agreed category/tier distribution: " + str(counts))
	for key: String in {"small_plate:2": 2, "small_plate:3": 2, "main_dish:1": 1, "main_dish:2": 2, "main_dish:3": 2}:
		var wanted: int = {"small_plate:2": 2, "small_plate:3": 2, "main_dish:1": 1, "main_dish:2": 2, "main_dish:3": 2}[key]
		check(int(alcoholic.get(key, 0)) == wanted, "Required count of wine-containing dishes: " + key)
	check(not high_single.is_empty() and not high_double.is_empty(), "Both one-wine and two-wine advanced drinks are available")
	for two: StringName in high_double:
		for one: StringName in high_single:
			check(Items.get_dish_gold_reward(two) > Items.get_dish_gold_reward(one) and Items.get_dish_xp_reward(two) > Items.get_dish_xp_reward(one), "Every double-wine advanced drink pays more gold and XP than single-wine: " + String(two))
	check(not Items.is_dish(Items.DISH_FOWL_SAND_ROLL_ID) and not Items.is_dish(Items.DISH_DRYFROST_MEAT_WRAP_ID), "Removed redundant main dishes are no longer dishes or menu candidates")
	check(Items.get_all_dish_ids().size() == 45 and Items.ITEM_CATEGORIES.size() == 45, "Every listed dish has exactly one category; retired recipes cannot leak into the codex")
	for id: StringName in Items.get_all_dish_ids():
		check(Items.get_item_texture(id) != null and not Items.get_item_description(id).is_empty(), "Every current dish has art and a description: " + String(id))
		if not Items.is_drink(id): check(Items.PLATED_DISH_TEXTURES.has(id), "Every plated food has a plated sprite: " + String(id))
	var codex = preload("res://Scripts/UI/CodexCatalog.gd")
	check(codex.get_dish_entries().size() == 45, "Codex enumerates only current dishes including the new appetizer")
	var progression = preload("res://Scripts/Core/RunProgressionState.gd").new()
	progression.reset(50)
	var snapshot: Dictionary = progression.get_snapshot()
	snapshot.menu_non_drink_ids = [Items.DISH_FOWL_SAND_ROLL_ID, Items.DISH_DRYFROST_MEAT_WRAP_ID]
	progression.apply_snapshot(snapshot)
	check(not progression.has_menu_dish(Items.DISH_FOWL_SAND_ROLL_ID) and not progression.has_menu_dish(Items.DISH_DRYFROST_MEAT_WRAP_ID) and not progression.get_menu_non_drink_ids().is_empty(), "Old snapshots exclude retired dishes and restore valid defaults")
	print("RECIPE CATALOG REVISION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
