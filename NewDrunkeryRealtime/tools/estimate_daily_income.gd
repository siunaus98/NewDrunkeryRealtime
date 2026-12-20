extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const MenuRules = preload("res://Scripts/Core/MenuPlanRules.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const ArrivalSchedule = preload("res://Scripts/Orders/CustomerArrivalSchedule.gd")

const CATEGORIES: Array[StringName] = [&"drink", &"small_plate", &"main_dish"]

func _initialize() -> void:
	var day_visits: Array[float] = []
	var day_dishes: Array[float] = []
	for day in range(7):
		var elite_chance := Groups.get_elite_customer_chance(day)
		var visits_sum := 0.0
		var dishes_sum := 0.0
		for seed in range(1, 5001):
			var rng := RandomNumberGenerator.new()
			rng.seed = seed
			var schedule: ArrivalSchedule = ArrivalSchedule.new()
			schedule.reset(2.5, seed)
			var elapsed := 0.0
			var previous_courses := 1
			var visits := 0
			var dishes := 0
			while elapsed < 180.0:
				visits += 1
				var courses := 1
				if rng.randf() < elite_chance:
					courses = 3 if rng.randi_range(0, 2) == 2 else 2
				dishes += courses
				var spread := 0.7 if rng.randf() < 0.1 else 0.5
				elapsed += 20.0 * ArrivalSchedule.course_interval_multiplier(previous_courses) * rng.randf_range(1.0 - spread, 1.0 + spread)
				previous_courses = courses
			visits_sum += visits
			dishes_sum += dishes
		day_visits.append(visits_sum / 5000.0)
		day_dishes.append(dishes_sum / 5000.0)

	print("arrival model: day-one %.2f visitors/day; day-seven %.2f visitors, %.2f dishes/day" % [day_visits[0], day_visits[6], day_dishes[6]])
	for rate in [2.5]:
		for elite in [false, true]:
			var sum_visits := 0.0
			var sum_dishes := 0.0
			for seed in range(1, 5001):
				var rng := RandomNumberGenerator.new()
				rng.seed = seed
				var schedule: ArrivalSchedule = ArrivalSchedule.new()
				schedule.reset(rate, seed)
				var elapsed := 0.0
				var previous_courses := 1
				var visits := 0
				var dishes := 0
				while elapsed < 180.0:
					visits += 1
					var courses := 1
					if rng.randf() < (Groups.get_elite_customer_chance(6) if elite else 0.0):
						courses = 3 if rng.randi_range(0, 2) == 2 else 2
					dishes += courses
					var spread := 0.7 if rng.randf() < 0.1 else 0.5
					elapsed += schedule.mean_interval * ArrivalSchedule.course_interval_multiplier(previous_courses) * rng.randf_range(1.0 - spread, 1.0 + spread)
					previous_courses = courses
				sum_visits += visits
				sum_dishes += dishes
			print("at %.1f/min elite=%s avg visits %.2f avg dishes %.2f" % [rate, elite, sum_visits / 5000.0, sum_dishes / 5000.0])
	var tier_patterns: Array[Dictionary] = [
		{&"drink":[1,1,1], &"small_plate":[1,1], &"main_dish":[1,1]},
		{&"drink":[1,1,1], &"small_plate":[1,1], &"main_dish":[1,1]},
		{&"drink":[1,1,1], &"small_plate":[1,2], &"main_dish":[1,2]},
		{&"drink":[1,1,3], &"small_plate":[1,2], &"main_dish":[1,2]},
		{&"drink":[1,1,3], &"small_plate":[1,2], &"main_dish":[1,3]},
		{&"drink":[1,1,3], &"small_plate":[1,3], &"main_dish":[1,2]},
		{&"drink":[1,2,3], &"small_plate":[1,3], &"main_dish":[1,2]}
	]
	var names := [&"D1", &"D2", &"D3", &"D4_BOSS", &"D5", &"D6", &"D7_BOSS"]
	for day in range(7):
		var pattern: Dictionary = tier_patterns[day]
		var sum_guest_income := 0.0
		var samples := 500
		for seed in range(samples):
			var rng := RandomNumberGenerator.new()
			rng.seed = day * 100000 + seed + 1
			var menu: Array[StringName] = MenuRules.INITIAL.duplicate() if day == 0 else _sample_menu(pattern, rng)
			sum_guest_income += _mean_visit_income(menu, day)
		var income_per_guest := sum_guest_income / samples
		var visits: float = day_visits[day]
		var gross := income_per_guest * visits
		var boss_gold := 0.0
		var boss_bonus := 0.0
		if day == 3 or day == 6:
			var mechanism: StringName = &"scarab" if day == 3 else &"monitor"
			var sample_rng := RandomNumberGenerator.new()
			var boss_base_sum := 0.0
			var boss_bonus_sum := 0.0
			for boss_sample in range(500):
				sample_rng.seed = 2026 + day * 1000 + boss_sample
				var boss_menu := _sample_menu(pattern, sample_rng)
				var selected_menu: Array[StringName] = Groups.get_boss_menu_dish_ids(mechanism, boss_menu, 2026 + day + boss_sample, Items.get_all_dish_ids(), day)
				var orders: Array[Dictionary] = Groups.get_boss_special_orders(mechanism, selected_menu)
				var base := 0.0
				for order: Dictionary in orders: base += float(order.get("gold_reward", 0))
				boss_base_sum += base
				boss_bonus_sum += float(orders.back().get("gold_reward", 0)) * 0.5
			boss_gold = boss_base_sum / 500.0
			boss_bonus = boss_bonus_sum / 500.0
		var potential := roundi(gross)
		print("%s visits~%.1f avg payout/visit~%.1f ordinary gross~%d boss base~%d patience bonus max~%d full-service day~%d" % [names[day], visits, income_per_guest, potential, roundi(boss_gold), roundi(boss_bonus), roundi(potential + boss_gold + boss_bonus)])
	quit()

func _sample_menu(pattern: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var menu: Array[StringName] = []
	for category: StringName in CATEGORIES:
		for tier_value in pattern[category]:
			var candidates := _ids_for_category_tier(Items.get_all_dish_ids(), category, int(tier_value))
			candidates = candidates.filter(func(id: StringName) -> bool: return id not in menu)
			if not candidates.is_empty(): menu.append(candidates[rng.randi_range(0, candidates.size() - 1)])
	return menu

func _ids_for_category_tier(source: Array, category: StringName, tier: int) -> Array[StringName]:
	var result: Array[StringName] = []
	for value in source:
		var id := StringName(value)
		if Items.get_item_category(id) == category and Items.get_dish_difficulty(id) == tier and not Items.is_boss_dish(id): result.append(id)
	return result

func _weighted_average(menu: Array[StringName]) -> float:
	var total_weight := 0.0
	var total_reward := 0.0
	for id in menu:
		var weight := Groups.get_order_weight(id)
		total_weight += weight
		total_reward += float(Items.get_dish_gold_reward(id)) * weight
	return total_reward / maxf(total_weight, 0.001)

func _mean_visit_income(menu: Array[StringName], day: int) -> float:
	var solo := _weighted_average(menu)
	var category_menus: Dictionary = {}
	for category: StringName in CATEGORIES:
		category_menus[category] = menu.filter(func(id: StringName) -> bool: return Items.get_item_category(id) == category)
	var elite := 0.0
	var combos := [[&"drink", &"small_plate"], [&"drink", &"main_dish"], [&"drink", &"small_plate", &"main_dish"]]
	var count := 0
	for combo: Array in combos:
		if combo.any(func(category: StringName) -> bool: return Array(category_menus.get(category, [])).is_empty()): continue
		for category: StringName in combo: elite += _weighted_average(category_menus[category])
		count += 1
	if count > 0: elite /= count
	var elite_chance: float = Groups.get_elite_customer_chance(day)
	return solo * (1.0 - elite_chance) + elite * elite_chance
