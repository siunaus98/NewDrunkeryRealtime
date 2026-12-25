extends SceneTree
const Defs = preload("res://Scripts/Player/NefertitiSkillDefs.gd")
const Rules = preload("res://Scripts/Player/NefertitiRules.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var player: Node
var flow: Node
var skills: RefCounted
var small: RefCounted
var big: RefCounted
var passive: RefCounted
var origin: Vector2
func _initialize() -> void:
	call_deferred("run")
class Target extends Node2D:
	var current_health: int = 10000
	var is_dead := false
	var hits := 0
	func receive_hit(amount: int, _direction: Vector2 = Vector2.ZERO) -> void:
		if is_dead: return
		hits += 1
		current_health = maxi(current_health - amount, 0)
		is_dead = current_health == 0
	func get_hit_radius() -> float: return 20.0
	func get_hit_position() -> Vector2: return global_position
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message); push_error(message)
func stop_ticks(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)
func make_target(at: Vector2, health: int = 10000) -> Target:
	var enemy := Target.new(); main.add_child(enemy); enemy.add_to_group("damageables"); enemy.add_to_group("enemies"); enemy.global_position = at; enemy.current_health = health; return enemy
func clear_targets() -> void:
	for enemy: Node in get_nodes_in_group("damageables"):
		if enemy is Target: enemy.queue_free()
func reset_actor() -> void:
	clear_targets(); player.reset_temporary_state(); player.global_position = origin; player.aim_direction = Vector2.RIGHT; player.combat_controller.current_health = player.get_current_max_health(); flow.magic_current = flow.magic_max; flow.run_context.state = Context.LevelState.WAVE_ACTIVE
func finish_motion() -> void:
	for i in range(80):
		if not passive.motion_active(): break
		player._physics_process(0.02)
func run() -> void:
	set_meta("run_setup", {"character_id": Defs.CHARACTER, "small_skill_variant": Defs.SMALL, "big_skill_variant": Defs.BIG})
	main = load("res://Scenes/Main/main.tscn").instantiate(); root.add_child(main); current_scene = main; await process_frame; stop_ticks(main); paused = false
	player = main.get_node("Player"); flow = main.get_node("LevelFlowController"); skills = player.skill_controller; small = skills.small; big = skills.big; passive = skills.nfertiti; origin = main.get_node("PrototypeMap").get_region_bounds(&"near").get_center()
	check(passive != null and small.variant_id == Defs.SMALL and big.variant_id == Defs.BIG, "Startup selects Nefertiti controllers")
	check(not player.lucky_dice.is_enabled(), "Nefertiti does not use lucky dice")
	reset_actor(); player.combat_controller.current_health = 90; flow.magic_current = 0; passive.tick(20); check(flow.magic_current == 1, "High-health passive gives 0.05 mana per second per lost 10 percent")
	player.combat_controller.current_health = 50; flow.magic_current = 0; passive.tick(1); check(player.combat_controller.current_health == 53, "Half health switches to missing-mana healing")
	reset_actor(); player.combat_controller.current_health = 8; check(not skills.try_activate_small() and small.cooldown_remaining == 0, "Hunt cannot suicide or consume cooldown")
	player.combat_controller.current_health = 100; var target := make_target(origin + Vector2(180, 0)); check(skills.try_activate_small() and player.combat_controller.current_health == 92, "Base hunt costs eight percent max health"); finish_motion(); check(target.current_health == 9700 and target.hits == 1, "Base hunt travels three cells and hits once")
	reset_actor(); small.set_variant(&"nefertiti_small_1"); flow.magic_current = 0; check(skills.try_activate_small() and flow.magic_current == 2 and not passive.motion_active(), "Upgrade one trades life for two mana without damage")
	reset_actor(); small.set_variant(&"nefertiti_small_2"); target = make_target(origin + Vector2(150, 0)); skills.try_activate_small(); finish_motion(); check(target.current_health == 9400 and is_equal_approx(player.global_position.x - origin.x, 768), "Upgrade two doubles range and damage")
	reset_actor(); small.set_variant(&"nefertiti_small_3"); flow.magic_current = 0; target = make_target(origin + Vector2(120, 0), 20); skills.try_activate_small(); finish_motion(); check(target.is_dead and player.combat_controller.current_health == 100 and flow.magic_current == 2, "Upgrade three refunds one cast once on kill")
	reset_actor(); small.set_variant(&"nefertiti_small_4"); target = make_target(origin + Vector2(120, 0)); skills.try_activate_small(); finish_motion(); check(is_equal_approx(Rules.damage_multiplier(target), 1.25), "Upgrade four marks hit targets")
	reset_actor(); small.set_variant(&"nefertiti_small_5"); flow.magic_current = 2; target = make_target(origin + Vector2(120, 0)); skills.try_activate_small(); finish_motion(); check(flow.magic_current == 2 and player.combat_controller.current_health == 100, "Upgrade five spends and refunds mana on hit")
	reset_actor(); small.set_variant(&"nefertiti_small_6"); target = make_target(origin + Vector2(180, 0)); skills.try_activate_small(); finish_motion(); check(small.second_ready() and target.current_health == 9800, "Upgrade six opens free return after reduced damage"); check(skills.try_activate_small(), "Return hunt bypasses cooldown without another payment"); finish_motion(); check(player.global_position.distance_to(origin) < 2 and target.current_health == 9600, "Upgrade six returns to first origin and can be blocked by collision")
	reset_actor(); small.set_variant(Defs.SMALL); big.set_variant(Defs.BIG); target = make_target(origin + Vector2(80, 0)); player.fill_ultimate_energy(); check(skills.try_activate_big() and target.current_health == 10000, "Slash consumes energy and has delayed damage"); big.tick(0.45); check(target.current_health == 9000, "Base slash deals 1000 percent after windup")
	for variant in range(1, 7):
		reset_actor()
		big.set_variant(StringName("nefertiti_big_%d" % variant))
		player.fill_ultimate_energy()
		target = make_target(origin + Vector2(80, 0), 10000)
		if variant == 1: target.current_health = 10
		if variant == 2: player.combat_controller.current_health = 60
		if variant == 6: flow.magic_current = 0
		check(skills.try_activate_big(), "Big upgrade %d activates" % variant)
		if variant == 5: check(Rules.protected(player), "Guard slash protects immediately")
		big.tick(0.45)
		match variant:
			1: check(skills.ultimate_energy >= 40, "Kill slash refunds energy")
			2: check(player.combat_controller.current_health == 84, "Blood slash heals two percent of actual damage")
			3:
				check(big.free_hunt_remaining == 8, "Combo slash opens free hunt window")
				small.cooldown_remaining = 6
				small.tick(1, 1)
				check(small.cooldown_remaining == 4, "Combo doubles hunt cooldown recovery")
			4:
				finish_motion()
				for cast in range(2):
					player.aim_direction = Vector2.LEFT if cast == 0 else Vector2.RIGHT
					check(skills.try_activate_big(), "Dash slash recast %d succeeds without full energy" % cast)
					big.tick(0.45)
					finish_motion()
				check(not big.recast_ready(), "Dash slash has exactly three total casts")
			5: check(target.current_health == 8900, "Guard slash deals 1100 percent")
			6: check(flow.magic_current == 2, "Mana slash restores by actual damage")

	for kind: StringName in [&"small", &"big"]: check(preload("res://Scripts/Player/SkillUpgradeDefs.gd").get_pool(kind, Defs.SMALL if kind == &"small" else Defs.BIG).size() == 6, "Six Nefertiti %s upgrades available" % kind)
	main.queue_free(); await process_frame; var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate(); root.add_child(title); title._show_prepare(); title._select_character(Defs.CHARACTER, true); await process_frame; check(title.character_name_label.text == "纳芙蒂蒂" and title.nefertiti_avatar_button != null, "Nefertiti selectable in title")
	title.queue_free(); await process_frame; print("NEFERTITI CHARACTER: %d checks, %d failures" % [checks, failures.size()]); quit(0 if failures.is_empty() else 1)
