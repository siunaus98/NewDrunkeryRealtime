extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const State = preload("res://Scripts/Core/RunProgressionState.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	var player: Node = flow.player
	flow.input_release_guard_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow.progression_state.reset(50, 6, 913)
	var menu: Array[StringName] = [Items.DRINK_ROYAL_AGED_ID, Items.DRINK_MOON_DEW_ID, Items.DRINK_SCORCH_DOUBLE_FERMENT_ID, Items.DISH_DILL_WINE_CUP_ID, Items.DISH_QINGMEI_SEARED_CUP_ID, Items.DISH_CAMEL_DOUBLE_ROAST_ID, Items.DISH_WINE_PLATTER_ID]
	flow.progression_state.unlock_dishes(menu)
	check(flow.progression_state.commit_menu_plan(menu, true), "Challenge menu satisfies final-day tier rules")
	flow.run_context.selected_order_group = {"regular_menu_dish_ids": menu.duplicate(), "day_index": 6, "final_boss": true}
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	paused = false
	var bonus := float(Rules.flavor(menu).total_percent) / 100.0
	check(bonus > 0.0, "Complex menu provides a nonzero incentive")
	check(is_equal_approx(flow.get_effective_magic_regen_interval(), 8.0 / (1.0 + bonus)), "Natural regen uses speed increase, not interval subtraction")
	var quality := {"dish_item_id": menu[0]}
	var base := Energy.reward_for(&"serve", quality)
	player.skill_controller.ultimate_energy = 0
	player.award_ultimate_energy(&"serve", quality)
	check(is_equal_approx(player.skill_controller.ultimate_energy, base * (1.0 + bonus)), "Real player service event earns menu energy bonus")
	flow.progression_state.modifiers.global_multipliers[&"energy"] = 1.2
	player.skill_controller.ultimate_energy = 0
	player.award_ultimate_energy(&"serve", quality)
	check(is_equal_approx(player.skill_controller.ultimate_energy, base * (1.2 + bonus)), "Menu energy adds to other energy bonuses")
	flow.progression_state.modifiers.global_multipliers.erase(&"energy")
	for event: StringName in [&"kill", &"forage", &"process", &"wash", &"order"]:
		check(is_zero_approx(flow.get_menu_energy_gain_bonus(event, quality)), "Other actions do not farm service bonus: %s" % event)
	check(is_zero_approx(flow.get_menu_energy_gain_bonus(&"serve", {"dish_item_id": Items.DISH_SUNRISE_BANQUET_ID})), "Dessert grants no additional menu energy")
	check(is_zero_approx(flow.get_menu_energy_gain_bonus(&"serve", {"dish_item_id": menu[0], "special_guest": true})), "BOSS courses grant no additional menu energy")
	check(is_zero_approx(flow.get_menu_energy_gain_bonus(&"serve", {"dish_item_id": Items.DRINK_OASIS_WINE_ID})), "Dishes absent from active menu earn no bonus")
	var manager: Node = flow.order_manager
	manager.set_orders([
		{"order_id": "flavor_a", "customer_id": "flavor_guest", "target_slot": 1, "dish_item_id": menu[0]},
		{"order_id": "flavor_b", "customer_id": "flavor_guest", "target_slot": 1, "dish_item_id": menu[1]}
	])
	check(manager.process_take_order_at_slot(1, 10.0, player), "Real guest accepts final-day order")
	player.skill_controller.ultimate_energy = 0
	manager.complete_current_order(1, false, "flavor_a", {"automated_delivery": true})
	check(is_zero_approx(player.skill_controller.ultimate_energy), "Illegal automated delivery earns no energy")
	manager.complete_current_order(1, true, "flavor_a", {"automated_delivery": true})
	check(is_equal_approx(player.skill_controller.ultimate_energy, base * (1.0 + bonus)), "Real automated order completion receives the final-day bonus exactly once")
	manager.complete_current_order(1, true, "flavor_a", {"automated_delivery": true})
	check(is_equal_approx(player.skill_controller.ultimate_energy, base * (1.0 + bonus)), "Repeated completed-order request cannot farm energy")
	manager.clear_orders()
	flow.magic_current = 0
	flow.magic_regen_remaining = flow.get_effective_magic_regen_interval()
	flow._update_magic(flow.get_effective_magic_regen_interval() - 0.01)
	check(flow.magic_current == 0, "Magic does not regenerate early")
	flow._update_magic(0.02)
	check(flow.magic_current == 1, "Final-day magic regenerates one point at the accelerated interval")
	flow.add_magic_regen_multiplier(1.25)
	check(is_equal_approx(flow.get_effective_magic_regen_interval(), 8.0 / (1.25 + bonus)), "Menu natural regen adds to purchased regen speed")
	var remaining: float = flow.magic_regen_remaining
	var energy_before: float = player.skill_controller.ultimate_energy
	paused = true
	flow._update_magic(100)
	player.award_ultimate_energy(&"serve", quality)
	check(flow.magic_regen_remaining == remaining and player.skill_controller.ultimate_energy == energy_before, "Paused gameplay grants neither accelerated magic nor energy")
	paused = false
	for day in range(6):
		flow.progression_state.day_index = day
		check(flow.get_final_menu_flavor_percent() == 0, "Earlier days receive no final-day bonus")
		check(is_equal_approx(flow.get_effective_magic_regen_interval(), 8.0 / 1.25), "No permanent regen modifier leaked to earlier day")
	flow.progression_state.day_index = 6
	for state in [Context.LevelState.NIGHT_REST, Context.LevelState.LEVEL_SUCCESS, Context.LevelState.LEVEL_FAILED]:
		flow.run_context.state = state
		check(flow.get_final_menu_flavor_percent() == 0, "Final-day effect is inactive outside business")
	flow.tutorial_mode = true
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	check(flow.get_final_menu_flavor_percent() == 0, "Tutorial never receives menu incentive")
	flow.tutorial_mode = false
	# Capture the actual final-day opening menu, not a later planner preview.
	flow._enter_prepare_phase()
	var record: Dictionary = flow.progression_state.final_menu_challenge.duplicate(true)
	check(record.menu_ids == menu and record.flavor_percent == Rules.flavor(menu).total_percent, "Final opening records actual menu and challenge breakdown")
	check(flow.magic_current == floori(flow.magic_max * 0.5), "Final-day incentive preserves the 50 percent opening magic rule")
	check(is_equal_approx(flow.magic_regen_remaining, flow.get_effective_magic_regen_interval()), "Opening starts a complete accelerated regen cycle")
	flow.progression_state.commit_menu_plan(Rules.INITIAL)
	check(flow.progression_state.final_menu_challenge == record, "Later editable menu cannot rewrite the recorded final challenge")
	check(flow.get_final_menu_flavor_percent() == Rules.flavor(menu).total_percent, "Runtime bonus follows frozen business menu, not planner changes")
	var restored := State.new()
	restored.reset(50)
	restored.apply_snapshot(flow.progression_state.get_snapshot())
	check(restored.final_menu_challenge == record, "Challenge record survives snapshots")
	check(not restored.get_metaprogression_context(false).eligible and restored.get_metaprogression_context(true).eligible, "Future progression handoff requires victory")
	var external: Dictionary = restored.get_metaprogression_context(true)
	external.final_menu_challenge.menu_ids.clear()
	check(restored.final_menu_challenge == record, "Settlement handoff cannot mutate stored challenge")
	check(restored.gold == 50, "Framework grants no currency")
	restored.reset(50)
	check(restored.final_menu_challenge.is_empty() and not restored.get_metaprogression_context(true).eligible, "New run clears final challenge")
	flow.progression_state.commit_menu_plan(menu)
	flow.menu_return_state = Context.LevelState.NIGHT_REST
	flow._open_menu_dish_overlay()
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = resolution
		root.content_scale_size = resolution
		for frame in range(12): await process_frame
		var planner: Control = flow.daily_menu_planner
		check(planner.bonus_label.text.contains("自然回魔") and planner.bonus_label.text.contains("能量"), "Final menu shows both rewards")
		check(planner.get_global_rect().encloses(planner.bonus_label.get_global_rect()), "Final incentive label fits at %s" % resolution)
		if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--capture"):
			flow.overlay_controller.set_transition_visible(false)
			RenderingServer.force_draw(false)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://_artifact_work/final_flavor_menu_%d.png" % resolution.x)
	main.queue_free()
	paused = false
	await process_frame
	print("FINAL MENU INCENTIVES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
