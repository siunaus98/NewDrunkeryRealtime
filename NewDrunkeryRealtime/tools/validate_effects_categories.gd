extends SceneTree

var checks := 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func settle() -> void:
	for frame in range(4): await process_frame

func click(button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await settle()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)
	await settle()

func labels(node: Node) -> String:
	var text := String(node.text) if node is Label else ""
	for child: Node in node.get_children(): text += labels(child)
	return text

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	paused = false
	var panel: Node = main.run_effects_panel
	var state: RefCounted = main.level_flow_controller.progression_state
	var player: Node = main.player
	state.reset(12, 0, 501)
	player.blessing_controller.reset_run()
	var no_blessings: Array[StringName] = []
	player.blessing_controller.set_owned_blessings(no_blessings)
	player.reset_temporary_state()
	panel.open_effects(main)
	await settle()
	check(panel.CATEGORIES == ["技能", "祝福", "额外效果"] and panel.tabs.size() == 3, "Three fixed categories")
	check(panel.entries(1).is_empty() and panel.entries(2).is_empty(), "Fresh run has empty blessings and extra effects")
	for index in [1, 2, 0, 2, 1]:
		await click(panel.tabs[index])
		check(panel.category == index and panel.tabs.all(func(button: Button) -> bool: return not button.disabled and button.visible), "Real mouse click opens even empty category " + str(index))
		if index > 0: check(panel.list.get_child_count() == 1 and labels(panel.list).contains("暂无"), "Empty category displays its placeholder")
	await key(KEY_E)
	check(panel.category == 2, "Keyboard enters empty extra effects")
	await key(KEY_E)
	check(panel.category == 0, "Keyboard wraps across fixed categories")
	state.add_blessing(&"blessing_001")
	state.add_forged_attribute({"attribute_id":&"attack_damage", "fixed":25})
	state.events.max_health_penalty = 10
	state.events.temporary_debuff = {"key":&"move", "multiplier":.8}
	state.events.temporary_debuff_until_day = 2
	player.blessing_controller.timers["serve_move"] = 3.5
	player.combat_controller.revive_immunity_remaining = .8
	preload("res://Scripts/Facilities/FacilityControlEffect.gd").attach(player, 0, 0, .8, 0, true)
	preload("res://Scripts/Facilities/FacilityControlEffect.gd").attach(player, 0, 0, .5, 4.2)
	var effects: Array = panel.entries(2)
	check(effects.any(func(row: Dictionary) -> bool: return row.title.contains("锻造")), "Extra effects includes permanent forge")
	check(effects.any(func(row: Dictionary) -> bool: return row.title == "恶魔契约" and row.text.contains("-10")), "Extra effects includes permanent penalty")
	check(effects.any(func(row: Dictionary) -> bool: return row.duration == "至第 3 天结束"), "Day-limited penalty retains its expiry")
	check(effects.any(func(row: Dictionary) -> bool: return row.title == "满足笑容" and row.duration == "余 3.5 秒"), "Short buff shows remaining seconds")
	check(effects.any(func(row: Dictionary) -> bool: return row.title == "苏醒保护" and row.duration == "余 0.8 秒"), "Temporary protection shows remaining seconds")
	check(effects.any(func(row: Dictionary) -> bool: return row.title == "临时减速" and row.duration == "余 4.2 秒") and effects.any(func(row: Dictionary) -> bool: return row.title == "陷阱减速" and row.duration == "本局"), "Permanent slow cannot conceal temporary slow expiration")
	check(panel.entries(1).size() == 1 and panel.entries(0).size() == 4, "Blessings and skill definitions retain their own categories")
	await click(panel.tabs[2])
	check(labels(panel.list).contains("余 3.5 秒") and labels(panel.list).contains("锻造"), "Merged effects render permanent and temporary rows together")
	await key(KEY_E)
	await key(KEY_E)
	check(panel.category == 1 and panel.description_toggle.visible, "Keyboard still opens blessing detail mode")
	await key(KEY_TAB)
	check(panel.detailed_descriptions, "TAB still toggles blessing details")
	panel.close()
	check(not paused and not panel.visible, "Closing restores gameplay")
	main.queue_free()
	await process_frame
	print("EFFECTS CATEGORIES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
