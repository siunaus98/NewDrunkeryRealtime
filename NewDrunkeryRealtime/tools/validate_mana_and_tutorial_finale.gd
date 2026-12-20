extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var tutorial: Node
var player: Node2D
var flow: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 11})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(8): await process_frame
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	var combat: RefCounted = player.combat_controller
	check(is_equal_approx(player.dash_cooldown, .5), "Dash cooldown is half a second")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.magic_current = 2
	check(combat.try_dash(Vector2.RIGHT, Vector2.RIGHT) and flow.magic_current == 1, "Day dash costs one mana")
	combat.dash_time_remaining = 0
	combat.tick_cooldowns(.49)
	check(not combat.try_dash(Vector2.RIGHT, Vector2.RIGHT) and flow.magic_current == 1, "Cooldown rejects early dash without charging mana")
	combat.tick_cooldowns(.011)
	check(combat.try_dash(Vector2.RIGHT, Vector2.RIGHT) and flow.magic_current == 0, "Second dash becomes available after half a second")
	combat.reset_temporary_state()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	check(combat.try_dash(Vector2.RIGHT, Vector2.RIGHT) and flow.magic_current == flow.magic_max - player.get_dash_magic_cost(), "Night dash receives supply and spends its real cost even from empty")
	combat.reset_temporary_state()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.magic_current = 0
	check(not combat.try_dash(Vector2.RIGHT, Vector2.RIGHT), "Day still rejects dash at zero mana")
	flow.magic_regen_remaining = flow.magic_regen_interval
	flow._update_magic(flow.magic_regen_interval * .5)
	flow._update_run_status_hud()
	var hud: Node = flow.run_status_hud
	var segment: ColorRect = hud.magic_segments[0]
	var fill: ColorRect = segment.get_node("Fill")
	check(flow.magic_current == 0 and is_equal_approx(fill.size.y, segment.size.y * .5) and is_equal_approx(fill.position.y, segment.size.y * .5), "Half recovered segment fills bottom-up without becoming spendable")
	paused = true
	flow._process(2.0)
	check(is_equal_approx(flow.magic_regen_remaining, flow.magic_regen_interval * .5), "Pause freezes recovery")
	paused = false
	flow._update_magic(flow.magic_regen_interval * .5)
	flow._update_run_status_hud()
	check(flow.magic_current == 1 and is_equal_approx(fill.size.y, segment.size.y), "Completed segment grants exactly one mana")
	hud.set_magic(15, 100)
	check(hud.magic_segments.all(func(point: ColorRect) -> bool: return point.size.y > 0), "Growing mana maximum never creates negative segment geometry")
	flow.magic_max = 10
	var manual := preload("res://Scripts/UI/HelpSettingsPanel.gd").new()
	root.add_child(manual)
	var text := ""
	for page in range(manual.PAGES.size()):
		manual.page = page
		for row: Dictionary in manual._page_entries():
			text += String(row.text)
			if row.icon != "downed_player": check(ResourceLoader.exists(row.icon), "Manual icon exists: " + String(row.icon))
	check(text.contains("50%") and text.contains("传送") and not text.contains("跨夜保留") and text.contains("更多能量"), "Manual covers current mana, statue travel and quality energy without night inventory detail")
	manual.free()
	tutorial._reset_practice()
	for frame in range(3): await physics_frame
	stop_ticks(main)
	var boss: Node2D = tutorial.enemy
	check(boss.current_health > 0 and boss.current_health < boss.max_health * .02, "Finale starts with a genuinely low-health boss")
	check(main.get_node("AssemblyStation").stored_items.size() == 4, "Finale supplies four supporting ingredients; the player adds the fifth BOSS ingredient")
	await capture("boss_intro")
	tutorial._next_info_page()
	var statue: Node = main.get_node("BlessingStatue")
	statue._process(0)
	check(statue.visible and statue.can_take_item(player), "Statue offers real daytime boss travel")
	check(statue.take_item_to_player(player) and tutorial.events.has(&"boss_travel"), "Statue travels to the actual live boss arena")
	await physics_frame
	stop_ticks(main)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = player.get_node("CollisionShape2D").shape
	query.transform = player.get_node("CollisionShape2D").global_transform
	query.collision_mask = 1 | 2 | 4 | 8 | 16
	query.exclude = [player.get_rid()]
	check(player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(), "Teleport landing clears walls, boss and facilities")
	tutorial._update_tutorial_camera()
	await capture("boss_teleport")
	player.global_position = boss.get_hit_position() + Vector2(0, 190)
	for hit in range(8):
		if boss.is_dead: break
		combat.attack_cooldown_remaining = 0
		combat.try_attack(Vector2.UP, func(_at: Vector2) -> bool: return true)
	check(boss.is_dead and tutorial.events.has(&"phantom_kill"), "Real player attacks defeat the illusion")
	var loot: Node2D
	for item: Node2D in get_nodes_in_group("loose_items"):
		if item.has_meta("tutorial_phantom_loot"): loot = item
	check(loot != null and loot.item_id == Items.SANDWORM_CORE_ID, "Illusion drops a physical boss ingredient")
	if loot == null:
		finish()
		return
	check(loot.take_item_to_player(player) and player.get_held_item_id() == Items.SANDWORM_CORE_ID, "Boss ingredient must be explicitly picked up")
	await capture("boss_guest_intro")
	tutorial._next_info_page()
	var orders: Node = flow.order_manager
	check(orders.take_order_at_slot(1, player), "Boss guest accepts a single order for all courses")
	var table: Node = main.get_node("TutorialPrepTableA")
	player.global_position = table.global_position + Vector2(0, 80)
	check(table.receive_item_from_player(player), "Core can be set aside to serve first courses")
	for name: String in ["TestTable", "TutorialDishTable"]:
		player.global_position = main.get_node(name).global_position + Vector2(0, 80)
		check(main.get_node(name).take_item_to_player(player), "Prepared course can be picked up: " + name)
		var counter: Node = main.get_node("TestServingCounter")
		player.global_position = counter.global_position + Vector2(112, 0)
		counter.focused_slot_index = 0
		check(counter.receive_item_from_player(player), "Boss guest accepts current course: " + name)
		if player.get_held_item_id() == Items.DIRTY_PLATE_ID:
			check(main.get_node("PlateSink").receive_item_from_player(player), "Dirty plate can be put away between courses")
	check(not tutorial.ready_to_advance and int(tutorial.events.get(&"courses", 0)) == 2, "Two courses cannot bypass required boss main dish")
	player.global_position = table.global_position + Vector2(0, 80)
	check(table.take_item_to_player(player), "Set-aside boss core can be retrieved")
	var roast: Node = main.get_node("BakeCooker")
	player.global_position = roast.global_position + Vector2(0, 80)
	check(roast.receive_item_from_player(player), "Boss core enters real roasting station")
	var elapsed := 0.0
	while roast.item_process_state != Items.PROCESS_STATE_ROAST_MEDIUM and elapsed < 20:
		roast._advance_processing(.05, player)
		elapsed += .05
	check(roast.item_process_state == Items.PROCESS_STATE_ROAST_MEDIUM and roast.take_item_to_player(player), "Player can retrieve boss core at requested medium maturity")
	var assembly: Node = main.get_node("AssemblyStation")
	player.global_position = assembly.global_position + Vector2(0, 155)
	check(assembly.receive_item_from_player(player) and assembly.interact_with_player(player), "Core combines with supporting ingredients through real assembly")
	check(assembly.stored_items[0].item_id == Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID, "Assembly produces correct boss main dish")
	tutorial._update_objectives()
	await capture("boss_main_ready")
	check(assembly.take_item_to_player(player), "Prestored plate lets player take finished main dish")
	var counter: Node = main.get_node("TestServingCounter")
	player.global_position = counter.global_position + Vector2(112, 0)
	counter.focused_slot_index = 0
	check(counter.receive_item_from_player(player), "Boss guest accepts final main dish")
	tutorial._update_objectives()
	check(tutorial.ready_to_advance and tutorial.events.has(&"phantom_service"), "Hands-on combat, cooking and three courses complete finale")
	check(flow.run_context.state == Context.LevelState.WAVE_ACTIVE, "Tutorial guest completion does not open normal day result")
	await capture("boss_finished")
	tutorial.advance()
	check(tutorial.completed and paused and tutorial.completion_panel.is_visible_in_tree(), "Completing boss service opens congratulations and freezes gameplay")
	for frame in range(4): await process_frame
	await capture("tutorial_complete")
	check(root.get_visible_rect().encloses(tutorial.completion_panel.get_global_rect()), "Congratulations fits inside the screen")
	check(tutorial.completion_panel.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 2, "Congratulations panel is centered")
	# Remove only the completion overlay before exercising the existing retry
	# cases below; normal play exits this screen to the title.
	tutorial.completion_layer.free()
	tutorial.completed = false
	tutorial.hud.show()
	paused = false
	tutorial._reset_practice()
	for frame in range(3): await process_frame
	stop_ticks(main)
	check(get_nodes_in_group("bosses").size() == 1 and orders.customers.is_empty() and not tutorial.ready_to_advance, "Retry recreates one illusion and clears old guest progress")
	for attempt in range(12):
		seed(attempt)
		tutorial._on_phantom_defeated(tutorial.enemy, Items.SANDWORM_CORE_ID, 1, tutorial.enemy.global_position)
		for order: Dictionary in orders.get_waiting_orders():
			var expected := Items.get_recipe_signature(Items.get_display_recipe_for_dish(order.dish_item_id))
			check(Items.get_recipe_signature(order.recipe_items) == expected, "Teaching recipe matches prepared food across random seed %d" % attempt)
		tutorial._reset_practice()
		for frame in range(2): await process_frame
		stop_ticks(main)
	tutorial._show_completion()
	for frame in range(3): await process_frame
	var exit_key := InputEventKey.new()
	exit_key.keycode = KEY_ENTER
	exit_key.physical_keycode = KEY_ENTER
	exit_key.pressed = true
	Input.parse_input_event(exit_key)
	Input.flush_buffered_events()
	for frame in range(5): await process_frame
	check(current_scene != main and not paused and not current_scene.has_node("TutorialController"), "Enter on congratulations returns to title and unpauses")
	finish()

func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless": return
	tutorial._update_objectives()
	tutorial._update_lesson_hud_visibility()
	tutorial._update_tutorial_camera()
	flow.run_status_hud._process(0)
	for frame in range(3):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/mana_finale"))
	root.get_texture().get_image().save_png("res://../_artifact_work/mana_finale/%s.png" % name)

func finish() -> void:
	if is_instance_valid(main): main.free()
	if is_instance_valid(current_scene): current_scene.free()
	print("MANA AND TUTORIAL FINALE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
