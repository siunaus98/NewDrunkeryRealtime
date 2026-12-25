extends RefCounted

const Defs = preload("res://Scripts/Player/NefertitiSkillDefs.gd")
const Rules = preload("res://Scripts/Player/NefertitiRules.gd")
const Query = preload("res://Scripts/Player/PlayerAttackTargetQuery.gd")
var player: CharacterBody2D
var variant_id: StringName = Defs.BIG
var definition: Dictionary = Defs.big_definition()
var remaining: float = 0.0
var windup_remaining: float = 0.0
var free_hunt_remaining: float = 0.0
var chain_remaining: float = 0.0
var casts_left: int = 0
var slash_flash: float = 0.0
var direction := Vector2.RIGHT
var last_actual_damage: int = 0
var last_kills: int = 0

func setup(host: CharacterBody2D, _config: Dictionary = {}) -> void: player = host
func index() -> int: return Defs.big_index(variant_id)
func recast_ready() -> bool: return index() == 4 and chain_remaining > 0.0 and casts_left > 0
func busy() -> bool: return windup_remaining > 0.0 or player.skill_controller.nfertiti.motion_active()

func set_variant(id: StringName) -> void:
	if id == variant_id: return
	reset_temporary_state()
	variant_id = id
	definition = Defs.big_definition(id)

func tick(delta: float) -> void:
	free_hunt_remaining = maxf(free_hunt_remaining - delta, 0.0)
	chain_remaining = maxf(chain_remaining - delta, 0.0)
	slash_flash = maxf(slash_flash - delta, 0.0)
	if player.is_downed() or not player.is_skill_gameplay_active():
		reset_temporary_state()
		return
	if windup_remaining > 0.0:
		windup_remaining = maxf(windup_remaining - delta, 0.0)
		if windup_remaining <= 0.0: resolve_slash()
	if chain_remaining <= 0.0: casts_left = 0
	remaining = maxf(windup_remaining, maxf(free_hunt_remaining, chain_remaining))
	player.queue_redraw()

func try_activate() -> bool:
	if not player.is_skill_gameplay_active() or busy() or player.has_meta("facility_vehicle"): return false
	var recasting := recast_ready()
	if not recasting and remaining > 0.0 and not player.is_night_skill_practice(): return false
	if not recasting:
		reset_temporary_state()
		if index() == 4:
			chain_remaining = 5.0
			casts_left = 2
		if index() == 5:
			for ally: Node in player.get_tree().get_nodes_in_group("player"):
				if ally.has_method("is_downed") and not ally.is_downed(): Rules.guard(ally, 2.0)
	else: casts_left -= 1
	direction = player.get_aim_direction_world()
	windup_remaining = 0.45
	remaining = maxf(windup_remaining, chain_remaining)
	player.combat_controller.cancel_input_actions()
	return true

func resolve_slash() -> void:
	if player.is_downed(): return
	if index() == 4:
		player.skill_controller.nfertiti.start_motion(&"big", direction, 4.0, 0.3, 4.0, 1.5)
		return
	var damage := 12.0 if index() in [2, 3, 6] else (11.0 if index() == 5 else 10.0)
	last_actual_damage = 0
	last_kills = 0
	for target: Node in player.get_tree().get_nodes_in_group("damageables"):
		if not Rules.enemy(target): continue
		var geometry := Query.get_target_geometry(target, player.global_position)
		if not Query.is_in_attack_geometry(geometry, 0, Defs.hitbox(player) * 2.5, Vector2.RIGHT, PI, Callable(player, "_can_damage_target_across_zones")): continue
		if not player._can_damage_target_across_zones(geometry.position): continue
		var receipt := Rules.hit(player, target, damage)
		last_actual_damage += int(receipt.damage)
		if bool(receipt.kill): last_kills += 1
	if index() == 1:
		player.skill_controller.ultimate_energy = minf(player.skill_controller.ultimate_energy + mini(last_kills, 4) * 40, 400)
	elif index() == 2:
		player.heal_for_blessings(mini(roundi(last_actual_damage * 0.02), floori(player.get_current_max_health() * 0.3)))
	elif index() == 3: free_hunt_remaining = 8.0
	elif index() == 6: player.add_magic(mini(floori(last_actual_damage / 500.0), 4))
	slash_flash = 0.25
	remaining = maxf(free_hunt_remaining, chain_remaining)

func motion_finished() -> void:
	slash_flash = 0.2
	if casts_left == 0: chain_remaining = 0.0

func status_text() -> String:
	var text := String(definition.name) + "\n" + String(definition.detail)
	if free_hunt_remaining > 0.0: text += "\n免费狩猎/双倍冷却速度 %.1f秒" % free_hunt_remaining
	if recast_ready(): text += "\n可追加%d次 · 剩余%.1f秒" % [casts_left, chain_remaining]
	return text

func get_work_multiplier() -> float: return 1.0
func get_facility_work_multiplier(target: Node2D) -> float:
	return preload("res://Scripts/Player/UltimateFacilityBoost.gd").get_multiplier(target) if is_instance_valid(target) else 1.0
func is_control_immune() -> bool: return false
func try_instant_work(_event: StringName, _payload: Dictionary = {}) -> bool: return false
func on_work_completed(_event: StringName) -> void: pass
func get_progress() -> float: return 1.0 - clampf(remaining / maxf(8.0 if index() == 3 else 5.0, 0.01), 0.0, 1.0)
func reset_temporary_state() -> void:
	remaining = 0.0
	windup_remaining = 0.0
	free_hunt_remaining = 0.0
	chain_remaining = 0.0
	casts_left = 0
	slash_flash = 0.0
func draw_feedback() -> void:
	if windup_remaining > 0.0 or slash_flash > 0.0:
		var radius := Defs.hitbox(player) * 2.5
		if index() == 4:
			player.draw_line(Vector2.ZERO, direction * Defs.hitbox(player) * 4.0, Color(1, 0.8, 0.3, 0.18), Defs.hitbox(player) * 1.5)
		else:
			player.draw_circle(Vector2.ZERO, radius, Color(1, 0.8, 0.3, 0.15 if windup_remaining > 0.0 else 0.35))
			player.draw_arc(Vector2.ZERO, radius, 0, TAU, 64, Color("ffdc9b"), 4, true)
