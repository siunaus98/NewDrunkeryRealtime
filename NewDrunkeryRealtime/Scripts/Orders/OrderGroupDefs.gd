class_name OrderGroupDefs
extends RefCounted

const TestItemDefs = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const SPECIAL_GUEST_TAKE_DURATION: float = 120.0
const SPECIAL_GUEST_PATIENCE_DURATION: float = 600.0
const BOSS_PATIENCE_BONUS_MAX: float = 0.50
const BOSS_PATIENCE_BONUS_CAP_RATIO: float = 0.80

const CUSTOMER_NAMES := [
	"娜菲", "哈山", "梅伦", "阿姬", "赛特",
	"伊莲", "卡里", "露塔", "帕夏", "奈布",
	"索贝", "塔娅", "阿映", "米娜", "荷鲁"
]

static func create_advanced_dish_playtest_group() -> Dictionary:
	# A sampled set kept stable across restarts so cooking issues are repeatable.
	var dishes: Array[StringName] = [TestItemDefs.DISH_ROYAL_ROAST_PLATE_ID, TestItemDefs.DISH_CAMEL_DOUBLE_ROAST_ID, TestItemDefs.DISH_STONEFLOWER_HONEY_FEAST_ID]
	var waves: Array = []
	for index in dishes.size():
		var order := _order("TEST-%02d" % (index + 1), index + 1, dishes[index], 0.0)
		order["order_take_patience_duration"] = 5.0
		order["patience_duration"] = 120.0
		waves.append(_wave(index + 1, [order]))
	var group := _group(&"advanced_dish_playtest", 0, "高级料理试玩", "依次测试王庭烤拼、驼肉双烧、砂冠花蜜宴，每波一位客人。", [], [], [&"chaser", &"sprinter"], 4.0, waves)
	group["menu_dish_ids"] = dishes
	group["service_duration"] = 2400.0
	group["allowed_meats"] = _collect_recipe_items_by_kind(dishes, true)
	group["allowed_veggies"] = _collect_recipe_items_by_kind(dishes, false)
	return group

static func create_boss_completion_playtest_group(mechanism_id: StringName) -> Dictionary:
	var special_orders := get_boss_special_orders(mechanism_id)
	var dishes: Array[StringName] = []
	for order_data in special_orders:
		dishes.append(StringName(order_data.get("dish_item_id", &"")))
	var group := _group(
		&"boss_completion_playtest",
		0,
		"Boss 通关试玩",
		"快速击败 Boss，并完成特殊客人的三道料理。",
		_collect_recipe_items_by_kind(dishes, true),
		_collect_recipe_items_by_kind(dishes, false),
		[&"chaser", &"sprinter", &"ranged"],
		2.0,
		[_wave(1, [])]
	)
	group["menu_dish_ids"] = dishes
	group["prepare_duration"] = 6.0
	group["service_duration"] = 20.0
	group["boss_enhanced_map_mechanism_id"] = mechanism_id
	group["boss_health_override"] = 300
	return group

static func create_default_order_groups(day_index: int = -1) -> Array[Dictionary]:
	var groups: Array[Dictionary] = [
		_group(&"d1_cactus_intro", 0, "第一日 料理台入门", "先认识处理台、研磨台和火候台，再把最简单的订单送出去。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.MEAT_WHITE_ID], [TestItemDefs.VEG_LEAF_ID, TestItemDefs.VEG_ROOT_ID], [&"chaser", &"sprinter"], 4.5, [
			_wave(1, [_order("01", 3, TestItemDefs.DISH_RED_ROLL_ID, 44.0), _order("02", 6, TestItemDefs.DRINK_OASIS_WINE_ID, 44.0)]),
			_wave(2, [_order("03", 4, TestItemDefs.DISH_CRISP_PLATE_ID, 42.0), _order("04", 7, TestItemDefs.DISH_GOLDEN_FLATBREAD_ID, 46.0)]),
			_wave(3, [_order("05", 2, TestItemDefs.DISH_RED_ROLL_ID, 44.0), _order("06", 8, TestItemDefs.DISH_CRISP_PLATE_ID, 44.0)])
		]),
		_group(&"d1_oasis_herbs", 0, "第一日 组合台识读", "小菜先走，主菜后走，让玩家知道组合台负责什么。", [TestItemDefs.MEAT_WHITE_ID], [TestItemDefs.MUSHROOM_ID, TestItemDefs.TOFU_ID, TestItemDefs.CABBAGE_ID, TestItemDefs.EGG_ID], [&"chaser", &"ranged"], 4.5, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_DRYFROST_ROLL_ID, 44.0), _order("02", 6, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 44.0)]),
			_wave(2, [_order("03", 3, TestItemDefs.DISH_DRYFROST_ROLL_ID, 46.0), _order("04", 7, TestItemDefs.DISH_QINGMEI_SWEET_BOWL_ID, 42.0)]),
			_wave(3, [_order("05", 1, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 46.0), _order("06", 8, TestItemDefs.DISH_DRYFROST_ROLL_ID, 44.0)])
		]),
		_group(&"d1_sand_potato", 0, "第一日 火候窗口", "把火候台的等待和收手时机先学会。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.VEG_ROOT_ID, TestItemDefs.RICE_ID, TestItemDefs.MUSHROOM_ID], [&"sprinter", &"ranged"], 4.0, [
			_wave(1, [_order("01", 3, TestItemDefs.DISH_GOLDEN_FLATBREAD_ID, 46.0), _order("02", 5, TestItemDefs.DISH_HARE_SKEWER_ID, 46.0)]),
			_wave(2, [_order("03", 2, TestItemDefs.DISH_SAND_POTATO_CUTLET_ID, 42.0), _order("04", 6, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 46.0)]),
			_wave(3, [_order("05", 4, TestItemDefs.DISH_GOLDEN_FLATBREAD_ID, 46.0), _order("06", 8, TestItemDefs.DISH_HARE_SKEWER_ID, 48.0)])
		]),
		_group(&"d1_sunseed_oil", 0, "第一日 研磨与调味", "让玩家开始把碎金子、太阳籽和香草联想到研磨台。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.MEAT_WHITE_ID], [TestItemDefs.SUN_SEED_ID, TestItemDefs.RICE_ID, TestItemDefs.VEG_LEAF_ID], [&"chaser", &"slammer"], 4.5, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_SUNSEED_CRISP_ID, 46.0), _order("02", 4, TestItemDefs.DISH_GOLDEN_FOWL_CAKE_ID, 48.0)]),
			_wave(2, [_order("03", 6, TestItemDefs.DISH_FOWL_POT_ID, 48.0), _order("04", 7, TestItemDefs.DISH_SUNRISE_BANQUET_ID, 44.0)]),
			_wave(3, [_order("05", 1, TestItemDefs.DISH_SUNSEED_CRISP_ID, 46.0), _order("06", 8, TestItemDefs.DISH_GOLDEN_FOWL_CAKE_ID, 48.0)])
		]),
		_group(&"d1_market_mix", 0, "第一日 菜单确认", "一眼能看懂当前菜单需要哪些台、哪些食材、哪些成品。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.VEG_LEAF_ID, TestItemDefs.VEG_ROOT_ID, TestItemDefs.COCONUT_ID, TestItemDefs.SUN_SEED_ID, TestItemDefs.CABBAGE_ID], [&"chaser", &"sprinter", &"ranged"], 4.0, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_CRISP_PLATE_ID, 42.0), _order("02", 4, TestItemDefs.DISH_DRYFROST_ROLL_ID, 42.0), _order("03", 6, TestItemDefs.DISH_HARE_SKEWER_ID, 46.0)]),
			_wave(2, [_order("04", 3, TestItemDefs.DISH_GOLDEN_FOWL_CAKE_ID, 48.0), _order("05", 7, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 46.0)]),
			_wave(3, [_order("06", 1, TestItemDefs.DISH_CRISP_PLATE_ID, 44.0), _order("07", 8, TestItemDefs.DISH_HARE_SKEWER_ID, 48.0)])
		]),
		_group(&"d2_spice_heat", 1, "第二日 莳萝热锅", "莳萝和肉类组合变多，炒锅压力开始上升。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.MUSHROOM_ID, TestItemDefs.VEG_LEAF_ID, TestItemDefs.VEG_ROOT_ID], [&"sprinter", &"slammer", &"sniper"], 5.5, [
			_wave(1, [_order("01", 1, TestItemDefs.DISH_HARE_SKEWER_ID, 27.0), _order("02", 5, TestItemDefs.DISH_ROYAL_ROAST_PLATE_ID, 36.0)]),
			_wave(2, [_order("03", 3, TestItemDefs.DISH_SPICED_LAMB_ID, 38.0), _order("04", 8, TestItemDefs.DISH_CAMEL_DOUBLE_ROAST_ID, 44.0)])
		]),
		_group(&"d2_frost_leaf", 1, "第二日 旱霜菜席", "火候台和凉菜穿插，考验半成品识别。", [TestItemDefs.MEAT_WHITE_ID], [TestItemDefs.CABBAGE_ID, TestItemDefs.VEG_LEAF_ID, TestItemDefs.EGG_ID, TestItemDefs.TOFU_ID], [&"chaser", &"bruiser", &"sniper"], 5.0, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_DRYFROST_ROLL_ID, 34.0), _order("02", 6, TestItemDefs.DISH_STONEFLOWER_COLD_PLATE_ID, 42.0)]),
			_wave(2, [_order("03", 4, TestItemDefs.DISH_FOWL_POT_ID, 36.0), _order("04", 8, TestItemDefs.DISH_OASIS_HOTPOT_ID, 46.0)])
		]),
		_group(&"d2_sweet_oasis", 1, "第二日 甜味绿洲", "晴天梅和砂冠花负责甜品与高级组合。", [TestItemDefs.MEAT_WHITE_ID], [TestItemDefs.EGG_ID, TestItemDefs.TOFU_ID, TestItemDefs.RICE_ID, TestItemDefs.CABBAGE_ID], [&"ranged", &"sniper", &"bullet_fan"], 4.8, [
			_wave(1, [_order("01", 1, TestItemDefs.DISH_QINGMEI_SWEET_BOWL_ID, 36.0), _order("02", 4, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 30.0), _order("03", 7, TestItemDefs.DISH_DILL_FOWL_POT_ID, 38.0)]),
			_wave(2, [_order("04", 2, TestItemDefs.DISH_OASIS_HOTPOT_ID, 46.0), _order("05", 8, TestItemDefs.DISH_QINGMEI_SWEET_BOWL_ID, 34.0)])
		]),
		_group(&"d2_grain_line", 1, "第二日 碎金主食", "碎金子与太阳籽成为主食底，烤台占用更明显。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.RICE_ID, TestItemDefs.SUN_SEED_ID, TestItemDefs.COCONUT_ID, TestItemDefs.VEG_ROOT_ID], [&"sprinter", &"slammer", &"bullet_fan"], 4.8, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_SUNSEED_CRISP_ID, 30.0), _order("02", 5, TestItemDefs.DISH_SUNRISE_BANQUET_ID, 42.0)]),
			_wave(2, [_order("03", 1, TestItemDefs.DISH_DILL_FOWL_POT_ID, 38.0), _order("04", 6, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 52.0), _order("05", 8, TestItemDefs.DISH_GOLDEN_FLATBREAD_ID, 30.0)])
		]),
		_group(&"d2_caravan_exam", 1, "第二日 商队考核", "三件和四件菜混排，开始逼迫玩家规划路线。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.MEAT_WHITE_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.VEG_LEAF_ID, TestItemDefs.CABBAGE_ID, TestItemDefs.RICE_ID, TestItemDefs.MUSHROOM_ID], [&"chaser", &"bruiser", &"sniper", &"bullet_fan"], 4.5, [
			_wave(1, [_order("01", 1, TestItemDefs.DISH_ROYAL_ROAST_PLATE_ID, 38.0), _order("02", 5, TestItemDefs.DISH_SUNRISE_BANQUET_ID, 42.0)]),
			_wave(2, [_order("03", 3, TestItemDefs.DISH_CAMEL_DOUBLE_ROAST_ID, 46.0), _order("04", 6, TestItemDefs.DISH_OASIS_HOTPOT_ID, 46.0), _order("05", 8, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 34.0)])
		]),
		_group(&"d3_market_rush", 2, "第三日 烈日快单", "低中难度菜大量穿插，客人耐心更短。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.VEG_LEAF_ID, TestItemDefs.VEG_ROOT_ID, TestItemDefs.RICE_ID, TestItemDefs.EGG_ID, TestItemDefs.CABBAGE_ID], [&"sprinter", &"splitter", &"ranged"], 4.2, [
			_wave(1, [_order("01", 1, TestItemDefs.DISH_RED_ROLL_ID, 22.0), _order("02", 4, TestItemDefs.DISH_CRISP_PLATE_ID, 24.0), _order("03", 7, TestItemDefs.DISH_SUNSEED_CRISP_ID, 25.0)]),
			_wave(2, [_order("04", 3, TestItemDefs.DISH_GOLDEN_FOWL_CAKE_ID, 30.0), _order("05", 6, TestItemDefs.DISH_DILL_FOWL_POT_ID, 34.0), _order("06", 8, TestItemDefs.DISH_DRYFROST_ROLL_ID, 26.0)])
		]),
		_group(&"d3_hot_sand", 2, "第三日 热砂压迫", "砸地和弹幕压迫更多，厨房需要边打边做。", [TestItemDefs.MEAT_WHITE_ID], [TestItemDefs.TOFU_ID, TestItemDefs.CABBAGE_ID, TestItemDefs.VEG_ROOT_ID, TestItemDefs.MUSHROOM_ID, TestItemDefs.COCONUT_ID], [&"slammer", &"bruiser", &"bullet_fan", &"orbiter"], 4.0, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_OASIS_HOTPOT_ID, 44.0), _order("02", 5, TestItemDefs.DISH_SPICED_LAMB_ID, 38.0), _order("03", 8, TestItemDefs.DISH_STONEFLOWER_BAKED_CUP_ID, 26.0)]),
			_wave(2, [_order("04", 1, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 50.0), _order("05", 6, TestItemDefs.DISH_SUNRISE_BANQUET_ID, 42.0)])
		]),
		_group(&"d3_banquet_line", 2, "第三日 王陵长宴", "高收益四件菜为主，单子少但每张都重。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.RICE_ID, TestItemDefs.TOFU_ID, TestItemDefs.VEG_LEAF_ID, TestItemDefs.MUSHROOM_ID, TestItemDefs.COCONUT_ID], [&"bruiser", &"sniper", &"bullet_fan", &"orbiter"], 5.0, [
			_wave(1, [_order("01", 1, TestItemDefs.DISH_CAMEL_DOUBLE_ROAST_ID, 50.0), _order("02", 5, TestItemDefs.DISH_OASIS_HOTPOT_ID, 48.0)]),
			_wave(2, [_order("03", 3, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 50.0), _order("04", 8, TestItemDefs.DISH_WINE_PLATTER_ID, 62.0)])
		]),
		_group(&"d3_full_menu", 2, "第三日 全菜单抽查", "覆盖全部料理台，订单类型跨度最大。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.MEAT_WHITE_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.VEG_LEAF_ID, TestItemDefs.VEG_ROOT_ID, TestItemDefs.CABBAGE_ID, TestItemDefs.RICE_ID, TestItemDefs.EGG_ID, TestItemDefs.TOFU_ID, TestItemDefs.SUN_SEED_ID], [&"chaser", &"sprinter", &"slammer", &"ranged", &"bullet_fan", &"orbiter"], 3.8, [
			_wave(1, [_order("01", 1, TestItemDefs.DISH_QINGMEI_SWEET_BOWL_ID, 28.0), _order("02", 4, TestItemDefs.DISH_ROYAL_ROAST_PLATE_ID, 34.0), _order("03", 8, TestItemDefs.DISH_DRYFROST_ROLL_ID, 33.0)]),
			_wave(2, [_order("04", 2, TestItemDefs.DISH_CAMEL_DOUBLE_ROAST_ID, 42.0), _order("05", 6, TestItemDefs.DISH_OASIS_HOTPOT_ID, 48.0), _order("06", 7, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 50.0)])
		]),
		_group(&"d3_region_finale", 2, "第三日 第一绿洲试炼", "最终 demo 关：五件试炼菜和高压刷怪一起出现。", [TestItemDefs.MEAT_RED_ID, TestItemDefs.MEAT_WHITE_ID, TestItemDefs.SHRIMP_ID], [TestItemDefs.TOFU_ID, TestItemDefs.RICE_ID, TestItemDefs.EGG_ID, TestItemDefs.CABBAGE_ID, TestItemDefs.VEG_ROOT_ID, TestItemDefs.COCONUT_ID, TestItemDefs.SUN_SEED_ID], [&"sprinter", &"bruiser", &"sniper", &"bullet_fan", &"orbiter", &"splitter"], 3.5, [
			_wave(1, [_order("01", 2, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 46.0), _order("02", 5, TestItemDefs.DISH_WINE_PLATTER_ID, 52.0), _order("03", 8, TestItemDefs.DISH_OASIS_HOTPOT_ID, 47.0)]),
			_wave(2, [_order("04", 1, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 64.0), _order("05", 6, TestItemDefs.DISH_CAMEL_DOUBLE_ROAST_ID, 50.0), _order("06", 3, TestItemDefs.DISH_ROYAL_HEAT_PLATE_ID, 60.0)])
		])
	]

	if day_index < 0:
		return groups

	var filtered_groups: Array[Dictionary] = []
	for group in groups:
		if int(group.get("day_index", 0)) == day_index:
			filtered_groups.append(group)
	return filtered_groups

static func build_group_for_menu(group_data: Dictionary, menu_dish_ids: Array[StringName], random_seed: int = -1) -> Dictionary:
	var result := group_data.duplicate(true)
	var clean_menu: Array[StringName] = []
	var orderable_menu: Array[StringName] = []
	for dish_id in menu_dish_ids:
		if TestItemDefs.is_dish(dish_id):
			clean_menu.append(dish_id)
			if not TestItemDefs.is_dessert(dish_id):
				orderable_menu.append(dish_id)
	if orderable_menu.is_empty():
		orderable_menu.append(TestItemDefs.DISH_WHITE_PLATE_ID)
		if TestItemDefs.DISH_WHITE_PLATE_ID not in clean_menu:
			clean_menu.append(TestItemDefs.DISH_WHITE_PLATE_ID)

	var rng := RandomNumberGenerator.new()
	if random_seed < 0:
		rng.randomize()
	else:
		rng.seed = random_seed
	var previous_dish_id: StringName = &""
	var rewritten_waves: Array[Dictionary] = []
	var source_waves: Variant = group_data.get("waves", [])
	if source_waves is Array:
		for wave_data in source_waves:
			if not (wave_data is Dictionary):
				continue
			var rewritten_orders: Array[Dictionary] = []
			var source_orders: Variant = wave_data.get("orders", [])
			if source_orders is Array:
				for source_order in source_orders:
					if not (source_order is Dictionary):
						continue
					var day_index := int(group_data.get("day_index", 0))
					var dishes := _choose_customer_dishes(orderable_menu, day_index, rng, previous_dish_id)
					var source_id := String(source_order.get("order_id", "%02d" % [rewritten_orders.size() + 1]))
					var batch_id := "wave_%d_customer_%s" % [rewritten_waves.size(), source_id]
					var customer_name := ""
					for index in dishes.size():
						var rewritten_order := _order(source_id if dishes.size() == 1 else "%s_%d" % [source_id, index + 1], int(source_order.get("target_slot", 1)), dishes[index], 0.0)
						if index == 0:
							customer_name = String(rewritten_order.customer_name)
						rewritten_order["customer_name"] = customer_name
						rewritten_order["customer_batch_id"] = batch_id
						rewritten_order["elite_customer"] = dishes.size() > 1
						rewritten_order["customer_order_index"] = index
						rewritten_order["customer_order_total"] = dishes.size()
						rewritten_order["day_index"] = day_index
						rewritten_order["patience_duration"] = get_customer_patience(dishes)
						rewritten_orders.append(rewritten_order)
					previous_dish_id = dishes.back()
			rewritten_waves.append(_wave(int(wave_data.get("wave_number", rewritten_waves.size() + 1)), rewritten_orders))

	result["waves"] = rewritten_waves
	result["regular_menu_dish_ids"] = orderable_menu.duplicate()
	result["menu_dish_ids"] = clean_menu.duplicate()
	result["allowed_meats"] = _collect_recipe_items_by_kind(clean_menu, true)
	result["allowed_veggies"] = _collect_recipe_items_by_kind(clean_menu, false)
	return result

static func create_arriving_customer(menu: Array[StringName], day_index: int, slot: int, visit: int, rng: RandomNumberGenerator, previous_dish: StringName = &"", allow_elite: bool = true, popular: Array[StringName] = []) -> Array[Dictionary]:
	var dishes := _choose_customer_dishes(menu, day_index, rng, previous_dish, allow_elite, popular)
	var result: Array[Dictionary] = []
	var customer_name: String = CUSTOMER_NAMES[rng.randi_range(0, CUSTOMER_NAMES.size() - 1)]
	var patience := get_customer_patience(dishes)
	for index in dishes.size():
		var order := _order("VISIT-%d-%d" % [visit, index], slot, dishes[index], 0)
		order.merge({"customer_name": customer_name, "customer_batch_id": "visit_%d" % visit,
			"elite_customer": dishes.size() > 1, "customer_order_index": index,
			"customer_order_total": dishes.size(), "day_index": day_index,
			"patience_duration": patience}, true)
		result.append(order)
	return result

static func get_customer_patience(dishes: Array[StringName]) -> float:
	var total := 0.0
	var longest := 0.0
	for dish in dishes:
		var duration := TestItemDefs.get_dish_patience_duration(dish)
		total += duration
		longest = maxf(longest, duration)
	if dishes.size() <= 1: return total
	# No discount for sequential preparation; reserve service and switching
	# time too. A quick drink must not erase the main course's patience budget.
	return maxf(total * 1.15, longest * (1.8 if dishes.size() == 2 else 2.5))

static func _choose_customer_dishes(menu: Array[StringName], day_index: int, rng: RandomNumberGenerator, previous_dish_id: StringName, allow_elite: bool = true, popular: Array[StringName] = []) -> Array[StringName]:
	if allow_elite and rng.randf() < get_elite_customer_chance(day_index):
		var by_category: Dictionary = {}
		for dish_id in menu:
			var category := TestItemDefs.get_item_category(dish_id)
			if not by_category.has(category):
				by_category[category] = []
			by_category[category].append(dish_id)
		var combinations: Array = []
		if by_category.has(&"drink"):
			if by_category.has(&"small_plate"):
				combinations.append([&"drink", &"small_plate"])
			if by_category.has(&"main_dish"):
				combinations.append([&"drink", &"main_dish"])
			if by_category.has(&"small_plate") and by_category.has(&"main_dish"):
				combinations.append([&"drink", &"small_plate", &"main_dish"])
		if not combinations.is_empty():
			var result: Array[StringName] = []
			for category: StringName in combinations[rng.randi_range(0, combinations.size() - 1)]:
				var candidates: Array[StringName] = []
				candidates.assign(by_category[category])
				result.append(_choose_weighted_dish(candidates, rng, &"", day_index, popular, menu))
			return result
	return [_choose_weighted_dish(menu, rng, previous_dish_id, day_index, popular)]

static func append_boss_special_orders(group_data: Dictionary, mechanism_id: StringName, selected_menu_dishes: Array = []) -> Dictionary:
	var result := group_data.duplicate(true)
	var waves: Variant = result.get("waves", [])
	if not waves is Array or waves.is_empty():
		return result
	var special_orders := get_boss_special_orders(mechanism_id, selected_menu_dishes)
	if special_orders.is_empty():
		return result
	# Keep the guest out of opening waves. The flow adds this separate batch
	# when the service clock ends; ordinary customers keep their own timers.
	result["boss_special_orders"] = special_orders
	result["boss_special_guest"] = true
	result["boss_special_guest_id"] = StringName("%s_guest" % mechanism_id)
	result["boss_selected_menu_dish_ids"] = selected_menu_dishes.duplicate()
	# Special requests need ingredient supplies, but must not enter the ordinary
	# customer's random dish pool or consume permanent menu slots.
	var required_dishes: Array[StringName] = []
	for order: Dictionary in special_orders:
		required_dishes.append(StringName(order.dish_item_id))
	var displayed_menu: Array = result.get("menu_dish_ids", []).duplicate()
	for dish: StringName in required_dishes:
		if dish not in displayed_menu:
			displayed_menu.append(dish)
	result["menu_dish_ids"] = displayed_menu
	for key: String in ["allowed_meats", "allowed_veggies"]:
		var ingredients: Array = result.get(key, []).duplicate()
		for ingredient: StringName in _collect_recipe_items_by_kind(required_dishes, key == "allowed_meats"):
			if ingredient not in ingredients:
				ingredients.append(ingredient)
		result[key] = ingredients
	return result

static func get_boss_menu_dish_ids(mechanism_id: StringName, menu_ids: Array, random_seed: int = 0, unlocked_ids: Array = [], day_index: int = 0) -> Array[StringName]:
	var templates := get_boss_special_orders(mechanism_id)
	var result: Array[StringName] = []
	if templates.is_empty(): return result
	var categories: Array[StringName] = [&"small_plate", &"drink", &"main_dish"]
	var target_tiers: Array[int] = []
	target_tiers.assign([1, 2, 2] if day_index == 3 else [2, 2, 3])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("boss_menu:%d:%s:%d" % [random_seed, mechanism_id, day_index])
	var shuffled_tiers: Array[int] = target_tiers.duplicate()
	for index in range(shuffled_tiers.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var temporary := shuffled_tiers[index]
		shuffled_tiers[index] = shuffled_tiers[swap_index]
		shuffled_tiers[swap_index] = temporary
	var unlocked: Array = unlocked_ids if not unlocked_ids.is_empty() else TestItemDefs.get_all_dish_ids()
	for index in categories.size():
		var category: StringName = categories[index]
		var tier := shuffled_tiers[index]
		var candidates := _boss_menu_candidates(menu_ids, category, tier)
		if candidates.is_empty(): candidates = _boss_menu_candidates(unlocked, category, tier)
		if candidates.is_empty(): candidates = _boss_menu_candidates(TestItemDefs.get_all_dish_ids(), category, tier)
		if candidates.is_empty(): continue
		candidates.sort()
		result.append(candidates[rng.randi_range(0, candidates.size() - 1)])
	return result

static func _boss_menu_candidates(source: Array, category: StringName, tier: int) -> Array[StringName]:
	var result: Array[StringName] = []
	for value in source:
		var id := StringName(value)
		if TestItemDefs.is_dish(id) and not TestItemDefs.is_boss_dish(id) and TestItemDefs.get_item_category(id) == category and TestItemDefs.get_dish_difficulty(id) == tier and id not in result:
			result.append(id)
	return result

static func get_boss_special_orders(mechanism_id: StringName, selected_menu_dishes: Array = []) -> Array[Dictionary]:
	var guest_id := StringName("%s_guest" % mechanism_id)
	var guest_name := "特殊客人"
	var dishes: Array[StringName] = []
	match mechanism_id:
		&"quicksand":
			guest_name = "沙海王庭使者"
			dishes = [TestItemDefs.DRINK_OASIS_WINE_ID, TestItemDefs.DISH_STONEFLOWER_COLD_PLATE_ID, TestItemDefs.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID]
		&"scarab":
			guest_name = "毒宴商会会首"
			dishes = [TestItemDefs.DRINK_GOLD_ALE_ID, TestItemDefs.DISH_QINGMEI_LEAF_SHARD_ID, TestItemDefs.DISH_SCORPION_SUNPLATE_ID]
		&"sandstorm":
			guest_name = "逐风信使"
			dishes = [TestItemDefs.DRINK_QINGMEI_WINE_ID, TestItemDefs.DISH_DRYFROST_ROLL_ID, TestItemDefs.DISH_VULTURE_FEATHER_FEAST_ID]
		&"monitor":
			guest_name = "沙海宴会评审"
			dishes = [TestItemDefs.DISH_MONITOR_ROYAL_BANQUET_ID, TestItemDefs.DISH_ROYAL_ROAST_PLATE_ID, TestItemDefs.DRINK_OASIS_WINE_ID]
		_:
			return []
	var result: Array[Dictionary] = []
	var ordered_dishes: Array[StringName] = []
	if selected_menu_dishes.size() >= 3:
		# Course categories have a stable flow; the grade assigned to each
		# category is randomized when the menu is first planned.
		for category: StringName in [&"small_plate", &"drink", &"main_dish"]:
			for value in selected_menu_dishes:
				var selected_id := StringName(value)
				if TestItemDefs.get_item_category(selected_id) == category and selected_id not in ordered_dishes:
					ordered_dishes.append(selected_id)
		for signature: StringName in dishes:
			if TestItemDefs.is_boss_dish(signature): ordered_dishes.append(signature)
	else:
		ordered_dishes = dishes.duplicate()
		ordered_dishes.sort_custom(func(a: StringName, b: StringName) -> bool:
			return _customer_course_rank(a) < _customer_course_rank(b)
		)
	for index in ordered_dishes.size():
		var dish_id: StringName = ordered_dishes[index]
		var is_selected_menu_dish := not TestItemDefs.is_boss_dish(dish_id) and dish_id in selected_menu_dishes
		var order := _order("BOSS-%02d" % (index + 1), 1, dish_id, SPECIAL_GUEST_PATIENCE_DURATION)
		order["customer_name"] = guest_name
		order["special_guest"] = true
		order["special_guest_id"] = guest_id
		order["special_guest_index"] = index
		order["special_guest_total"] = ordered_dishes.size()
		order["order_take_patience_duration"] = SPECIAL_GUEST_TAKE_DURATION
		order["special_guest_patience_duration"] = SPECIAL_GUEST_PATIENCE_DURATION
		order["gold_reward"] = int(order["gold_reward"])
		order["xp_reward"] = 0
		if index == ordered_dishes.size() - 1:
			order["boss_fixed_xp_reward"] = 100 if mechanism_id == &"monitor" else 60
		order["reputation_penalty"] = 0
		order["boss_selected_menu_dish"] = is_selected_menu_dish
		result.append(order)
	return result

static func _customer_course_rank(dish_id: StringName) -> int:
	match TestItemDefs.get_item_category(dish_id):
		&"small_plate":
			return 0
		&"drink":
			return 1
		&"main_dish":
			return 2
		_:
			return 3

static func get_order_weight(dish_item_id: StringName) -> float:
	# Progression chooses the level first. Complexity must not quietly suppress
	# the medium/high dishes a player deliberately includes on today's menu.
	return float({
		&"drink": 1.35,
		&"small_plate": 1.15,
		&"main_dish": 0.95,
		&"dessert": 0.82
	}.get(TestItemDefs.get_item_category(dish_item_id), 1.0))

static func get_day_order_level_weights(day_index: int) -> Array:
	return [
		[1.0, 0.0, 0.0], [1.0, 0.0, 0.0],
		[0.90, 0.10, 0.0], [0.50, 0.50, 0.0],
		[0.60, 0.0, 0.40], [0.60, 0.0, 0.40], [0.40, 0.50, 0.10]
	][clampi(day_index, 0, 6)].duplicate()

static func get_elite_customer_chance(day_index: int) -> float:
	return 0.0 if day_index <= 0 else (0.10 if day_index == 1 else (0.20 if day_index <= 3 else 0.30))

static func _choose_menu_level(candidates: Array[StringName], day_index: int, rng: RandomNumberGenerator) -> Array[StringName]:
	var weights := get_day_order_level_weights(day_index)
	var by_level := {}
	var total := 0.0
	for dish in candidates:
		var level := TestItemDefs.get_dish_difficulty(dish)
		if not by_level.has(level): by_level[level] = []
		by_level[level].append(dish)
	for level: int in by_level:
		total += float(weights[clampi(level - 1, 0, 2)])
	# A category may contain only high dishes or have no recipe at a target
	# level. Renormalize present levels; never invent an unavailable recipe.
	if total <= 0.0: return candidates
	var roll := rng.randf() * total
	for level: int in by_level:
		var weight := float(weights[clampi(level - 1, 0, 2)])
		if weight <= 0.0: continue
		roll -= weight
		if roll <= 0.0:
			var selected: Array[StringName] = []
			selected.assign(by_level[level])
			return selected
	return candidates

static func _choose_weighted_dish(candidates: Array[StringName], rng: RandomNumberGenerator, previous_dish_id: StringName = &"", day_index: int = -1, popular: Array[StringName] = [], full_menu: Array[StringName] = []) -> StringName:
	if candidates.is_empty():
		return TestItemDefs.DISH_WHITE_PLATE_ID
	var eligible_popular: Array[StringName] = []
	var popular_source: Array[StringName] = full_menu if not full_menu.is_empty() else candidates
	for dish_id: StringName in popular:
		if dish_id in popular_source and dish_id not in eligible_popular:
			eligible_popular.append(dish_id)
	if not eligible_popular.is_empty() and rng.randf() < 0.5:
		return draw_popular_dish(eligible_popular, rng)
	if day_index >= 0:
		candidates = _choose_menu_level(candidates, day_index, rng)
	var total_weight := 0.0
	for dish_id in candidates:
		var weight := get_order_weight(dish_id)
		# Popular dishes are intentionally repeatable so players can batch prep.
		# Retain the old repetition suppression only for callers without a daily list.
		if popular.is_empty() and dish_id == previous_dish_id and candidates.size() > 1:
			weight *= 0.18
		total_weight += weight
	if total_weight <= 0.0:
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var roll := rng.randf() * total_weight
	for dish_id in candidates:
		var weight := get_order_weight(dish_id)
		if popular.is_empty() and dish_id == previous_dish_id and candidates.size() > 1:
			weight *= 0.18
		roll -= weight
		if roll <= 0.0:
			return dish_id
	return candidates.back()

static func draw_popular_dish(candidates: Array[StringName], rng: RandomNumberGenerator) -> StringName:
	if candidates.is_empty(): return &""
	return candidates[rng.randi_range(0, candidates.size() - 1)]

static func _group(
	id: StringName,
	day_index: int,
	display_name: String,
	description: String,
	allowed_meats: Array,
	allowed_veggies: Array,
	enemy_pool: Array[StringName],
	wave_break_duration: float,
	waves: Array
) -> Dictionary:
	var tagged_waves: Array[Dictionary] = []
	for wave_data in waves:
		if not (wave_data is Dictionary):
			continue
		var tagged_wave: Dictionary = wave_data.duplicate(true)
		var tagged_orders: Array[Dictionary] = []
		var source_orders: Variant = tagged_wave.get("orders", [])
		if source_orders is Array:
			for order_data in source_orders:
				if not (order_data is Dictionary):
					continue
				var tagged_order: Dictionary = order_data.duplicate(true)
				tagged_order["day_index"] = day_index
				tagged_orders.append(tagged_order)
		tagged_wave["orders"] = tagged_orders
		tagged_waves.append(tagged_wave)
	return {
		"id": id,
		"day_index": day_index,
		"display_name": display_name,
		"description": description,
		"allowed_meats": allowed_meats,
		"allowed_veggies": allowed_veggies,
		"enemy_pool": enemy_pool,
		"wave_break_duration": wave_break_duration,
		"waves": tagged_waves
	}

static func _wave(wave_number: int, orders: Array) -> Dictionary:
	return {
		"wave_number": wave_number,
		"orders": orders
	}

static func _order(order_id: String, target_slot: int, dish_item_id: StringName, _authored_patience_duration: float) -> Dictionary:
	var difficulty: int = TestItemDefs.get_dish_difficulty(dish_item_id)
	var customer_index: int = abs(hash("%s_%s" % [order_id, String(dish_item_id)])) % CUSTOMER_NAMES.size()
	return {
		"order_id": order_id,
		"customer_name": CUSTOMER_NAMES[customer_index],
		"dish_item_id": dish_item_id,
		"dish_name": TestItemDefs.get_item_display_name(dish_item_id),
		"target_slot": target_slot,
		"patience_duration": TestItemDefs.get_dish_patience_duration(dish_item_id),
		"gold_reward": TestItemDefs.get_dish_gold_reward(dish_item_id),
		"xp_reward": TestItemDefs.get_dish_xp_reward(dish_item_id),
		"reputation_penalty": clampi(18 + difficulty * 4, 20, 42),
		"recipe_items": TestItemDefs.instantiate_order_recipe_for_dish(dish_item_id)
	}

static func _collect_recipe_items_by_kind(dish_ids: Array[StringName], meat_only: bool) -> Array[StringName]:
	var result: Array[StringName] = []
	for dish_id in dish_ids:
		for entry in TestItemDefs.get_display_recipe_for_dish(dish_id):
			if not (entry is Dictionary):
				continue
			var item_id := StringName(entry.get("item_id", &""))
			if not TestItemDefs.is_ingredient(item_id):
				continue
			# Boss ingredients come only from defeating their Boss, never the
			# ordinary battle/forage sources or initial loose-item slots.
			if TestItemDefs.is_boss_ingredient(item_id):
				continue
			if _is_meat_item(item_id) != meat_only:
				continue
			if item_id not in result:
				result.append(item_id)
	return result

static func _is_meat_item(item_id: StringName) -> bool:
	return item_id in [
		TestItemDefs.MEAT_RED_ID,
		TestItemDefs.MEAT_WHITE_ID,
		TestItemDefs.SHRIMP_ID,
		TestItemDefs.CAMEL_MEAT_ID
	]
