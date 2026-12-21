extends RefCounted

const Defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
var player: CharacterBody2D
var variant_id: StringName = Defs.BIG
var definition: Dictionary = Defs.big_definition()
var remaining: float = 0.0
var stacks: int = 0
var mana_power: float = 0.0
var mana_granted: int = 0

func setup(host: CharacterBody2D, _config: Dictionary = {}) -> void:
	player = host

func set_variant(id: StringName) -> void:
	if id == variant_id: return
	reset_temporary_state()
	variant_id = id
	definition = Defs.big_definition(id)

func tick(delta: float) -> void:
	remaining = maxf(remaining - delta, 0.0)
	if remaining <= 0.0: reset_temporary_state()

func try_activate() -> bool:
	if not player.is_skill_gameplay_active() or (remaining > 0.0 and not player.is_night_skill_practice()): return false
	reset_temporary_state()
	remaining = float(definition.duration)
	player.show_hint(String(definition.name) + " · " + String(definition.detail))
	return true

func reward_bonus() -> Vector2:
	if remaining <= 0.0: return Vector2.ZERO
	var index := Defs.big_index(variant_id)
	var factor := float([1.0, 0.8, 0.65, 0.55][clampi(player.get_tree().get_nodes_in_group("player").size() - 1, 0, 3)])
	var bonus := minf(0.05 + stacks * 0.04, 0.65) if index == 5 else 0.25
	if index == 3: return Vector2(0.8 * factor, 0.0)
	if index == 6: return Vector2(0.0, 0.8 * factor)
	return Vector2.ONE * bonus * factor

func on_served(actor: Node) -> void:
	if remaining <= 0.0: return
	var divinity: RefCounted = player.skill_controller.divinity
	var power := 8.0 if actor == player else 4.0
	if Defs.big_index(variant_id) == 1: power *= 2.0
	if divinity.active():
		divinity.add_power(power)
		if Defs.big_index(variant_id) == 2:
			mana_power += power
			var gained := mini(floori(mana_power / 8.0), 6 - mana_granted)
			if gained > 0:
				player.add_magic(gained)
				mana_granted += gained
				mana_power -= gained * 8.0
	stacks += 1

func get_work_multiplier() -> float: return 1.0
func get_facility_work_multiplier(_target: Node2D) -> float:
	return preload("res://Scripts/Player/UltimateFacilityBoost.gd").get_multiplier(_target) if is_instance_valid(_target) else 1.0
func is_control_immune() -> bool: return false
func try_instant_work(_event: StringName, _payload: Dictionary = {}) -> bool: return false
func on_work_completed(_event: StringName) -> void: pass
func get_progress() -> float: return 1.0 - remaining / maxf(float(definition.duration), 0.01)
func reset_temporary_state() -> void:
	remaining = 0.0
	stacks = 0
	mana_power = 0.0
	mana_granted = 0
func draw_feedback() -> void:
	if remaining > 0.0:
		player.draw_arc(Vector2(0, -30), 64, 0, TAU, 48, Color("e8bd75"), 3, true)
