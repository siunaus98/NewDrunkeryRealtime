extends Node

## Explicit opt-in from the title test panel; normal run setup is unchanged.
const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")
var test_day := 3
var navigation_started := false

func start(main: Node, requested_day: int) -> void:
	test_day = 6 if requested_day == 6 else 3
	var tree := get_tree()
	for frame in range(5): await tree.process_frame
	var flow: Node = main.get_node("LevelFlowController")
	flow.day_transition_active = false
	flow.input_release_guard_active = false
	flow.progression_state.reset(1000, test_day, 20261215)
	flow.progression_state.unlock_dishes(Items.get_all_dish_ids())
	flow.progression_state.modifiers.resolved_global_day = test_day
	flow.progression_state._set_map_mechanism_order([&"scarab", &"quicksand", &"sandstorm", &"monitor"])
	flow._refresh_order_groups_for_current_day()
	# Resolve BOSS locked courses first, then include a dessert in this test menu.
	var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	for id: StringName in Items.get_all_dish_ids():
		if Items.is_dessert(id) and Items.get_dish_difficulty(id) == 2:
			flow.progression_state.menu_non_drink_ids.append(id)
			break
	flow.progression_state._sync_legacy_menu_ids()
	flow.run_context.initialize(group, 100)
	flow.storage_manager.fill_test_stock(30)
	flow._sync_storage_cabinets_to_current_menu()
	flow._sync_kitchen_unlocks_to_current_menu()
	flow._sync_serving_counters_to_day()
	flow._sync_barrel_serving_bonus()
	flow._sync_support_facility_bonuses()
	flow._stop_map_mechanisms()
	flow.battle_manager.reset_runtime_state()
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.set_overlay_visible(false)
	flow.overlay_controller.hide_toast()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 0
	flow.prepare_time_remaining = 0
	flow.service_started = true
	flow.player.teleport_to_safe_position(Vector2(2304, 1600))
	# Boss ingredients have no usable cabinet. Supply actual loose ingredients
	# beside the player, after clearing battle drops, so they can be picked up.
	var boss_ingredient := Items.MONITOR_TENDERLOIN_ID if test_day == 6 else Items.SCORPION_CLAW_ID
	var supplies: Array[StringName] = [boss_ingredient, boss_ingredient]
	preload("res://Scripts/Battle/DropSpawnPlacement.gd").spawn_batch(
		flow.level_refs.get_runtime_root(), supplies, Vector2(2440, 1600),
		flow.level_refs.get_prototype_map().get_kitchen_zone_bounds())
	flow.player.skill_controller.finish_night_practice()
	flow.player.skill_controller.ultimate_energy = 0.0
	flow.magic_current = flow.magic_max
	flow.magic_regen_remaining = flow.get_effective_magic_regen_interval()
	flow.progression_state.freeze_popular_dishes()
	flow._update_run_status_hud()
	flow.night_event_controller.sync_presence()
	AudioCue.play_music(&"boss")
	_build_test_controls(main)
	tree.paused = false
	flow._arrive_special_guest()
	print("IN-GAME BOSS PLAYTEST: day ", test_day + 1)

func _build_test_controls(main: Node) -> void:
	var layer := CanvasLayer.new()
	layer.name = "BossTestControls"
	layer.layer = 105
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	main.add_child(layer)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	margin.offset_left = -320
	margin.offset_right = 320
	margin.offset_top = -76
	margin.offset_bottom = -18
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	var label := Label.new()
	label.text = "第%d日宴会测试" % (test_day + 1)
	label.add_theme_font_size_override("font_size", 22)
	row.add_child(label)
	for title: String in ["重新测试", "返回主菜单"]:
		var button := Button.new()
		button.text = title
		button.custom_minimum_size = Vector2(150, 48)
		button.add_theme_font_size_override("font_size", 22)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_stylebox_override("normal", preload("res://Scripts/UI/AtelierStyle.gd").panel())
		button.pressed.connect(_navigate.bind(title == "重新测试"))
		row.add_child(button)

func _navigate(restart: bool) -> void:
	if navigation_started: return
	navigation_started = true
	AudioCue.play_ui()
	get_tree().paused = false
	if restart:
		get_tree().set_meta("run_setup", {"boss_banquet_test_day": test_day,
			"small_skill_variant": &"rush_order", "big_skill_variant": &"steady_pot"})
		get_tree().change_scene_to_file("res://Scenes/Main/main.tscn")
	else:
		if get_tree().has_meta("run_setup"): get_tree().remove_meta("run_setup")
		get_tree().change_scene_to_file("res://Scenes/Main/game_start.tscn")
