extends "res://tools/validate_conveyor_serving.gd"

const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
const Placement = preload("res://Scripts/Player/FacilityPlacementQuery.gd")
var triggers: Array[Dictionary] = []
var runtime: RefCounted

func equip(title: String) -> void:
	var ids: Array[StringName] = []
	player.set_owned_blessings_for_run(ids)
	runtime.temporary.clear()
	if not title.is_empty(): player.apply_blessing(Blessings.get_id_by_title(title))
	triggers.clear()

func force_roll(rate: float, success := true) -> void:
	var probe := RandomNumberGenerator.new()
	for index in range(10000):
		probe.seed = index
		if (probe.randf() < rate) == success:
			runtime.rng.seed = index
			return
	check(false, "Found deterministic RNG seed")

func triggered(title: String) -> void:
	check(triggers.any(func(entry: Dictionary) -> bool: return entry.title == title and not String(entry.detail).is_empty()), "Resolved trigger has descriptive feedback: " + title)

func validate_distribution() -> void:
	var menu: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DRINK_DOUBLE_FERMENT_ID, Items.DRINK_ROYAL_AGED_ID]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261215
	for day in range(7):
		var counts := [0, 0, 0]
		for visit in range(6000):
			var selected := Groups._choose_customer_dishes(menu, day, rng, &"", false)
			check(selected.size() == 1 and selected[0] in menu, "Ordinary guest uses an available menu recipe")
			counts[Items.get_dish_difficulty(selected[0]) - 1] += 1
		var expected := Groups.get_day_order_level_weights(day)
		for level in range(3):
			check(absf(float(counts[level]) / 6000.0 - float(expected[level])) < 0.025, "Day %d level %d follows target: %s" % [day + 1, level + 1, counts])
	check(Groups.get_day_order_level_weights(4) == Groups.get_day_order_level_weights(5), "Days five and six keep the same normal-branch tier mix")
	check(Groups.get_elite_customer_chance(0) == 0.0 and is_equal_approx(Groups.get_elite_customer_chance(1), 0.10) and is_equal_approx(Groups.get_elite_customer_chance(2), 0.20) and is_equal_approx(Groups.get_elite_customer_chance(4), 0.30), "Elite chance ramps after day one")
	var high_only: Array[StringName] = [Items.DRINK_ROYAL_AGED_ID]
	check(Groups._choose_customer_dishes(high_only, 2, rng, &"", false) == high_only, "Missing target levels fall back to actual menu")
	var elite_menu: Array[StringName] = []
	for id: StringName in Items.get_all_dish_ids():
		if not Items.is_boss_dish(id) and not Items.is_dessert(id): elite_menu.append(id)
	var elite_visits := 0
	for visit in range(10000):
		var selected := Groups._choose_customer_dishes(elite_menu, 6, rng, &"")
		if selected.size() > 1:
			elite_visits += 1
			check(selected.size() in [2, 3] and selected.all(func(id: StringName) -> bool: return id in elite_menu), "Elite courses remain valid menu dishes")
	check(absf(float(elite_visits) / 10000.0 - 0.30) < 0.02, "Day seven elite guest probability is thirty percent")
	check(is_equal_approx(Groups.get_order_weight(Items.DRINK_GOLD_ALE_ID), Groups.get_order_weight(Items.DRINK_ROYAL_AGED_ID)), "Advanced wine has no hidden complexity penalty")

func validate_feedback() -> void:
	runtime = player.get_blessing_controller()
	runtime.effect_triggered.connect(func(title: String, detail: String) -> void: triggers.append({"title": title, "detail": detail}))
	equip("手抖刀法")
	force_roll(0.2)
	check(runtime.modify_tap_progress_count(1, 1) == 100000, "Lucky cutting completes its work")
	triggered("手抖刀法")
	triggers.clear()
	force_roll(0.2, false)
	check(runtime.modify_tap_progress_count(1, 1) == 1 and triggers.is_empty(), "Failed probability roll does not announce success")
	equip("农耕血脉")
	force_roll(0.5)
	check(runtime.on_forage_yield(2) in [3, 4], "Forage trigger still grants extra ingredients")
	triggered("农耕血脉")
	equip("天生好运")
	force_roll(0.25)
	check(runtime.on_magic_spent(3) == 3, "Magic refund keeps its amount")
	triggered("天生好运")
	equip("天降小费")
	force_roll(0.25)
	var tipped: Dictionary = runtime.on_order_completed({"gold_reward": 100, "xp_reward": 10, "exact_recipe": true})
	check(tipped.gold_reward == 140 and tipped.xp_reward == 14, "Tip result is not paid again by its animation")
	triggered("天降小费")
	equip("剩料大师")
	force_roll(0.5)
	var before: int = flow.storage_manager.get_stock(Items.VEG_LEAF_ID)
	runtime.on_assembly_result(true, Items.DISH_CRISP_PLATE_ID, [{"item_id": Items.VEG_LEAF_ID}])
	check(flow.storage_manager.get_stock(Items.VEG_LEAF_ID) == before + 1, "Refund feedback accompanies actual returned stock")
	triggered("剩料大师")
	equip("捡钱")
	force_roll(0.05)
	flow.progression_state.gold = 100
	runtime.on_dash_started()
	check(flow.progression_state.gold == 101, "Dash money trigger grants its actual amount")
	triggered("捡钱")
	equip("异界来客的威压")
	force_roll(0.05)
	var target := Node2D.new()
	main.add_child(target)
	check(runtime.modify_attack_damage(100, target, false, 0) == 100000000, "Execution keeps its existing effect")
	triggered("异界来客的威压")
	equip("致命节奏")
	for hit in range(5):
		runtime.begin_player_attack(false)
		runtime.modify_attack_damage(100, target, false, 0)
	check(triggers.size() == 5 and String(triggers.back().detail).contains("50%"), "Every rhythm stack announces its current attack speed")
	target.free()
	equip("热情好客")
	force_roll(0.5)
	manager.clear_orders()
	order(1, Items.DRINK_GOLD_ALE_ID)
	manager.process_take_order_at_slot(1, 0.001, player)
	check(manager.get_waiting_order_for_slot(1).is_empty(), "Real order-taking proc completes")
	triggered("热情好客")
	equip("节约用水")
	force_roll(0.25)
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	barrel.reset_state()
	player.clear_held_item()
	player.pick_up_item(Items.RICE_ID, Items.get_item_texture(Items.RICE_ID))
	check(barrel.receive_item_from_player(player) and barrel.queued_yield_multipliers.back() == 2, "Real barrel queues doubled yield once")
	triggered("节约用水")
	equip("准时开灶")
	runtime.cooldowns.clear()
	check(runtime.try_instant_work(&"wash"), "Periodic instant work activates")
	triggered("准时开灶")
	var feedback: Node = player.get_node_or_null("ProcFeedback")
	check(feedback != null and not feedback.entries.is_empty(), "Resolved effects create visible feedback cards")
	if feedback != null:
		feedback._process(0.12)
		var card: Control = feedback.entries.back().card
		check(card.scale.x > 1.0 and card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Feedback pops without intercepting input")
		feedback._process(2.0)
		check(feedback.entries.is_empty(), "Trigger animations expire")
	equip("")
	player.clear_held_item()

func validate_tables() -> void:
	var tables := get_nodes_in_group("serving_counters")
	check(tables.size() == 5, "Five tables authored")
	var kitchen: Rect2 = main.get_node("PrototypeMap").get_kitchen_zone_bounds()
	var counts := [0, 0, 0]
	for day in range(7):
		flow.progression_state.day_index = day
		flow._sync_serving_counters_to_day()
		check(tables.filter(func(table: Node) -> bool: return table.visible).size() == [3, 3, 5, 5, 5, 5, 5][day], "Table unlock progression is 3 then 5")
	for table: Node2D in tables:
		clear()
		table.show()
		var forward := table.global_transform.y.normalized()
		var rect: Rect2 = table.get_conveyor_input_rect_global()
		var half := rect.size.x * 0.5 if absf(forward.x) > 0.5 else rect.size.y * 0.5
		var edge := table.global_position - forward * half
		if table.global_position.x < kitchen.position.x: counts[0] += 1
		elif table.global_position.x > kitchen.end.x: counts[2] += 1
		else: counts[1] += 1
		table._apply_readable_overlay_scale()
		check(is_zero_approx(table.marker_layer.global_rotation) and is_zero_approx(table.prompt_layer.global_rotation), "Table numbers and prompts stay upright")
		var shape: CollisionShape2D = table.get_node("CollisionShape2D")
		var collision: Rect2 = shape.global_transform * shape.shape.get_rect()
		check(not kitchen.intersects(collision), "Table collision stays outside kitchen walking space")
		player.global_position = edge - forward * 38
		player.aim_direction = forward
		var hit: Dictionary = table.evaluate_pickup_drop_focus(player, player.get_interaction_origin_world(), forward, player.interaction_radius, deg_to_rad(28))
		check(hit.get("valid", false), "Player can face and interact with table %d" % (table.slot_number_offset + 1))
		var slot: int = table.slot_number_offset + 1
		order(slot, Items.DRINK_GOLD_ALE_ID)
		manager.take_order_at_slot(slot, player)
		table.focused_slot_index = 0
		player.pick_up_item(Items.DRINK_GOLD_ALE_ID, Items.get_item_texture(Items.DRINK_GOLD_ALE_ID))
		check(table.receive_item_from_player(player), "Manual service works at table %d" % slot)
		clear()
		player.global_position = kitchen.get_center()
		var belt := make_belt(edge - forward * 128, forward)
		var belt_rect := Rect2(belt.global_position - Vector2(belt.get_layout_footprint()) * 64, Vector2(belt.get_layout_footprint()) * 128)
		check(Placement._is_facility_placement_clear(player, belt, belt_rect), "Conveyor can be placed against table %d" % slot)
		var pending := order(slot)
		manager.take_order_at_slot(slot, player)
		var food := dish(belt.position, Items.DISH_CRISP_PLATE_ID, Items.get_recipe_signature(pending.recipe_items))
		await settle()
		simulate(food, 180)
		check(food.is_queued_for_deletion() and results.size() == 1, "Conveyor actually serves table %d" % slot)
		check(manager.get_table_dirty_plates(slot) == 1, "Automated table retains dirty plate")
	check(counts == [1, 3, 1], "Layout has one left, three bottom, one right")
	check(is_equal_approx(flow.customers_per_minute, 2.5), "Arrival rate remains 2.5 per minute")
	clear()
	flow.run_context.selected_order_group = {"regular_menu_dish_ids": [Items.DRINK_GOLD_ALE_ID]}
	flow.customer_arrival_controller.reset_day(2.5, 224)
	for visit in range(7):
		flow.customer_arrival_controller.seat_customer({}, manager, flow.run_context, flow.progression_state, 7)
	check(manager.customers.size() == 7, "Seven tables can seat seven customers without a five-table cap")
	check(flow.customer_arrival_controller.get_free_slot(manager, flow.run_context, 7) == -1, "Only a genuinely full restaurant queues the eighth customer")

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--quick"): validate_distribution()
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	player = main.get_node("Player")
	flow.progression_state.increment_stat_purchase_count(&"facility_upgrade_conveyor_auto")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	manager.order_completed.connect(func(data: Dictionary) -> void: results.append(data))
	clear()
	validate_feedback()
	# Test table approaches without unrelated movable kitchen equipment.
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations"):
		if is_instance_valid(node): node.free()
	await settle()
	await validate_tables()
	clear()
	main.free()
	paused = false
	print("PROC, ORDERS AND TABLES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
