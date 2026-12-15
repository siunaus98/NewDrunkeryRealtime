extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks := 0
var main: Node

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
func settle() -> void:
	for frame in range(6): await process_frame
func capture(file_name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../_artifact_work/" + file_name + ".png")
func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.content_scale_size = Vector2i(1920, 1080)
	root.size = Vector2i(1920, 1080)
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await settle()
	title._start_tutorial()
	await settle()
	main = current_scene
	check(main.has_node("TutorialController") and main.get_node("TutorialController").step == 0, "Tutorial entry skips selector and starts step one")
	check(not main.start_day_button.visible, "Tutorial never displays business shortcut")
	main.get_node("TutorialController")._leave()
	await settle()
	check(current_scene.get_script() == load("res://Scripts/UI/GameStartController.gd"), "Tutorial exit returns to title")
	current_scene._start_run()
	await settle()
	main = current_scene
	var flow: Node = main.level_flow_controller
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.hide_toast()
	flow._enter_night_rest()
	await settle()
	check(not main.start_day_button.visible, "Closed assembly menu hides start button")
	var hud: Node = main.get_node("RunStatusHud")
	for slot: Control in [hud.action_slot_dash, hud.skill_slot_small, hud.skill_slot_big]:
		check(slot.skill_icon.get_rect().get_center().is_equal_approx(slot.get_icon_center()), "Icon artwork shares cooldown ring centre")
		slot.size.x += 18
		await settle()
		check(slot.skill_icon.get_rect().get_center().is_equal_approx(slot.get_icon_center()), "Artwork stays concentric after resize")
		slot.size = slot.slot_size
	flow.set_process(false)
	hud.set_process(false)
	hud.skill_bar_root.show()
	for slot: Control in [hud.action_slot_dash, hud.skill_slot_small, hud.skill_slot_big]: slot.show()
	hud.action_slot_dash.set_slot_state(.65, .2)
	hud.skill_slot_small.set_slot_state(.4, 2)
	await capture("skill_rings_aligned")
	flow.set_process(true)
	hud.set_process(true)
	check(main.get_node("AssemblyStation").interact_with_player(main.player), "K interaction opens assembly menu")
	await settle()
	check(paused and main.start_day_button.visible, "Start button appears in paused assembly menu")
	check(main.start_day_button.can_process(), "Mouse button remains active while menu pauses game")
	check(main.start_day_keycap.get_child(0).text == "L", "Separate L keycap labels start shortcut")
	check(root.get_visible_rect().encloses(main.start_day_button.get_global_rect()), "Start button fits viewport")
	await capture("assembly_start_button")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = main.start_day_button.get_global_rect().get_center()
	click.global_position = click.position
	click.pressed = true
	root.push_input(click)
	click = click.duplicate()
	click.pressed = false
	root.push_input(click)
	await settle()
	check(flow.get_current_level_state() == Context.LevelState.ORDER_GROUP_SELECT, "Mouse click works while the game is paused")
	flow._enter_night_rest()
	flow.progression_state.pending_menu_offer_ids.clear()
	flow.progression_state.pending_menu_offer_kind = &""
	flow.handle_night_rest_interaction(&"task_book")
	await settle()
	flow.menu_dish_select_controller.pending_offer_index = 0
	await settle()
	check(not main.start_day_button.visible, "Unconfirmed menu selection hides business shortcut")
	flow.menu_dish_select_controller.cancel_pending_selection()
	await settle()
	check(main.start_day_button.visible, "Canceling pending selection restores shortcut")
	var press := InputEventKey.new()
	press.keycode = KEY_L
	press.pressed = true
	root.push_input(press)
	await settle()
	check(flow.get_current_level_state() == Context.LevelState.ORDER_GROUP_SELECT and not main.start_day_button.visible, "L opens business difficulty and hides shortcut")
	await settle()
	var first_card: Panel = flow.order_group_select_controller.blessing_card_panels[0]
	check(first_card.size.is_equal_approx(Vector2(480, 540)), "Day-one difficulty card uses normal three-card dimensions")
	await capture("first_day_difficulty_compact")
	flow._enter_night_rest()
	flow.handle_night_rest_interaction(&"task_book")
	await settle()
	main.start_day_button.pressed.emit()
	await settle()
	check(flow.get_current_level_state() == Context.LevelState.ORDER_GROUP_SELECT, "Mouse start action matches L shortcut")
	flow._open_menu_dish_overlay(true)
	await settle()
	check(not main.start_day_button.visible, "Mandatory post-day menu cannot start business early")
	flow._enter_night_rest()
	main.queue_free()
	await process_frame
	paused = false
	print("ENTRY START AND SKILL UI: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
