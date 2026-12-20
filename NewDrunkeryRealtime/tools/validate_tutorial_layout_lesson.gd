extends SceneTree

var main: Node
var actor: Node
var tutorial: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error(text)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func settle(frames: int = 4) -> void:
	for frame in range(frames): await process_frame

func tap(action: StringName) -> void:
	actor.window_input_focused = true
	actor.set_process(true)
	await settle(2)
	Input.action_press(action)
	await settle(2)
	Input.action_release(action)
	await settle(2)
	actor.set_process(false)
	tutorial._update_objectives()

func enter() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.pressed = true
	root.push_input(event)
	event = InputEventKey.new()
	event.keycode = KEY_ENTER
	root.push_input(event)
	await settle()

func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless": return
	tutorial._update_highlights()
	for frame in range(3):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/tutorial_layout_lesson"))
	root.get_texture().get_image().save_png("res://../_artifact_work/tutorial_layout_lesson/%s.png" % name)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 2})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle(10)
	paused = false
	stop_ticks(main)
	actor = main.get_node("Player")
	tutorial = main.get_node("TutorialController")
	check(tutorial.info_button.text.contains("Enter"), "Dialogue explicitly identifies Enter")
	check(tutorial.info_button.size.x < tutorial.lesson_body.size.x * .4, "Dialogue advance button remains compact")
	check(root.get_visible_rect().encloses(tutorial.actions.get_global_rect()), "Top-right controls fit viewport")
	check(tutorial.previous_button.get_parent() == tutorial.actions and is_equal_approx(tutorial.actions.get_global_rect().end.x, root.get_visible_rect().end.x - 26), "Previous lesson belongs to the toolbar anchored at the screen's right edge")
	for child: Control in tutorial.actions.get_children():
		if child is Button: check(child.size.y >= 52 and child.get_theme_font_size("font_size") >= 23, "Top-right button has readable font and hit area")
	await capture("intro")
	check(tutorial.lesson_body.text.contains("K 搬起"), "Third lesson begins with facility pickup before later cabinets are introduced")
	var table: Node2D = main.get_node("TutorialPrepTableA")
	actor.global_position = table.global_position + Vector2(-94, -48)
	actor.aim_direction = Vector2.RIGHT
	actor.window_input_focused = true
	actor._process(.016)
	await tap(&"interact")
	check(actor.get_carried_facility_node() == table and tutorial.events.has(&"layout_pickup"), "K picks up the highlighted table through player input")
	check(tutorial.lesson_body.text.contains("L 可以转向") and tutorial.lesson_body.text.contains("不用试"), "Rotation is explained as optional after pickup")
	check(tutorial.lesson_body.text.contains("K 放下") and tutorial.lesson_body.text.contains("白天"), "Placement and daytime carrying rules remain explained")
	await capture("carrying")
	await tap(&"interact")
	check(not actor.is_carrying_facility() and table.position == tutorial.CONTINUOUS_LAYOUT.TutorialPrepTableA, "K places the table back in its original cell without moving")
	check(not tutorial.events.has(&"layout_rotate") and is_zero_approx(table.rotation), "No rotation is required to proceed")
	check(not tutorial.ready_to_advance and tutorial.lesson_body.text.contains("第4段"), "Layout practice leads to roasting without bypassing cooking objectives")
	var items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
	actor.pick_up_item(items.RICE_ID, items.get_item_texture(items.RICE_ID), items.PROCESS_STATE_ROAST_WELL)
	tutorial._update_objectives()
	check(table.receive_item_from_player(actor), "Roast can be stored on the original table")
	actor.pick_up_item(items.SEASONING_BOX_ID, items.get_item_texture(items.SEASONING_BOX_ID))
	tutorial._update_objectives()
	check(main.get_node("TutorialPrepTableB").receive_item_from_player(actor), "Seasoning can be stored on second table")
	tutorial.events.erase(&"layout_place")
	tutorial._update_objectives()
	check(tutorial.ready_to_advance and not tutorial.events.has(&"layout_rotate"), "Cooking plus pickup completes the lesson with no rotation or placement milestone")
	await capture("placed")
	tutorial._reset_practice()
	await settle(4)
	stop_ticks(main)
	check(table.position == tutorial.CONTINUOUS_LAYOUT.TutorialPrepTableA and is_zero_approx(table.rotation) and int(table.get_meta("facility_quarter_turn", -1)) == 0, "Retry restores table position, angle and orientation metadata")
	check(not tutorial.events.has(&"layout_pickup") and not tutorial.events.has(&"layout_rotate") and not tutorial.events.has(&"layout_place"), "Retry clears layout progress")
	# The larger toolbar must clear the teaching highlights, orders and meters.
	for chapter in [1, tutorial.COMBAT, tutorial.SKILLS, tutorial.BOSS]:
		tutorial.step = chapter
		tutorial._reset_practice()
		if chapter == 1: await enter()
		await settle(4)
		stop_ticks(main)
		var status: Node = main.get_node("RunStatusHud")
		var orders: Node = main.get_node("OrderHud")
		orders._relayout_cards(true)
		for card: Control in orders.order_cards.values():
			check(not card.get_global_rect().intersects(tutorial.previous_button.get_global_rect()), "Previous lesson button clears order cards")
		for meter: Control in [status.reputation_panel, status.magic_panel]:
			if meter.visible: check(not tutorial.actions.get_global_rect().intersects(meter.get_global_rect()), "Expanded toolbar clears the visible meter in chapter %d" % chapter)
		check(root.get_visible_rect().encloses(tutorial.actions.get_global_rect()) and root.get_visible_rect().encloses(tutorial.panel.get_global_rect()), "Dialogue and toolbar fit in chapter %d" % chapter)
		if chapter == 1: await capture("service_clock")
		if chapter == tutorial.SKILLS: await capture("skill_meter")
	print("TUTORIAL LAYOUT LESSON: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)
