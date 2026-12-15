extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(24): await process_frame

func press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)

func capture(file_name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var path := "res://../artifacts/boss_playtest_panel"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	root.get_texture().get_image().save_png(path + "/" + file_name + ".png")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1920, 1080)
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await settle()
	check(title.title_menu_buttons[5].text == "BOSS测试", "Normal title exposes test entry without command-line flags")
	await capture("title")
	title._set_title_menu_selection(5)
	press(&"ui_confirm")
	await settle()
	check(title.boss_test_panel.visible and not title.title_root.visible, "Title keyboard confirmation opens in-game panel")
	for button: Button in title.boss_test_panel.buttons:
		check(root.get_visible_rect().encloses(button.get_global_rect()), "Test selection stays within the viewport")
	await capture("selection")
	press(&"move_down")
	check(title.boss_test_panel.selected == 1, "Keyboard changes test selection")
	press(&"ui_cancel")
	check(not title.boss_test_panel.visible and title.title_root.visible, "Escape closes panel without quitting game")
	for day: int in [3, 6]:
		title = current_scene
		title.title_menu_buttons[5].pressed.emit()
		title.boss_test_panel.buttons[0 if day == 3 else 1].pressed.emit()
		await settle()
		var main: Node = current_scene
		var flow: Node = main.get_node("LevelFlowController")
		check(main.has_node("BossBanquetPlaytest"), "Menu starts the dedicated in-game test session")
		check(flow.progression_state.day_index == day and flow.progression_state.gold == 1000, "Selected test day and resources are applied")
		check(flow.banquet_transition_active, "Real banquet entry animation runs")
		for child: Node in flow.get_children():
			if child.get_script() == load("res://Scripts/UI/BossBanquetArrival.gd"): child._process(3.0)
		await settle()
		check(flow.order_manager.banquet_active, "Entry transition leads to active banquet")
		for frame in range(4): await physics_frame
		var boss_ingredient := Items.MONITOR_TENDERLOIN_ID if day == 6 else Items.SCORPION_CLAW_ID
		var supplies := get_nodes_in_group("loose_items").filter(func(item: Node) -> bool: return item.get_item_id() == boss_ingredient)
		check(supplies.size() == 2, "BOSS test supplies two real ingredients instead of inaccessible storage stock")
		if not supplies.is_empty():
			check(supplies[0].global_position.distance_to(flow.player.global_position) < 280, "BOSS supplies appear near the player")
			check(supplies[0].take_item_to_player(flow.player) and flow.player.get_held_item_id() == boss_ingredient, "Supplied BOSS ingredient can actually be picked up")
			flow.player.clear_held_item()
		check(flow.order_manager.banquet_total == (7 if day == 3 else 10), "Correct finite course count")
		check(flow.order_manager.customers.size() == (3 if day == 3 else 5), "Correct active guest count")
		check(not paused and not flow.banquet_transition_active, "Input is released after arrival")
		check(not flow.battle_manager.wave_active, "Focused test has no combat spawns")
		check(flow.progression_state.get_menu_dish_ids().any(func(id: StringName) -> bool: return Items.is_dessert(id)), "Test menu includes dessert for recovery testing")
		check(main.has_node("BossTestControls"), "Restart and return controls are present")
		await capture("day_" + str(day + 1))
		if day == 3:
			main.get_node("BossBanquetPlaytest")._navigate(true)
			await settle()
			main = current_scene
			flow = main.get_node("LevelFlowController")
			check(flow.progression_state.day_index == 3 and flow.banquet_transition_active, "Restart creates a fresh same-day test including entry animation")
		main.get_node("BossBanquetPlaytest")._navigate(false)
		await settle()
		check(current_scene.get_script() == load("res://Scripts/UI/GameStartController.gd") and not paused, "Return control restores active main menu")
		check(not has_meta("run_setup"), "Test configuration is cleared on return")
	current_scene._start_run()
	await settle()
	check(not current_scene.has_node("BossBanquetPlaytest"), "Normal start does not activate test session")
	check(current_scene.get_node("LevelFlowController").progression_state.day_index == 0, "Normal run still starts on day one")
	var normal_flow: Node = current_scene.get_node("LevelFlowController")
	normal_flow.input_release_guard_active = false
	normal_flow.day_transition_active = false
	normal_flow.overlay_controller.set_transition_visible(false)
	normal_flow.progression_state.modifiers.resolved_global_day = 0
	normal_flow.handle_night_rest_interaction(&"task_book")
	await settle()
	check(current_scene.start_day_button.visible, "Normal assembly menu exposes start-business button")
	current_scene.start_day_button.pressed.emit()
	await settle()
	check(normal_flow.daily_menu_planner.confirm_open, "Normal start follows current menu confirmation flow")
	normal_flow.daily_menu_planner._mouse_commit()
	await settle()
	check(normal_flow.get_current_level_state() == Context.LevelState.ORDER_GROUP_SELECT, "Confirmed normal menu enters difficulty selection")
	current_scene.queue_free()
	await process_frame
	paused = false
	title = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await settle()
	title._start_tutorial()
	await settle()
	check(current_scene.has_node("TutorialController") and not current_scene.has_node("BossBanquetPlaytest"), "Tutorial remains separate from BOSS tests")
	current_scene.get_node("TutorialController")._leave()
	await settle()
	check(current_scene.get_script() == load("res://Scripts/UI/GameStartController.gd"), "Tutorial still returns to the normal main menu")
	current_scene.queue_free()
	await process_frame
	paused = false
	print("BOSS PLAYTEST PANEL: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
