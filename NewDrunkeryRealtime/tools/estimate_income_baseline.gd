extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Schedule = preload("res://Scripts/Orders/CustomerArrivalSchedule.gd")

func _initialize() -> void:
	print("INITIAL MENU DISHES")
	var initial_total := 0
	for id: StringName in Rules.INITIAL:
		var gold := Items.get_dish_gold_reward(id)
		initial_total += gold
		print("%s %s %d" % [Items.get_item_display_name(id), Items.get_item_category(id), gold])
	print("initial menu dish average: %.2f" % (float(initial_total) / Rules.INITIAL.size()))
	print("DISH GOLD BY CATEGORY AND TIER")
	for category: StringName in [&"drink", &"small_plate", &"main_dish", &"dessert"]:
		for tier in range(1, 4):
			var values: Array[int] = []
			for id: StringName in Items.get_all_dish_ids():
				if Items.is_boss_dish(id) or Items.get_item_category(id) != category or Items.get_dish_difficulty(id) != tier: continue
				values.append(Items.get_dish_gold_reward(id))
			if not values.is_empty():
				var sum := 0
				for value in values: sum += value
				print("%s tier%d n%d avg%.1f range%d-%d" % [category, tier, values.size(), float(sum) / values.size(), values.min(), values.max()])
	print("VISIT COUNTS BY DAY MODEL")
	for elite_active in [false, true]:
		var sum_visits := 0.0
		var sum_dishes := 0.0
		for seed in range(1, 10001):
			var rng := RandomNumberGenerator.new()
			rng.seed = seed
			var schedule: Schedule = Schedule.new()
			schedule.reset(3.0, seed)
			var elapsed := 0.0
			var previous_courses := 1
			var visits := 0
			var dishes := 0
			while elapsed < 180.0:
				visits += 1
				var course_count := 1
				if rng.randf() < (Groups.get_elite_customer_chance(6) if elite_active else 0.0):
					course_count = 3 if rng.randi_range(0, 2) == 2 else 2
				dishes += course_count
				var spread := 0.7 if rng.randf() < 0.1 else 0.5
				var interval := 20.0 * Schedule.course_interval_multiplier(previous_courses) * rng.randf_range(1.0 - spread, 1.0 + spread)
				elapsed += interval
				previous_courses = course_count
			sum_visits += visits
			sum_dishes += dishes
		print("elite=%s avg visits %.2f avg dishes %.2f" % [elite_active, sum_visits / 10000.0, sum_dishes / 10000.0])
	quit()
