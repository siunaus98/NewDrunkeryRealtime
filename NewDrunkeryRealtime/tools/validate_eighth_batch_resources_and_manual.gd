extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Keys = preload("res://Scripts/Input/GameKeys.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")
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

func key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event

func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	for frame in range(5): await process_frame
	await RenderingServer.frame_post_draw
	var directory := "res://../_artifact_work/batch8/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	check(root.get_texture().get_image().save_png(directory + name + ".png") == OK, "Capture saved: " + name)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(5): await process_frame
	paused = false
	stop_ticks(main)
	var flow: Node = main.level_flow_controller
	var player: Node = main.player
	var skill: RefCounted = player.skill_controller
	var hud: Node = flow.run_status_hud
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow._set_overlay_visible(false)
	flow.overlay_controller.hide_toast()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	flow.magic_max = 10
	flow._refill_magic()
	hud.set_status_visible(true)
	flow._update_run_status_hud()
	check(hud.magic_value_label.text == "10 / 10" and hud.action_slot_dash.magic_cost == 1, "Night mana uses normal maximum and dash cost")
	check(player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT) and flow.magic_current == 9, "Night dash visibly spends one mana")
	flow._update_magic(.1)
	check(flow.magic_current == 9, "Spent mana remains visible briefly")
	flow._update_magic(.16)
	check(flow.magic_current == 10, "Night supply replenishes mana")
	player.combat_controller.reset_temporary_state()
	flow.magic_current = 0
	check(skill.try_activate_small(), "Night small skill can draw supply from empty")
	check(flow.magic_current == flow.magic_max - int(skill.small.definition.cost), "Night small skill deducts real cost")
	flow._update_run_status_hud()
	check(hud.skill_slot_small.magic_cost == int(skill.small.definition.cost) and hud.skill_slot_small.magic_cost > 0, "Night HUD shows real small-skill cost")
	check(not hud.magic_value_label.text.contains("∞") and not hud.skill_slot_small.cooldown_label.text.contains("∞"), "Night displays no infinity replacement")
	paused = true
	var spent: int = flow.magic_current
	flow._update_magic(1)
	check(flow.magic_current == spent, "Pause also freezes nighttime refill feedback")
	paused = false
	flow._update_magic(.3)
	skill.ultimate_energy = 137
	check(skill.try_activate_big() and is_zero_approx(skill.get_big_skill_progress()), "Night ultimate visibly consumes its trial energy")
	skill.tick(.3)
	check(skill.get_big_skill_progress() == 1 and skill.ultimate_energy == 137, "Night supply refills trial gauge without changing run energy")
	hud.sync_skill_states(player)
	check(hud.skill_slot_big.cooldown_label.text != "∞", "Ultimate keeps normal buff or energy display")
	await capture("night_resource_hud")
	for maximum: int in [10, 12, 15, 30]:
		flow.run_context.state = Context.LevelState.NIGHT_REST
		flow.magic_max = maximum
		flow.magic_current = 0 if maximum == 12 else maximum
		flow._enter_prepare_phase()
		check(flow.magic_current == floori(maximum * .5), "Daily opening fixes mana at half current cap: " + str(maximum))
		check(skill.ultimate_energy == 137, "Daily opening preserves genuine ultimate energy")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	flow.run_context.selected_order_group = {"prepare_duration":60.0, "service_duration":180.0}
	flow.prepare_time_remaining = 47.2
	flow.day_time_remaining = 227.2
	flow._update_run_status_hud()
	check(hud.day_clock.progress_layer.countdown.text == "48s", "Preparation countdown excludes future service time")
	await capture("preparation_countdown")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 179.2
	flow._update_day_clock()
	check(hud.day_clock.progress_layer.countdown.text == "180s", "Service countdown appears immediately")
	check(Adapter.decode(key(KEY_L), Context.LevelState.MENU_DISH_SELECT) == Adapter.Action.REFRESH, "L refreshes dish candidates")
	check(Adapter.decode(key(KEY_L), Context.LevelState.BLESSING_SELECT) == Adapter.Action.REFRESH, "L refreshes blessings")
	check(Adapter.decode(key(KEY_TAB), Context.LevelState.BLESSING_SELECT) == Adapter.Action.TOGGLE_DETAILS, "TAB changes blessing description mode")
	for old_key: Key in [KEY_R, KEY_H]:
		check(Adapter.decode(key(old_key), Context.LevelState.MENU_DISH_SELECT) == Adapter.Action.NONE, "Obsolete dish shortcut removed: " + OS.get_keycode_string(old_key))
		check(Adapter.decode(key(old_key), Context.LevelState.BLESSING_SELECT) == Adapter.Action.NONE, "Obsolete blessing shortcut removed: " + OS.get_keycode_string(old_key))
	flow.progression_state.reset(12, 1, 1824)
	flow._begin_post_result_menu_updates()
	# Leave an eligible alternative outside the displayed candidates. The
	# early drink pool has only two recipes, so a full offer cannot refresh.
	flow.progression_state.create_next_drink_offer(1)
	flow._open_menu_dish_overlay(true)
	flow.input_release_guard_active = false
	var before: int = flow.progression_state.menu_refreshes
	flow._input(key(KEY_R))
	check(flow.progression_state.menu_refreshes == before, "R cannot spend a real menu refresh")
	flow._input(key(KEY_L))
	check(flow.progression_state.menu_refreshes == before - 1 and flow.progression_state.has_pending_drink_offer(), "Real L routing refreshes pending drink offer once")
	check(flow.menu_dish_select_controller.overlay_hint_label.text.contains("L") and not flow.menu_dish_select_controller.overlay_hint_label.text.contains("R："), "Dish hint matches unified refresh key")
	flow._enter_night_rest()
	flow.input_release_guard_active = false
	flow._set_overlay_visible(false)
	var manual: Node = main.help_settings_panel
	manual.open_manual()
	var text := ""
	for page in range(manual.PAGES.size()):
		manual._select_page(page)
		var rows: Array = manual._page_entries()
		check(not rows.is_empty(), "Every manual directory opens content: " + str(page))
		for row: Dictionary in rows:
			text += row.title + " " + row.text + "\n"
			check(row.icon == "downed_player" or ResourceLoader.exists(row.icon), "Manual icon exists: " + row.title)
	check(not text.contains("跨夜保留") and not text.contains("冲刺免费") and not text.contains("不耗魔力、无冷却"), "Manual removes obsolete night stock and free-cost wording")
	check(text.contains("50%") and text.contains("持续补足") and text.contains("L 刷新") and text.contains("TAB"), "Manual reflects current mana and shortcuts")
	manual._select_page(5)
	check(manual.PAGES[5][0] == "祝福、技能与强化" and manual._page_entries().any(func(row: Dictionary) -> bool: return row.title == "技能强化"), "Blessings and skill upgrades have their own reference page")
	await capture("manual_skills_blessings")
	manual._select_page(4)
	await capture("manual_mana")
	manual.close()
	main.queue_free()
	paused = false
	await process_frame
	print("EIGHTH BATCH RESOURCES AND MANUAL: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
