extends RefCounted

const Defs = preload("res://Scripts/Player/LuckyDiceDefs.gd")
const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")

## Result is determined once before payment. Animation has no gameplay callbacks.
## Future character blessings can subscribe here without modifying order delivery.
signal rolled(face: int)

var player: CharacterBody2D
var rng := RandomNumberGenerator.new()
var move_remaining := 0.0
var move_bonus := Defs.MOVE_BONUS
var last_effects: Dictionary = {}
var last_face := 0

func setup(actor: CharacterBody2D) -> void:
	player = actor
	rng.randomize()

func is_enabled() -> bool:
	return is_instance_valid(player) and StringName(player.get_meta("selected_character_id", &"chi_baobao")) == &"chi_baobao"

func tick(delta: float) -> void:
	move_remaining = maxf(move_remaining - maxf(delta, 0.0), 0.0)

func reset() -> void:
	move_remaining = 0.0
	move_bonus = Defs.MOVE_BONUS
	last_face = 0

func get_move_multiplier() -> float:
	return 1.0 + move_bonus if is_enabled() and move_remaining > 0.0 else 1.0

## Invoked once when a customer's complete order sequence is finished.
func on_customer_completed(rewards: Dictionary) -> Dictionary:
	var result := rewards.duplicate(true)
	if not is_enabled() or not player.is_inside_tree() or player.get_tree().paused:
		return result
	var faces: Array[int] = _roll_faces()
	for face in faces:
		last_face = face
		_apply_face(result, face)
	return result

func _roll_faces() -> Array[int]:
	if player.has_blessing_title("赌怪！"):
		return [1 if rng.randi_range(0, 1) == 0 else 6, 1 if rng.randi_range(0, 1) == 0 else 6]
	var face := _roll_face()
	if player.has_blessing_title("作弊骰") and face == 1:
		face = 6
	var result: Array[int] = [face]
	if player.has_blessing_title("奖励骰"):
		while face == 6:
			face = _roll_face()
			if player.has_blessing_title("作弊骰") and face == 1: face = 6
			result.append(face)
	return result

func _roll_face() -> int:
	return rng.randi_range(3, 6) if player.has_blessing_title("禁魔三角骰") else rng.randi_range(1, 6)

func _apply_face(result: Dictionary, face: int) -> void:
	var effects := Defs.effects(face)
	var factor := 2.0 if player.has_blessing_title("加注骰") and face in [2, 3, 4, 5] else 1.0
	if player.has_blessing_title("禁魔三角骰") and face == 6:
		# The triangular die excludes the magic result, then doubles effects 3–5.
		effects.magic = false
		factor = 2.0
	if effects.magic:
		player.add_magic(roundi(Defs.MAGIC_RECOVERY * factor))
	if effects.move:
		move_bonus = Defs.MOVE_BONUS * factor
		move_remaining = Defs.MOVE_DURATION * factor
	if effects.energy and player.skill_controller != null:
		player.skill_controller.add_energy(Energy.CAPACITY * Defs.ENERGY_FRACTION * factor)
	if effects.gold:
		result["gold_reward"] = roundi(float(result.get("gold_reward", 0)) * (1.0 + (Defs.GOLD_MULTIPLIER - 1.0) * factor))
	last_effects = {"magic": roundi(Defs.MAGIC_RECOVERY * factor) if effects.magic else 0, "move": roundi(Defs.MOVE_BONUS * factor * 100) if effects.move else 0, "energy": roundi(Defs.ENERGY_FRACTION * factor * 100) if effects.energy else 0, "gold": roundi((Defs.GOLD_MULTIPLIER - 1) * factor * 100) if effects.gold else 0}
	result["lucky_dice_face"] = face
	rolled.emit(face)
