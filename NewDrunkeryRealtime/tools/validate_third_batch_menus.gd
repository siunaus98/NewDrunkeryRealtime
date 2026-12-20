extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
const OUTPUT := "res://../_artifact_work/batch3/"
var failures: Array[String] = []
var checks := 0
var main: Node
var flow: Node
var menu: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for _frame in range(10): await process_frame

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): stop(child)

func key(code: Key, pressed := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event)
	await process_frame

func tap(code: Key) -> void:
	await key(code)
	await key(code, false)
	await settle()

func capture(label: String) -> void:
	await settle()
	var overlay: Node = flow.overlay_controller
	overlay.transition_layer.hide()
	overlay.hide_toast()
	await settle()
	var rect: Rect2 = overlay.overlay_panel.get_global_rect()
	check(root.get_visible_rect().encloses(rect), label + ": overlay in viewport")
	if is_instance_valid(menu.confirmation_panel):
		check(rect.encloses(menu.confirmation_panel.get_global_rect()), label + ": small confirmation stays inside overlay")
		var col: int = 0
		var selected: int = menu.pending_offer_index
		var row: Control = menu.menu_row_controls[col][selected]
		check(absf(menu.confirmation_panel.get_global_rect().end.y - row.get_global_rect().position.y) < 40, "Confirmation hugs the selected row")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUTPUT + label + ".png") == OK, "Saved " + label)

func open_offer(replace := false) -> void:
	flow.progression_state.reset(12, 4, 543)
	if replace:
		flow.progression_state.apply_snapshot({"menu_non_drink_ids": [Items.DISH_CRISP_PLATE_ID, Items.DISH_SAND_POTATO_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_FOWL_POT_ID, Items.DISH_QINGMEI_SWEET_BOWL_ID]})
	var offers: Array[StringName] = [Items.DISH_GOLDEN_FLATBREAD_ID, Items.DISH_SUNRISE_BANQUET_ID, Items.DISH_OASIS_HOTPOT_ID]
	flow.progression_state.restore_menu_offer(offers, &"non_drink")
	flow.input_release_guard_active = false
	flow._open_menu_dish_overlay(false)
	await settle()

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	menu = flow.menu_dish_select_controller
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.hide_toast()
	for viewport: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = viewport
		await open_offer()
		var before: Array = flow.progression_state.get_menu_dish_ids()
		await key(KEY_SPACE)
		await settle()
		check(menu.has_pending_selection() and menu.confirm_needs_release, "First Space opens confirmation without commitment")
		check(is_instance_valid(menu.confirmation_panel), "Confirmation is next to selected dish")
		await key(KEY_SPACE, true, true)
		await key(KEY_SPACE)
		check(flow.progression_state.get_menu_dish_ids() == before, "Held, repeated and echoed Space cannot commit")
		await capture("menu_confirm_%d" % viewport.x)
		await key(KEY_SPACE, false)
		await tap(KEY_SPACE)
		check(Items.DISH_GOLDEN_FLATBREAD_ID in flow.progression_state.unlocked_dish_ids, "Second distinct Space learns selected dish")
		check(flow.progression_state.get_menu_dish_ids() == before, "Learning a recipe leaves the active menu unchanged")
		check(not menu.has_pending_selection(), "Commit removes local confirmation state")
		var planner: Node = flow.daily_menu_planner
		check(is_instance_valid(planner) and planner.visible, "After learning, the daily menu planner opens")
		check(planner.available.size() == before.size() + 1, "Menu library contains learned and initial recipes")
		await capture("daily_menu_%d" % viewport.x)
		flow._enter_night_rest()
		flow.progression_state.reset(12, 1, 544)
		flow.input_release_guard_active = false
		flow._begin_post_result_menu_updates()
		await settle()
		await tap(KEY_SPACE)
		await tap(KEY_SPACE)
		check(flow.post_result_menu_update_step == 2, "Two Space presses advance drink selection to dish")
		await tap(KEY_K)
		check(flow.post_result_menu_update_step == 1 and flow.progression_state.has_pending_drink_offer(), "K on dish page returns to drink page")
		flow._enter_night_rest()
		flow.progression_state.add_blessing_points(2)
		flow.blessing_select_controller.clear_state()
		flow._enter_blessing_select()
		flow.input_release_guard_active = false
		var selector: Node = flow.blessing_select_controller
		var options: Array = selector.blessing_options.duplicate(true)
		var refreshes: int = flow.progression_state.get_blessing_refreshes()
		await capture("blessing_brief_%d" % viewport.x)
		await tap(KEY_TAB)
		check(selector.detailed_descriptions and selector.blessing_options == options, "TAB changes only description mode")
		check(flow.progression_state.get_blessing_refreshes() == refreshes, "Description toggle does not spend refreshes")
		await capture("blessing_detail_%d" % viewport.x)
		selector.description_toggle.pressed.emit()
		check(not selector.detailed_descriptions, "Mouse toggle returns to brief mode")
		flow._close_blessing_select()
		check(not selector.description_toggle.visible, "Mode toggle disappears outside blessing selection")
	check(Blessings.create_default_blessings().all(func(data: Dictionary) -> bool: return not Blessings.get_description(data).is_empty()), "Every current blessing has an authored summary")
	flow._enter_night_rest()
	main.run_effects_panel.open_effects(main)
	main.run_effects_panel._select(1)
	check(main.run_effects_panel.description_toggle.visible, "Owned blessings expose the same description mode")
	await tap(KEY_TAB)
	check(main.run_effects_panel.detailed_descriptions, "TAB also toggles owned-blessing details")
	main.run_effects_panel._select(0)
	check(not main.run_effects_panel.description_toggle.visible, "Skills do not show the blessing-only mode toggle")
	main.run_effects_panel.close()
	for data: Dictionary in Blessings.create_default_blessings():
		check(not Blessings.get_description(data).is_empty() and not Blessings.get_description(data, true).is_empty(), "Brief and detailed description: " + String(data.title))
	main.queue_free()
	paused = false
	await process_frame
	print("THIRD BATCH MENUS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
