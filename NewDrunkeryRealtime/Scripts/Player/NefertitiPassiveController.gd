extends RefCounted

const Defs = preload("res://Scripts/Player/NefertitiSkillDefs.gd")
const Rules = preload("res://Scripts/Player/NefertitiRules.gd")
const Query = preload("res://Scripts/Player/PlayerAttackTargetQuery.gd")
var player: CharacterBody2D
var magic_fraction: float = 0.0
var health_fraction: float = 0.0
## Explicit tuning hooks for later team balance; solo values remain agreed.
var magic_recovery_scale: float = 1.0
var health_recovery_scale: float = 1.0
var motion_remaining: float = 0.0
var motion_speed: float = 0.0
var motion_direction := Vector2.RIGHT
var motion_source: StringName = &""
var motion_damage: float = 0.0
var motion_width: float = 0.0
var motion_hits: Dictionary = {}
var feedback_remaining: float = 0.0
var last_start := Vector2.ZERO
var last_end := Vector2.ZERO

func setup(host: CharacterBody2D) -> void: player = host

func tick(delta: float) -> void:
	feedback_remaining = maxf(feedback_remaining - delta, 0.0)
	if player.is_downed() or not player.is_skill_gameplay_active():
		cancel_motion()
		return
	if player.is_night_skill_practice(): return
	var flow: Node = player._get_level_flow_controller()
	if flow == null: return
	if player.get_health_ratio_for_blessings() > 0.5:
		magic_fraction += (1.0 - player.get_health_ratio_for_blessings()) * 0.5 * delta * magic_recovery_scale
		var amount := floori(magic_fraction + 0.000001)
		if amount > 0:
			magic_fraction -= amount
			player.add_magic(amount)
	else:
		var missing := 1.0 - clampf(float(flow.magic_current) / maxi(flow.magic_max, 1), 0.0, 1.0)
		health_fraction += missing * player.get_current_max_health() * 0.03 * delta * health_recovery_scale
		var amount := floori(health_fraction + 0.000001)
		if amount > 0:
			health_fraction -= amount
			player.heal_for_blessings(amount)

func motion_active() -> bool: return motion_remaining > 0.0
func is_hunt_protected() -> bool: return motion_active()
func grant_immunity(seconds: float) -> void: Rules.guard(player, seconds)
func on_small_cast() -> void: pass
func on_big_cast() -> void: pass
func on_small_variant_changed() -> void: cancel_motion()
func on_kill(_quality: Dictionary) -> void: pass

func start_motion(source: StringName, direction: Vector2, cells: float, seconds: float, damage: float, width_cells: float) -> void:
	player.clear_hostile_control()
	player.combat_controller.cancel_input_actions()
	player.combat_controller.dash_time_remaining = 0.0
	motion_source = source
	motion_direction = direction.normalized() if not direction.is_zero_approx() else player.get_aim_direction_world()
	motion_remaining = seconds
	motion_speed = cells * Defs.hitbox(player) / seconds
	motion_damage = damage
	motion_width = width_cells * Defs.hitbox(player)
	motion_hits.clear()
	last_start = player.global_position
	last_end = last_start

func process_motion(delta: float) -> bool:
	if not motion_active(): return false
	if player.is_downed() or player.get_tree().paused: return true
	var start := player.global_position
	var duration := minf(maxf(delta, 0.0), motion_remaining)
	var collision := player.move_and_collide(motion_direction * motion_speed * duration)
	if player.push_controller != null: player.push_controller.clamp_to_map_bounds()
	last_end = player.global_position
	_sweep(start, last_end)
	motion_remaining = 0.0 if collision != null else maxf(motion_remaining - duration, 0.0)
	feedback_remaining = 0.15
	player.velocity = Vector2.ZERO
	if not motion_active():
		var source := motion_source
		motion_source = &""
		if source == &"small": player.skill_controller.small.motion_finished()
		else: player.skill_controller.big.motion_finished()
	player.queue_redraw()
	return true

func _sweep(start: Vector2, finish: Vector2) -> void:
	for target: Node in player.get_tree().get_nodes_in_group("damageables"):
		if not Rules.enemy(target) or motion_hits.has(target.get_instance_id()): continue
		var geometry := Query.get_target_geometry(target, start)
		var regions: Array = geometry.get("regions", [{"position": geometry.position, "radius": geometry.radius}])
		var inside := false
		for region: Dictionary in regions:
			var point: Vector2 = region.position
			var nearest := Geometry2D.get_closest_point_to_segment(point, start, finish)
			if nearest.distance_to(point) <= motion_width * 0.5 + float(region.radius) and player._can_damage_target_across_zones(point):
				inside = true
				break
		if not inside: continue
		motion_hits[target.get_instance_id()] = true
		var receipt := Rules.hit(player, target, motion_damage)
		if motion_source == &"small": player.skill_controller.small.on_hit(target, receipt)

func cancel_motion() -> void:
	motion_remaining = 0.0
	motion_source = &""
	motion_hits.clear()

func reset_day_state() -> void:
	cancel_motion()
	var guard: Node = player.get_node_or_null("NefertitiGuard")
	if guard != null: guard.queue_free()
	feedback_remaining = 0.0
	# Fractions belong to the run and survive the 50% threshold and day resets.

func summary() -> String:
	var flow: Node = player._get_level_flow_controller()
	if player.get_health_ratio_for_blessings() > 0.5:
		return "平衡 · 回魔\n额外 %.3f 魔力/秒" % ((1.0 - player.get_health_ratio_for_blessings()) * 0.5 * magic_recovery_scale)
	var missing := 1.0 - float(flow.magic_current) / maxi(flow.magic_max, 1) if flow != null else 0.0
	return "平衡 · 回血\n额外 %.1f%%最大生命/秒" % (missing * 3.0 * health_recovery_scale)

func draw_feedback() -> void:
	if motion_active() or feedback_remaining > 0.0:
		player.draw_line(player.to_local(last_start) + Vector2(0, -30), player.to_local(last_end) + Vector2(0, -30), Color(1.0, 0.74, 0.3, 0.55), 30, true)
