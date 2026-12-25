extends RefCounted

const Defs = preload("res://Scripts/Player/NefertitiSkillDefs.gd")
const Rules = preload("res://Scripts/Player/NefertitiRules.gd")
var player: CharacterBody2D
var variant_id: StringName = Defs.SMALL
var definition: Dictionary = Defs.small_definition()
var cooldown_duration: float = 6.0
var cooldown_remaining: float = 0.0
var buff_remaining: float = 0.0
var buff_duration: float = 1.0
var second_remaining: float = 0.0
var return_origin := Vector2.ZERO
var paid_health: int = 0
var paid_magic: int = 0
var refunded: bool = false
var any_kill: bool = false
var any_hit: bool = false

func setup(host: CharacterBody2D, _config: Dictionary = {}) -> void: player = host
func index() -> int: return Defs.small_index(variant_id)
func runtime() -> RefCounted: return player.skill_controller.nfertiti
func second_ready() -> bool: return index() == 6 and second_remaining > 0.0
func free_cast() -> bool: return player.skill_controller.big.free_hunt_remaining > 0.0
func health_cost() -> int: return maxi(ceili(player.get_current_max_health() * 0.08), 1)

func set_variant(id: StringName) -> void:
	if id == variant_id: return
	reset_temporary_state()
	variant_id = id
	definition = Defs.small_definition(id)
	definition.cost = 2 if index() == 5 else 0

func tick(delta: float, cooldown_rate: float) -> void:
	var rate := cooldown_rate * (2.0 if free_cast() else 1.0)
	cooldown_remaining = maxf(cooldown_remaining - delta * rate, 0.0)
	second_remaining = maxf(second_remaining - delta, 0.0)
	if player.is_downed(): second_remaining = 0.0

func try_activate(_cooldown_multiplier: float = 1.0) -> bool:
	if not player.is_skill_gameplay_active() or runtime().motion_active() or player.skill_controller.big.windup_remaining > 0.0 or player.has_meta("facility_vehicle"): return false
	var returning := second_ready()
	if not returning and cooldown_remaining > 0.0 and not player.is_night_skill_practice(): return false
	var flow: Node = player._get_level_flow_controller()
	if flow == null: return false
	if index() == 1 and flow.magic_current >= flow.magic_max: return false
	paid_health = 0
	paid_magic = 0
	refunded = false
	any_kill = false
	any_hit = false
	if not returning and not free_cast():
		if index() == 5:
			if not player.try_spend_magic(2): return false
			paid_magic = 2
		else:
			var cost := health_cost()
			if player.combat_controller.current_health <= cost:
				player.show_hint("生命不足，狩猎不会使自己倒地")
				return false
			paid_health = cost
			player.combat_controller.current_health -= cost
			player.combat_controller._update_health_label()
	if index() == 1:
		player.add_magic(2)
		cooldown_remaining = 0.0 if player.is_night_skill_practice() else 6.0
		player.show_hint("猎步回息 · 魔力 +2")
		return true
	var direction: Vector2 = player.global_position.direction_to(return_origin) if returning else player.get_aim_direction_world()
	if returning: second_remaining = 0.0
	else:
		return_origin = player.global_position
		if index() == 6: second_remaining = 4.0
		cooldown_remaining = 0.0 if player.is_night_skill_practice() else 6.0
	var cells := 6.0 if index() == 2 else 3.0
	var damage := 6.0 if index() == 2 else (2.0 if index() == 6 else 3.0)
	runtime().start_motion(&"small", direction, cells, 0.45 if index() == 2 else 0.3, damage, 1.0)
	return true

func on_hit(target: Node, receipt: Dictionary) -> void:
	any_hit = any_hit or bool(receipt.hit)
	any_kill = any_kill or bool(receipt.kill)
	if index() == 4 and bool(receipt.hit) and not bool(receipt.kill): Rules.mark(target)

func motion_finished() -> void:
	if refunded: return
	refunded = true
	if index() == 3 and any_kill:
		player.combat_controller.current_health = mini(player.combat_controller.current_health + paid_health, player.get_current_max_health())
		player.combat_controller._update_health_label()
		player.add_magic(2)
	elif index() == 5 and any_hit and paid_magic > 0: player.adjust_skill_magic(paid_magic)

func status_text() -> String:
	var cost := "无消耗" if free_cast() or second_ready() else ("消耗2魔力" if index() == 5 else "消耗8%%最大生命（当前%d）" % health_cost())
	var result := String(definition.name) + " · " + cost + "\n" + String(definition.detail)
	if second_ready(): result += "\n%.1f秒内可免费返回" % second_remaining
	return result

func get_personal_bonus() -> float: return 0.0
func before_motion(_direction: Vector2) -> void: pass
func after_motion(_direction: Vector2, _from: Vector2, _to: Vector2, _distance: float) -> void: pass
func on_work_completed(_event: StringName) -> void: pass
func reset_temporary_state() -> void:
	cooldown_remaining = 0.0
	second_remaining = 0.0
	paid_health = 0
	paid_magic = 0
	refunded = false
	any_hit = false
	any_kill = false
	if is_instance_valid(player) and runtime() != null: runtime().cancel_motion()
func draw_feedback() -> void:
	runtime().draw_feedback()
	if second_ready(): player.draw_arc(player.to_local(return_origin), 28, 0, TAU, 32, Color("ffe5a0"), 3, true)
