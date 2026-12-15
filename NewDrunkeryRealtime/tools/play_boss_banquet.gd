extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(5): await process_frame
	var flow: Node = main.get_node("LevelFlowController")
	flow.day_transition_active = false
	flow.input_release_guard_active = false
	flow.progression_state.reset(1000, 3, 20261215)
	flow.progression_state.unlock_dishes(Items.get_all_dish_ids())
	flow.progression_state.modifiers.resolved_global_day = 3
	flow.progression_state._set_map_mechanism_order([&"scarab", &"quicksand", &"sandstorm", &"monitor"])
	flow._refresh_order_groups_for_current_day()
	var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	var dessert: StringName = &""
	for id: StringName in Items.get_all_dish_ids():
		if Items.is_dessert(id) and Items.get_dish_difficulty(id) == 2:
			dessert = id
			break
	if dessert != &"": flow.progression_state.menu_non_drink_ids.append(dessert)
	flow.progression_state._sync_legacy_menu_ids()
	flow.run_context.initialize(group, 100)
	flow.storage_manager.fill_test_stock(30)
	flow.storage_manager.add_stock(Items.SCORPION_CLAW_ID, 2)
	flow._sync_storage_cabinets_to_current_menu()
	flow._sync_kitchen_unlocks_to_current_menu()
	flow._sync_barrel_serving_bonus()
	flow._sync_support_facility_bonuses()
	flow._stop_map_mechanisms()
	flow.battle_manager.reset_runtime_state()
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.set_overlay_visible(false)
	flow.overlay_controller.hide_toast()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 0
	flow.service_started = true
	flow.player.teleport_to_safe_position(Vector2(2304, 1600))
	flow.magic_current = flow.magic_max
	flow.progression_state.freeze_popular_dishes()
	paused = false
	flow._arrive_special_guest()
	print("BOSS BANQUET PLAYTEST: day 4, 3 guests / 7 courses; 30 of each ordinary ingredient, 2 scorpion claws, 1000 gold. Normal game settings unchanged.")
	if OS.get_cmdline_user_args().has("--verify"):
		for child: Node in flow.get_children():
			if child.get_script() == load("res://Scripts/UI/BossBanquetArrival.gd"): child._process(3.0)
		var valid: bool = flow.order_manager.banquet_active and flow.order_manager.banquet_total == 7 and flow.order_manager.customers.size() == 3
		print("BOSS BANQUET PLAYTEST READY: ", valid)
		paused = false
		quit(0 if valid else 1)
