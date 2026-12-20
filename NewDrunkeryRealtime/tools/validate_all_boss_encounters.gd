extends SceneTree

## Real boss scenes and player combat. Timers are advanced deterministically;
## this fixture tests combat contracts, not survival balance or manual pathing.
const Boss = preload("res://Scripts/Enemies/MapMechanismBoss.gd")
const Defs = preload("res://Scripts/Core/MapMechanismDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks: int = 0
var rows: Array[Dictionary] = []
var defeated_count: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("FAIL: " + message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func reset_combat(boss: Node2D, player: Node2D, center: Vector2) -> void:
	player.reset_temporary_state()
	player.global_position = center + Vector2(350, 0)
	boss.global_position = center
	boss.state = Boss.AttackState.ACTIVE
	boss.contact_cooldown_remaining = 0
	boss.impact_remaining = 0
	if boss.boss_kind == &"monitor":
		boss.facing = Vector2.RIGHT
		boss.eating_remaining = 0
	boss._update_visuals()

func skills_for(kind: StringName) -> Array[int]:
	match kind:
		Defs.QUICKSAND:
			return [Boss.Attack.NEEDLES, Boss.Attack.TAIL, Boss.Attack.PULSE, Boss.Attack.SLAM, Boss.Attack.RUSH]
		Defs.SCARAB:
			return [Boss.Attack.STING, Boss.Attack.SWEEP, Boss.Attack.LEAP, Boss.Attack.SUMMON]
		Defs.SANDSTORM:
			return [Boss.Attack.GUST, Boss.Attack.DIVE, Boss.Attack.CYCLONE]
	return [Boss.Attack.BITE, Boss.Attack.STING, Boss.Attack.SWEEP, Boss.Attack.RUSH]

func run() -> void:
	for kind: StringName in [Defs.QUICKSAND, Defs.SCARAB, Defs.SANDSTORM, &"monitor"]:
		await encounter(kind)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work/boss_supplement"))
	var file := FileAccess.open("res://_artifact_work/boss_supplement/all_boss_encounters.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": checks, "failures": failures, "bosses": rows}, "\t"))
	file.close()
	print("ALL BOSS ENCOUNTERS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func encounter(kind: StringName) -> void:
	var start_checks := checks
	var start_failures := failures.size()
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	var player: Node2D = main.get_node("Player")
	var map: Node2D = main.get_node("PrototypeMap")
	var battle: Node = main.get_node("BattleManager")
	var group := {"map_mechanism_ids": [Defs.QUICKSAND, Defs.SCARAB, Defs.SANDSTORM], "boss_enhanced_map_mechanism_id": kind}
	for name: String in ["QuicksandMechanismController", "ScarabMechanismController", "WindSandMechanismController"]:
		main.get_node(name).configure_for_level(group)
	main.get_node("ScarabMechanismController").start_business()
	battle.reset_runtime_state()
	battle.configure_for_order_group(group)
	battle.boss_defeated.connect(func(_id: StringName) -> void: defeated_count += 1)
	battle.spawn_scheduled_boss()
	battle.spawn_scheduled_boss()
	var boss: Node2D = get_first_node_in_group("map_mechanism_bosses")
	check(boss != null and get_nodes_in_group("map_mechanism_bosses").size() == 1, "%s managed spawn is unique" % kind)
	if boss == null:
		main.queue_free()
		await process_frame
		return
	stop_ticks(boss)
	var initial_health: int = boss.current_health
	var center: Vector2 = boss._get_safe_arena_bounds().get_center()
	var arena: Rect2 = boss.movement_bounds
	var skills := skills_for(kind)
	for skill: int in skills:
		reset_combat(boss, player, center)
		boss.start_attack(skill)
		check(boss.attack == skill and boss.state == Boss.AttackState.WINDUP and boss.state_remaining > 0, "%s skill %d has a usable warning" % [kind, skill])
		var origin: Vector2 = boss.attack_origin
		var locked: Vector2 = boss.attack_target
		var heading: Vector2 = boss.attack_direction
		var health: int = boss.current_health
		boss.receive_hit(13)
		check(boss.current_health == health - (0 if kind == Defs.QUICKSAND and skill == Boss.Attack.TAIL else 13), "%s skill %d respects damage/invulnerability" % [kind, skill])
		# Step out of every marked melee footprint before impact.
		player.global_position = center + Vector2(-650, 0)
		check(boss.attack_target == locked and boss.attack_direction == heading, "%s skill %d keeps its warning lock when player dodges" % [kind, skill])
		var hp: int = player.combat_controller.current_health
		var series: int = boss.series_remaining
		boss._resolve_attack()
		check(player.combat_controller.current_health == hp, "%s skill %d can be dodged" % [kind, skill])
		if skill == Boss.Attack.NEEDLES:
			var shots := get_nodes_in_group("enemy_projectiles")
			check(shots.size() == 7, "worm emits seven real needles")
			for shot: Node in shots:
				stop_ticks(shot)
			var shot: Node2D = shots[3]
			player.global_position = shot.global_position + shot.direction * 150
			shot._physics_process(150 / shot.speed)
			check(player.combat_controller.current_health == hp - boss.projectile_damage and shot.has_hit_player, "worm central needle actually damages player once")
			shot._physics_process(0.01)
			check(player.combat_controller.current_health == hp - boss.projectile_damage, "spent needle cannot apply damage twice")
		elif skill == Boss.Attack.TAIL:
			for index in range(series - 1):
				boss._resolve_attack()
			check(get_nodes_in_group("sandworm_tail_strikes").size() == boss.tail_strike_count and not boss.is_invulnerable(), "worm six-strike barrage ends and drops invulnerability")
		elif skill == Boss.Attack.PULSE:
			check(not get_nodes_in_group("quicksand_hazards").is_empty(), "worm pulse creates real empowered quicksand")
		elif skill == Boss.Attack.RUSH:
			for frame in range(300):
				if boss.state != Boss.AttackState.CHARGE:
					break
				boss._physics_process(1.0 / 60)
			check(boss.state == Boss.AttackState.RECOVERY and boss.global_position.distance_to(origin) > 100, "%s rush moves and terminates" % kind)
			check(boss._get_safe_arena_bounds().grow(1).has_point(boss.global_position), "%s rush stays within arena" % kind)
		elif skill in [Boss.Attack.LEAP, Boss.Attack.DIVE] or (kind == &"monitor" and skill == Boss.Attack.STING):
			check(boss.global_position.is_equal_approx(locked), "%s displacement lands at the warning" % kind)
		elif skill == Boss.Attack.GUST:
			check(not get_nodes_in_group("boss_storm_hazards").is_empty(), "vulture gust creates a real travelling wave")
		elif skill == Boss.Attack.CYCLONE:
			check(get_nodes_in_group("tracking_sandstorms").size() == 1, "vulture creates one tracking cyclone")
		elif skill == Boss.Attack.SUMMON:
			check(main.get_node("ScarabMechanismController").burst_remaining == 3, "scorpion summon schedules three scarabs")
		# Arena exit during a committed skill must not resolve damage in kitchen.
		reset_combat(boss, player, center)
		boss.start_attack(skill)
		player.global_position = map.get_kitchen_zone_bounds().get_center()
		hp = player.combat_controller.current_health
		boss._physics_process(0.01)
		check(player.combat_controller.current_health == hp, "%s skill %d never hits the kitchen player directly" % [kind, skill])
		# Keep spawned hazards for the death-cleanup checks, but freeze their clocks.
		stop_ticks(main)
		await physics_frame

	# Test real player light/heavy targeting and a full-health defeat, with no
	# direct lethal receive_hit call or lowered boss HP.
	reset_combat(boss, player, center)
	boss.current_health = initial_health
	boss.state = Boss.AttackState.RECOVERY
	boss._update_visuals()
	var right_edge := Vector2(-INF, 0)
	for region: Dictionary in boss.get_hurt_regions():
		var edge: Vector2 = Vector2(region.position) + Vector2.RIGHT * float(region.radius)
		if edge.x > right_edge.x:
			right_edge = edge
	player.global_position = right_edge + Vector2(40, 34)
	var combat: RefCounted = player.combat_controller
	var empty: Array[StringName] = []
	combat.blessing_controller.set_owned_blessings(empty)
	var same_arena: Callable = func(point: Vector2) -> bool: return arena.has_point(point)
	var hp_before: int = boss.current_health
	check(combat.try_attack(Vector2.LEFT, same_arena), "%s real light attack starts" % kind)
	check(boss.current_health < hp_before, "%s real light attack hits the visible silhouette" % kind)
	var attacks := 1
	var before_defeats := defeated_count
	while not boss.is_dead and attacks < 400:
		combat.tick_cooldowns(0.2)
		combat.try_attack(Vector2.LEFT, same_arena, 1.0)
		attacks += 1
	check(boss.is_dead and boss.current_health == 0, "%s can be defeated from full health by actual player attacks" % kind)
	check(defeated_count == before_defeats + 1, "%s managed defeat fires once" % kind)
	# Safe drop batches publish on the next physics tick, after the dead
	# boss has released its body and the current frame's collisions settle.
	await physics_frame
	await process_frame
	await physics_frame
	await process_frame
	var expected_item: StringName = battle._get_boss_drop_item(kind)
	var drops := 0
	for item: Node in get_nodes_in_group("loose_items"):
		if item.item_id == expected_item:
			drops += 1
	check(drops == 3, "%s drops three correct special ingredients" % kind)
	for name: String in ["enemy_projectiles", "sandworm_tail_strikes", "boss_storm_hazards"]:
		for hazard: Node in get_nodes_in_group(name):
			var owner: Variant = hazard.get("owner_enemy") if name == "enemy_projectiles" else hazard.get("boss_owner")
			if owner == boss:
				check(hazard.is_queued_for_deletion(), "%s death removes owned %s" % [kind, name])
	await physics_frame
	check(not battle.has_active_boss(), "%s disappears after defeat" % kind)
	battle.spawn_scheduled_boss()
	check(not battle.has_active_boss(), "%s cannot respawn on the same day" % kind)
	rows.append({"kind": kind, "health": initial_health, "skills": skills.size(), "player_attacks_to_defeat": attacks, "checks": checks - start_checks, "failures": failures.size() - start_failures})
	print("ENCOUNTER %s: %s" % [kind, rows.back()])
	main.queue_free()
	await process_frame
