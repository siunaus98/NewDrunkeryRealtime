extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var failures: Array[String] = []
var main: Node
var flow: Node
var player: Node

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5): await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func capture(file_name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await settle()
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../_artifact_work/ui_gameplay_revision/" + file_name + ".png")

func key(code: Key) -> void:
	var event := InputEventKey.new()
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
	root.size = Vector2i(1920, 1080)
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	flow = main.level_flow_controller
	player = main.player
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.hide_toast()
	flow._set_overlay_visible(false)
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.day_time_remaining = 150
	flow.input_release_guard_active = true
	player.skill_controller.ultimate_energy = 100
	main._show_pause_menu()
	flow._process(1)
	player.skill_controller.tick(10)
	player.skill_controller.add_energy(20)
	await create_timer(0.15, true).timeout
	check(paused and is_equal_approx(player.skill_controller.ultimate_energy, 100), "Pause and pending release guards must freeze all energy")
	check(flow.day_time_remaining == 150, "Paused service countdown must stay frozen")
	await capture("pause_menu")
	main._hide_pause_menu()
	stop_ticks(main)
	paused = false
	flow.input_release_guard_active = false
	player.skill_controller.tick(2)
	check(is_equal_approx(player.skill_controller.ultimate_energy, 101), "Energy resumes only after unpausing")
	var manager: Node = main.get_node("OrderManager")
	manager.set_orders([{"order_id":"named", "target_slot":1, "customer_name":"阿橙", "dish_item_id":Items.DISH_CRISP_PLATE_ID}, {"order_id":"named2", "target_slot":1, "customer_name":"阿橙", "dish_item_id":Items.DRINK_GOLD_ALE_ID}])
	manager.take_order_at_slot(1)
	var boss_orders := Groups.get_boss_special_orders(&"scarab")
	for order: Dictionary in boss_orders:
		order["target_slot"] = 2
	manager.add_orders(boss_orders)
	var orders: Node = main.order_hud
	var hud: Node = main.get_node("RunStatusHud")
	hud.update_run_status(flow.run_context, flow.progression_state, player, 8, 8)
	check(hud.gold_value_label.get_theme_font_size("font_size") >= 30 and is_zero_approx(hud.gold_value_label.rotation), "Currency uses a large upright number")
	for npc: Node in main.get_tree().get_nodes_in_group("night_rest_interactables"):
		if npc.interaction_type == &"merchant": check(not npc.name_label.visible, "Merchant name is hidden on the map")
	orders.set_visibility_mode(true, true)
	await capture("orders_expanded")
	orders.set_visibility_mode(false, true)
	for card: Panel in orders.order_cards.values():
		check(not card.get_node("CustomerName").text.is_empty(), "Customer names must remain readable")
		check(card.get_node("CompactDishes").visible and card.get_node("PatienceBarFrame").size.x > 200, "Collapsed card retains icons and a readable patience bar")
		if bool(card.get_meta("sequential", false)): check(card.get_node("CompactDishes").get_child_count() == 2, "Sequential customers show only the current course and remaining count")
		if not card.has_node("AcceptPrompt"): check(card.get_node("CompactDishes").get_child_count() > 0, "Accepted compact orders must show their dishes")
	await capture("orders_collapsed")
	var manual: Node = main.help_settings_panel
	manual.open_manual()
	check(manual.directory_buttons.size() == manual.PAGES.size(), "Every manual card has a direct directory button")
	for page in range(manual.PAGES.size()):
		manual.directory_buttons[page].pressed.emit()
		check(manual.page == page and manual.page_detail_root.get_child_count() > 0, "Directory selects content directly")
		for data: Dictionary in manual._page_entries(): check(data.icon == "downed_player" or ResourceLoader.exists(data.icon), "Manual icons must exist")
		if page in [1, 9, 10, 13]: await capture("manual_%d" % page)
	manual._select_page(1)
	check(manual._page_entries().any(func(entry: Dictionary) -> bool: return entry.title == "酿酒"), "Cooking reference includes brewing")
	manual.close()
	var state: RefCounted = flow.progression_state
	state.add_blessing(&"blessing_001")
	state.add_forged_attribute({"attribute_id":&"attack_damage", "fixed":25})
	state.events.apply_multiplier(&"gold", 1.3)
	state.events.temporary_debuff = {"key":&"move", "multiplier":0.8}
	state.events.temporary_debuff_until_day = 2
	player.blessing_controller.timers["serve_move"] = 3
	main.run_effects_panel.open_effects(main)
	for category in range(main.run_effects_panel.CATEGORIES.size()):
		main.run_effects_panel._select(category)
		check(not main.run_effects_panel.entries(category).is_empty(), "Effects menu exposes skills, blessings, permanent and short-term effects")
		await capture("effects_%d" % category)
	# Exercise conditional live entries as well as the normal resting state.
	var blessing_defs = preload("res://Scripts/Progression/BlessingDefs.gd")
	for definition: Dictionary in blessing_defs.create_default_blessings():
		state.add_blessing(StringName(definition.id))
	player.blessing_controller.day_elapsed = 120
	player.blessing_controller.distance_since_stop = 256
	player.blessing_controller.still_time = 2
	player.blessing_controller.shield_remaining = 5
	player.blessing_controller.shield_amount = 20
	player.blessing_controller.today_luck_stat = &"work"
	player.storm_controller.distance_remaining = 100
	player.storm_controller.stun_remaining = 2
	player.quicksand_processing_block_remaining = 0.1
	player.skill_controller.small.buff_remaining = 1
	player.skill_controller.big.remaining = 2
	check(main.run_effects_panel.entries(2).size() > 8, "Active blessings, skills and hazard statuses are readable without invalid property access")
	main.run_effects_panel.close()
	check(not main.codex_controller.category_buttons.has(main.codex_controller.CATEGORY_BLESSINGS), "Blessings are outside the codex tabs")
	var drink := Energy.reward_for(&"serve", {"dish_item_id":Items.DRINK_GOLD_ALE_ID})
	var plate := Energy.reward_for(&"serve", {"dish_item_id":Items.DISH_CRISP_PLATE_ID})
	var main_course := Energy.reward_for(&"serve", {"dish_item_id":Items.DISH_SPICED_LAMB_ID})
	check(drink < plate and plate < main_course, "Service energy must scale from basic drinks to complex dishes")
	check(Energy.reward_for(&"kill", {"enemy_type":&"bruiser"}) > Energy.reward_for(&"kill", {"enemy_type":&"chaser"}), "Strong enemies must grant more energy")
	check(Energy.reward_for(&"forage", {"item_id":Items.VEG_ROOT_ID, "yield_amount":3}) > Energy.reward_for(&"forage", {"item_id":Items.VEG_LEAF_ID, "yield_amount":1}), "Difficult and larger harvests grant more energy")
	var battle: Node = main.get_node("BattleManager")
	for fixture: Array in [["res://Scenes/Enemies/ranged_enemy.tscn", &"left"], ["res://Scenes/Enemies/slam_enemy.tscn", &"right"]]:
		var enemy: Node = load(fixture[0]).instantiate()
		main.add_child(enemy)
		var old_health: int = enemy.max_health
		var old_damage: int = enemy.projectile_damage if fixture[1] == &"left" else enemy.slam_damage
		var warning: float = enemy.windup_duration if fixture[1] == &"left" else enemy.slam_windup_duration
		battle._apply_region_difficulty(enemy, fixture[1])
		check(enemy.max_health > old_health and enemy.current_health == enemy.max_health, "Side-region enemies gain health and start full")
		check((enemy.projectile_damage if fixture[1] == &"left" else enemy.slam_damage) > old_damage, "Side enemies must hit harder")
		check(is_equal_approx(warning, enemy.windup_duration if fixture[1] == &"left" else enemy.slam_windup_duration), "Stronger enemies preserve readable warning time")
		var scaled_health: int = enemy.max_health
		battle._apply_region_difficulty(enemy, fixture[1])
		check(enemy.max_health == scaled_health, "Region balance cannot stack on repeat setup")
		enemy.free()
	main._show_pause_menu()
	main.pause_menu.buttons.back().pressed.emit()
	await settle()
	check(main.abandon_confirmation.visible and paused and current_scene == main, "Abandon only opens a confirmation and retains paused run")
	await capture("abandon_confirmation")
	main.abandon_confirmation.canceled.emit()
	main.abandon_confirmation.hide()
	check(not main.pause_menu.input_blocked, "Cancel abandon restores pause-menu input")
	await key(KEY_ESCAPE)
	check(not paused, "Escape resumes after canceling abandonment")
	main._show_pause_menu()
	main.pause_menu.buttons.back().pressed.emit()
	main.abandon_confirmation.confirmed.emit()
	await settle()
	check(current_scene != main and current_scene.get_script().resource_path.ends_with("GameStartController.gd") and not paused, "Confirming abandonment returns to unpaused title")
	current_scene.queue_free()
	await process_frame
	print("UI / energy / region revision: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
