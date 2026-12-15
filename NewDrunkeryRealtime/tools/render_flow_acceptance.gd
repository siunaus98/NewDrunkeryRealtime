extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const OUTPUT: String = "res://../_artifact_work/visual_acceptance/"
var failures: Array[String] = []
var checks: int = 0
var main: Node
var flow: Node

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func capture(label: String, cards: bool = true) -> void:
	for frame: int in range(8):
		await process_frame
	if cards:
		var overlay: Node = flow.overlay_controller
		var viewport_rect: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
		check(viewport_rect.encloses(overlay.overlay_panel.get_global_rect()), label + ": panel remains in viewport")
		check(overlay.overlay_panel.get_global_rect().encloses(overlay.overlay_hint_label.get_global_rect()), label + ": hints remain in panel")
		var bounds: Rect2 = overlay.cards_scroll.get_global_rect()
		for panel: Panel in overlay.get_blessing_card_panels():
			if panel.visible:
				check(panel.get_global_rect().position.x >= bounds.position.x - 1 and panel.get_global_rect().end.x <= bounds.end.x + 1, label + ": cards fit horizontal scroll area")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUTPUT + label + ".png") == OK, label + ": screenshot saved")

func press_key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	stop_ticks(main)
	flow = main.get_node("LevelFlowController")
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.hide_toast()
	flow.input_release_guard_active = false
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.content_scale_size = Vector2i(1920, 1080)
		root.size = size
		var suffix: String = "_%d" % size.x
		flow.progression_state.reset(12, 0, 742)
		flow.blessing_select_controller.clear_state()
		flow.progression_state.add_blessing_points(2)
		flow._enter_blessing_select()
		await capture("blessings" + suffix)
		flow._close_blessing_select()
		flow.progression_state.queue_skill_upgrade_for_completed_day(1)
		flow._enter_blessing_select()
		await capture("small_upgrade" + suffix)
		check(not flow.overlay_controller.get_blessing_timer_bar_frame().visible, "Skill selection has no obsolete countdown frame")
		flow._confirm_selected_skill_upgrade()
		flow.progression_state.queue_skill_upgrade_for_completed_day(3)
		flow._enter_blessing_select()
		await capture("big_upgrade" + suffix)
		flow._confirm_selected_skill_upgrade()
		flow.progression_state.apply_snapshot({"menu_non_drink_ids": [Items.DISH_CRISP_PLATE_ID, Items.DISH_SAND_POTATO_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_FOWL_POT_ID, Items.DISH_QINGMEI_SWEET_BOWL_ID]})
		var offers: Array[StringName] = [Items.DISH_GOLDEN_FLATBREAD_ID]
		flow.progression_state.restore_menu_offer(offers, &"non_drink")
		flow._open_menu_dish_overlay()
		var menu: Node = flow.menu_dish_select_controller
		menu.move_selection(1)
		menu.handle_primary_action()
		menu.handle_primary_action()
		await capture("menu_replacement" + suffix)
		flow._close_blessing_select()
		flow.progression_state.events.reset()
		flow.progression_state.day_index = 1
		flow.progression_state.events.night_index = 1
		flow.progression_state.events.event_id = &"prankster"
		flow.night_event_controller.spawned_night = -1
		flow.night_event_controller.refresh_night()
		flow.night_event_controller.open_dialogue(&"prankster")
		await capture("night_event" + suffix, false)
		flow.night_event_controller.close_dialogue()
		main._open_blessings_from_pause()
		main.run_effects_panel._select(1)
		await capture("effects" + suffix, false)
		main.run_effects_panel.close()
	flow.progression_state.reset(12, 0, 742)
	flow.blessing_select_controller.clear_state()
	flow.skill_upgrade_select_controller.clear_state()
	flow.progression_state.add_blessing_points(2)
	flow.progression_state.queue_skill_upgrade_for_completed_day(1)
	flow.input_release_guard_active = false
	flow._enter_blessing_select()
	await press_key(KEY_D)
	check(flow.skill_upgrade_select_controller.selected_index == 1, "Viewport key event moves the skill selection")
	await press_key(KEY_L)
	check(flow.progression_state.get_skill_refreshes() == 2, "Viewport key event refreshes the selected skill")
	await press_key(KEY_K)
	check(flow.active_skill_upgrade_kind == &"" and not paused, "Viewport cancel closes and resumes the game")
	flow._enter_blessing_select()
	var selected_id: StringName = StringName(flow.skill_upgrade_select_controller.get_selected().get("id", &""))
	await press_key(KEY_SPACE)
	check(not flow.progression_state.has_pending_skill_upgrade() and flow.progression_state.small_skill_variant == selected_id, "Viewport confirmation commits the skill reward")
	flow._enter_blessing_select()
	await press_key(KEY_SPACE)
	check(flow.progression_state.get_blessing_points() == 1 and paused, "Viewport confirmation advances to the next blessing")
	await press_key(KEY_K)
	check(flow.run_context.state == Context.LevelState.NIGHT_REST and not paused, "Viewport cancel exits the remaining blessing without spending it")
	print("FLOW VISUAL ACCEPTANCE: %d checks, %d failures" % [checks, failures.size()])
	main.queue_free()
	paused = false
	await process_frame
	quit(0 if failures.is_empty() else 1)
