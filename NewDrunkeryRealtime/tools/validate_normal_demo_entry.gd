extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func run() -> void:
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await process_frame
	check(title.current_mode == title.ScreenMode.TITLE, "Normal launch opens the title")
	var menu_titles: Array[String] = []
	for button: Button in title.title_menu_buttons: menu_titles.append(button.text)
	check(menu_titles == ["开始", "图鉴", "教学模式", "说明书", "设置", "结束"], "Title contains production actions without temporary BOSS test entries")
	var version_label: Label = title.find_child("VersionLabel", true, false) as Label
	check(version_label != null and version_label.text == "版本 " + String(ProjectSettings.get_setting("application/config/version", "dev")), "Title displays the project version")
	title._show_prepare()
	var profile: Dictionary = title.starting_profile
	check(profile.max_health == 100 and profile.move_speed == 336 and profile.attack_damage == 100 and profile.dash_cooldown == 0.5 and profile.magic_max == 10, "Character select HUD uses current player attributes")
	for field: String in ["max_health", "move_speed", "attack_damage", "magic_max"]:
		check(title.stat_value_labels[field].text == str(int(profile[field])), "Character stat label displays " + field)
	check(title.prepare_root.find_child("LuckyDicePassive", true, false) != null, "Character select advertises the implemented lucky dice passive")
	var abilities: Node = title.prepare_root.find_child("StartingAbilities", true, false)
	check(abilities != null, "Character select has starting abilities")
	if abilities != null:
		for action: String in ["dash", "skill_small", "skill_big"]:
			check(abilities.has_node(action + "Card"), "Character select includes ability: " + action)
	title._start_run()
	for frame in range(5):
		await process_frame
	var main: Node = current_scene
	stop_ticks(main)
	paused = false
	var refs: Node = main.get_node("LevelRefs")
	for station_path: NodePath in refs.station_paths:
		check(refs.get_node_or_null(station_path) != null, "Registered facility path resolves: " + str(station_path))
	check(refs.get_station_nodes().size() == refs.station_paths.size(), "All registered facilities remain discoverable")
	check(refs.get_serving_counter() != null, "Serving counter reference resolves after scene migration")
	var flow: Node = main.get_node("LevelFlowController")
	var actor: Node = main.get_node("Player")
	for field: String in ["max_health", "move_speed", "attack_damage", "dash_cooldown", "dash_magic_cost", "small_skill_magic_cost", "small_skill_cooldown", "small_skill_speed_multiplier", "small_skill_speed_duration", "big_skill_buff_duration"]:
		check(profile[field] == actor.get(field), "Character select matches spawned player: " + field)
	check(profile.magic_max == flow.magic_max, "Character select matches run mana capacity")
	var state: RefCounted = flow.progression_state
	check(main.get_node("AssemblyStation").clean_plates == 3 and main.get_node("PlateSink").clean_plates == 0, "Normal title entry starts with exactly three plates at assembly")
	check(state.day_index == 0 and state.gold == 100 and state.level == 1 and state.xp == 0, "Fresh day one starts with normal 100 gold and no bonus XP")
	check(state.get_owned_blessing_ids().is_empty() and state.blessing_points == 0, "Fresh run has no test blessings or free blessing points")
	check(actor.skill_controller.ultimate_energy == 0, "Title entry does not fill ultimate energy")
	check(not bool(main.run_setup.get("start_ultimate_full", true)), "Run setup has no full-ultimate override")
	check(not main.run_setup.has("innate_passive_id"), "Fresh run does not select an unimplemented innate passive")
	check(actor.lucky_dice.is_enabled(), "Chi Baobao automatically owns lucky dice without choosing a passive")
	check(state.events.PLAYTEST_BATCH == 0 and flow.night_event_controller._night_event_ids().is_empty(), "First night does not spawn all test NPCs")
	check(not flow.overlay_controller.debug_label.visible and not actor.show_item_push_debug and not actor.show_interaction_range, "Normal UI hides debug overlays")
	check(flow.get_patience_speed_playtest_multiplier() == 1.0, "Patience uses normal speed")
	check(flow.test_start_day_index == -1, "No forced test day")
	for day in range(7):
		state.day_index = day
		flow._refresh_order_groups_for_current_day()
		check(not flow.order_groups.is_empty(), "Day %d offers an order group" % (day + 1))
		if flow.order_groups.is_empty():
			continue
		var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
		var expected_service: float = 180
		check(float(group.get("prepare_duration", flow.prepare_phase_duration)) == 60 and float(group.get("service_duration", flow.service_phase_duration)) == expected_service, "Day %d uses the agreed sixty-second preparation and three-minute normal service" % (day + 1))
		if day == 0:
			check(group.boss_enhanced_map_mechanism_id == &"", "Normal day one does not force a boss")
		if day == 3:
			check(group.boss_enhanced_map_mechanism_id == state.get_map_mechanism_order()[0], "Day four preserves the scheduled small boss")
		if day == 6:
			check(group.final_boss and group.boss_enhanced_map_mechanism_id == &"monitor", "Day seven preserves the final boss")
	state.day_index = 1
	flow.night_event_controller.refresh_night()
	await process_frame
	check(flow.night_event_controller._night_event_ids().size() == 1, "Following night uses a single normal random event")
	var item: Node = load("res://Scenes/Restaurant/loose_item.tscn").instantiate()
	main.add_child(item)
	check(not item.show_interaction_debug, "Loose items hide debug geometry by default")
	main.queue_free()
	await process_frame
	print("NORMAL DEMO ENTRY: %d failures; real title entry, resources, ultimate, events, timers, day-four/day-seven bosses and debug defaults" % failures.size())
	quit(0 if failures.is_empty() else 1)
