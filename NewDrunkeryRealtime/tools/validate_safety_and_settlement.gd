extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const Targets = preload("res://Scripts/Enemies/PlayerTargetQuery.gd")
const Landing = preload("res://Scripts/Player/SafePlayerLanding.gd")
const Travel = preload("res://Scripts/Restaurant/BossArenaTravel.gd")
var checks := 0
var failures: Array[String] = []
var main: Node
var player: CharacterBody2D
var flow: Node

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func sync_physics() -> void:
	await physics_frame
	await physics_frame
	await process_frame

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await sync_physics()
	stop_ticks(main)
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	paused = false
	main.get_node("BattleManager").reset_runtime_state()
	await sync_physics()
	await test_downed_targets()
	await test_boss_travel()
	await test_result()
	paused = false
	main.queue_free()
	await process_frame
	print("SAFETY AND SETTLEMENT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func test_downed_targets() -> void:
	var bounds: Rect2 = main.get_node("PrototypeMap").get_region_bounds(&"near")
	var center := bounds.get_center()
	var enemies: Array[Node2D] = []
	for scene in ["chicken_enemy", "pig_enemy", "ranged_enemy", "bullet_hell_enemy", "slam_enemy", "sandworm_boss", "scorpion_boss", "vulture_boss", "monitor_boss"]:
		var enemy: Node2D = load("res://Scenes/Enemies/%s.tscn" % scene).instantiate()
		main.add_child(enemy)
		stop_ticks(enemy)
		enemy.global_position = center
		enemy.set_movement_bounds(bounds)
		enemies.append(enemy)
	player.reset_temporary_state()
	player.global_position = center + Vector2(150, 0)
	await sync_physics()
	check(Targets.find_player(enemies[0]) == player, "Living player is targetable")
	# Start attacks before downing, covering cached targets and queued barrages.
	for enemy: Node2D in enemies:
		if enemy.has_method("_start_windup"): enemy._start_windup(player.get_sort_origin())
		elif enemy.has_method("start_attack"): enemy.start_attack(enemy.Attack.RUSH)
	player.take_damage(100000)
	check(player.is_downed() and not Targets.can_target(player), "Fatal hit removes player from target eligibility immediately")
	check(Targets.find_player(enemies[0]) == null, "Target search skips downed player")
	var shots_before := get_nodes_in_group("enemy_projectiles").size()
	for enemy: Node2D in enemies:
		if enemy.has_method("_process"): enemy._process(2.0)
		enemy._physics_process(0.1)
		check(enemy.player == null, "%s clears cached downed target" % enemy.name)
		check(enemy.velocity.is_zero_approx(), "%s stops pursuing downed player" % enemy.name)
	check(get_nodes_in_group("enemy_projectiles").size() == shots_before, "Queued barrages do not emit at downed targets")
	var projectile: Node2D = load("res://Scenes/Enemies/enemy_projectile.tscn").instantiate()
	main.add_child(projectile)
	stop_ticks(projectile)
	projectile.direction = Vector2.RIGHT
	projectile.global_position = player.global_position + Vector2(0, 160)
	projectile._update_homing_direction(1.0)
	check(projectile.direction == Vector2.RIGHT, "Homing projectile does not turn toward downed player")
	var storm := preload("res://Scripts/Hazards/TrackingSandstorm.gd").new()
	main.add_child(storm)
	stop_ticks(storm)
	storm.boss_owner = enemies[7]
	storm.target = player
	storm.movement_bounds = bounds
	storm.warning_remaining = 0
	storm.global_position = center
	storm._physics_process(.1)
	check(storm.target == null and storm.global_position == center, "Tracking storm releases downed target")
	player.combat_controller.tick_downed(15.0)
	check(player.combat_controller.current_health == ceili(player.get_current_max_health() * .1), "Revival restores ten percent of maximum health")
	for enemy: Node2D in enemies:
		enemy._physics_process(0.0)
		check(enemy.player == player, "%s can reacquire revived player" % enemy.name)
	for enemy: Node2D in enemies: enemy.queue_free()
	projectile.queue_free()
	storm.queue_free()
	await sync_physics()
	for shot: Node in get_nodes_in_group("enemy_projectiles"): shot.queue_free()

func blocker(point: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 4
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	shape.shape = rectangle
	body.add_child(shape)
	main.add_child(body)
	body.global_position = point
	return body

func test_boss_travel() -> void:
	var statue: Node = main.get_node("BlessingStatue")
	var map: Node = main.get_node("PrototypeMap")
	var bounds: Rect2 = map.get_region_bounds(&"top")
	for kind in ["sandworm", "scorpion", "vulture", "monitor"]:
		var boss: Node2D = load("res://Scenes/Enemies/%s_boss.tscn" % kind).instantiate()
		main.add_child(boss)
		stop_ticks(boss)
		boss.set_movement_bounds(bounds)
		boss.global_position = Vector2(bounds.get_center().x, bounds.end.y - 190.0)
		boss._update_visuals()
		player.reset_temporary_state()
		player.global_position = map.get_region_bounds(&"kitchen").get_center()
		await sync_physics()
		check(Travel.travel(statue, player), "%s statue travel succeeds near occupied entrance" % kind)
		check(Landing.is_safe(player, player.global_position, bounds, boss), "%s landing clears map, fixtures and visible boss silhouette" % kind)
		check(not player.take_damage(10000, Vector2.ZERO, &"special"), "%s teleport protects against immediate special damage" % kind)
		player.combat_controller.tick_cooldowns(.99)
		check(not player.take_damage(10000, Vector2.ZERO, &"contact"), "%s teleport protects through first second" % kind)
		player.combat_controller.tick_cooldowns(.02)
		check(player.take_damage(1, Vector2.ZERO, &"special"), "%s teleport immunity expires normally" % kind)
		# Occupy a broad band across the old hard-coded entrance search.
		var wall := blocker(Vector2(bounds.get_center().x, bounds.end.y - 230), Vector2(bounds.size.x - 32, 320))
		await sync_physics()
		check(Travel.travel(statue, player) and player.global_position.y < wall.global_position.y - 160, "%s search expands past a crowded entrance" % kind)
		wall.queue_free()
		var sealed := blocker(bounds.get_center(), bounds.size)
		await sync_physics()
		var before := player.global_position
		check(not Travel.travel(statue, player) and player.global_position == before, "%s fully blocked arena rejects travel without moving player" % kind)
		sealed.queue_free()
		boss.queue_free()
		await sync_physics()

func test_result() -> void:
	player.reset_temporary_state()
	var map: Node = main.get_node("PrototypeMap")
	var bounds: Rect2 = map.get_region_bounds(&"kitchen")
	var center_blocker := blocker(bounds.get_center(), Vector2(180, 180))
	await sync_physics()
	var expected := bounds.get_center()
	player.global_position = map.get_region_bounds(&"near").get_center()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.run_context.selected_order_group = {"day_index": 1}
	flow._enter_result(true, "营业时间结束。")
	var result: Control = flow.overlay_controller.settlement_panel
	# Main scene was deliberately stopped; the presentation must keep ticking.
	result.set_process(true)
	check(paused and result.entrance_active, "Business end freezes world during settlement entrance")
	check(not flow.overlay_controller.is_result_ready(), "Continue is locked during entrance")
	var gold: int = flow.progression_state.gold
	flow._enter_result(true, "重复结算")
	check(flow.progression_state.gold == gold, "Duplicate end event cannot apply rewards twice")
	flow._handle_flow_input_action(Adapter.Action.CONFIRM)
	check(flow.run_context.state == Context.LevelState.LEVEL_SUCCESS, "Early confirm cannot bypass settlement")
	await capture("settlement_enter")
	await sync_physics()
	await sync_physics()
	check(map.is_point_in_kitchen_zone(player.global_position) and player.global_position.distance_to(bounds.get_center()) > 80.0, "Return picks nearest safe kitchen point when center is occupied")
	check(player.velocity.is_zero_approx() and player.push_controller.last_playable_position == player.global_position, "Return clears movement and stale boundary recovery position")
	Input.action_press("ui_confirm")
	await create_timer(.5, true).timeout
	check(result.entrance_active and not result.can_continue(), "Halfway through entrance held confirm remains blocked")
	await capture("settlement_half")
	await create_timer(.65, true).timeout
	check(not result.entrance_active and not result.can_continue(), "Holding confirm through animation cannot skip result")
	Input.action_release("ui_confirm")
	await process_frame
	await process_frame
	check(result.can_continue(), "Releasing confirm enables a fresh continuation")
	for viewport: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = viewport
		root.content_scale_size = viewport
		await process_frame
		await process_frame
		check(result.get_global_rect().encloses(result.panel.get_global_rect()), "Settled result fits viewport %d" % viewport.x)
		check(result.panel.get_global_rect().encloses(result.hint.get_global_rect()), "Continue hint fits result %d" % viewport.x)
		await capture("settlement_ready_%d" % viewport.x)
	flow._handle_flow_input_action(Adapter.Action.CONFIRM)
	check(flow.run_context.state != Context.LevelState.LEVEL_SUCCESS, "Fresh confirm enters next-night flow")
	center_blocker.queue_free()

func capture(filename: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://_artifact_work/%s.png" % filename)

