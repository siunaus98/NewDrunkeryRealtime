extends RefCounted

const Defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
var player: CharacterBody2D
var clock: float = 0.0
var rng := RandomNumberGenerator.new()

func setup(host: CharacterBody2D) -> void:
	player = host
	rng.randomize()

func flow() -> Node:
	return player._get_level_flow_controller() if is_instance_valid(player) else null

func progression() -> RefCounted:
	var level := flow()
	return level.progression_state if level != null else null

func state() -> Dictionary:
	var progress := progression()
	if progress == null: return {}
	var key := str(player.get_instance_id())
	if not progress.character_states.has(key):
		progress.character_states[key] = {"power": 0.0, "stage": 0, "growth": 0, "move": 0.0, "work": 0.0, "health": 0, "attack": 0, "refresh": 0, "refresh_day": -1}
	progress.character_states[key]["actor_key"] = String(player.get_meta("player_slot", "1"))
	return progress.character_states[key]

func active() -> bool:
	var level := flow()
	return level != null and level.run_context != null and level.run_context.state in [LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK] and not player.get_tree().paused

func stage() -> int:
	return int(state().get("stage", 0))

func tick(delta: float) -> void:
	clock += maxf(delta, 0.0)
	var data := state()
	var progress := progression()
	if data.is_empty() or progress == null: return
	if stage() >= 1 and int(data.refresh_day) != progress.day_index:
		data.refresh_day = progress.day_index
		data.refresh = 1

func add_power(amount: float) -> void:
	if amount <= 0.0 or not active(): return
	var data := state()
	if data.is_empty(): return
	data.power = float(data.power) + amount
	while int(data.stage) < Defs.THRESHOLDS.size() and float(data.power) >= Defs.THRESHOLDS[int(data.stage)]:
		data.stage = int(data.stage) + 1
		if int(data.stage) == 1:
			data.refresh = 1
			data.refresh_day = progression().day_index
		elif int(data.stage) == 2:
			flow().add_magic_capacity_bonus(2)
		elif int(data.stage) == 5:
			flow().add_magic_regen_multiplier(1.2)
		player.show_hint("神权回收 · " + Defs.STAGES[int(data.stage) - 1])
	var growth := maxi(floori((float(data.power) - 1500.0) / 100.0), 0) if stage() >= 7 else 0
	while int(data.growth) < growth:
		data.growth = int(data.growth) + 1
		match rng.randi_range(0, 3):
			0:
				data.health = int(data.health) + 5
				player.combat_controller.bonus_max_health += 5
				player.combat_controller.current_health += 5
			1:
				data.attack = int(data.attack) + 3
				player.combat_controller.bonus_attack_damage += 3
			2: data.move = float(data.move) + 0.005
			3: data.work = float(data.work) + 0.01

func on_energy_event(event: StringName, quality: Dictionary) -> void:
	# Facility collections without a source region are not outdoor harvesting.
	if event in [&"kill", &"forage"] and quality.has("source_region"):
		add_power(Defs.region_power(StringName(quality.source_region)))

func total_move_bonus() -> float:
	return (0.15 if stage() >= 4 else 0.0) + float(state().get("move", 0.0))

func total_work_bonus() -> float:
	return (0.2 if stage() >= 3 else 0.0) + float(state().get("work", 0.0))

func summary() -> String:
	var data := state()
	var current := float(data.get("power", 0.0))
	var unlocked := stage()
	if unlocked < 7:
		return "神力 %.1f / %d · %d/7\n下一档：%s" % [current, Defs.THRESHOLDS[unlocked], unlocked, Defs.STAGES[unlocked]]
	return "神力 %.1f · 神权已回收\n超额成长 %d 次 · 再获 %.1f 神力成长" % [current, int(data.get("growth", 0)), 100.0 - fposmod(current - 1500.0, 100.0)]
