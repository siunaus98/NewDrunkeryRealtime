extends RefCounted

const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")
const SmallSkill = preload("res://Scripts/Player/PlayerSmallSkillController.gd")
const BigSkill = preload("res://Scripts/Player/PlayerBigSkillController.gd")
const Field = preload("res://Scripts/Player/SmallSkillField.gd")
const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const SMALL_SKILL_KEY_LABEL := "U"
const BIG_SKILL_KEY_LABEL := "I"

var player: CharacterBody2D
var small: RefCounted
var big: RefCounted
var divinity: RefCounted
var nfertiti: RefCounted
var ultimate_energy: float = 0.0
var work_efficiency_multiplier: float = 1.0
var total_work_multiplier: float = 1.0
var night_practice_used := false
var night_ultimate_energy: float = Energy.CAPACITY
var night_energy_supply_remaining := 0.0

func setup(new_player: CharacterBody2D, config: Dictionary = {}) -> void:
	player = new_player
	small = SmallSkill.new()
	small.setup(player, config)
	big = BigSkill.new()
	big.setup(player, config)

func tick(delta: float) -> void:
	if divinity != null and not player.get_tree().paused:
		divinity.tick(delta)
	if nfertiti != null and not player.get_tree().paused:
		nfertiti.tick(delta)
	if player.get_tree().paused or not player.is_skill_gameplay_active():
		if (divinity != null or nfertiti != null) and not player.get_tree().paused:
			small.tick(delta, 1.0)
			big.tick(delta)
		return
	if night_practice_used and not player.is_night_skill_practice(): finish_night_practice()
	if player.is_night_skill_practice():
		night_energy_supply_remaining = maxf(night_energy_supply_remaining - delta, 0.0)
		if night_energy_supply_remaining <= 0.0:
			night_ultimate_energy = Energy.CAPACITY
	var cooldown_rate: float = 1.0
	var blessing_runtime: RefCounted = player.get_blessing_controller()
	if blessing_runtime != null:
		cooldown_rate = blessing_runtime.get_skill_cooldown_rate_multiplier()
	small.tick(delta, cooldown_rate)
	big.tick(delta)
	if not player.is_night_skill_practice(): add_energy(Energy.PASSIVE_PER_SECOND * maxf(delta, 0.0))

func add_energy(amount: float) -> void:
	if divinity != null:
		if big.remaining > 0.0: return
		if divinity.stage() >= 7: amount *= 1.5
	if is_instance_valid(player) and player.is_inside_tree() and player.is_night_skill_practice(): return
	if is_instance_valid(player) and player.is_inside_tree() and player.get_tree().paused:
		return
	ultimate_energy = clampf(ultimate_energy + maxf(amount, 0.0), 0.0, Energy.CAPACITY)

func try_activate_small() -> bool:
	if player.is_downed():
		return false
	var activated: bool = small.try_activate(1.0)
	if activated:
		notify_small_activated()
		if nfertiti != null: nfertiti.on_small_cast()
	return activated

func notify_small_activated() -> void:
	player.blessing_controller.on_skill_cast(false, player.is_night_skill_practice())
	if player.is_night_skill_practice(): night_practice_used = true

func select_character(id: StringName) -> void:
	if id == &"vanilla" and divinity == null:
		divinity = preload("res://Scripts/Player/VanillaDivinity.gd").new()
		divinity.setup(player)
		small = preload("res://Scripts/Player/VanillaSmallSkillController.gd").new()
		small.setup(player)
		big = preload("res://Scripts/Player/VanillaBigSkillController.gd").new()
		big.setup(player)
	elif id == &"nefertiti" and nfertiti == null:
		nfertiti = preload("res://Scripts/Player/NefertitiPassiveController.gd").new()
		nfertiti.setup(player)
		small = preload("res://Scripts/Player/NefertitiSmallSkillController.gd").new()
		small.setup(player)
		big = preload("res://Scripts/Player/NefertitiBigSkillController.gd").new()
		big.setup(player)

func set_small_variant(id: StringName) -> void:
	small.set_variant(id)
	if nfertiti != null: nfertiti.on_small_variant_changed()

func set_big_variant(id: StringName) -> void:
	big.set_variant(id)

func get_big_variant_id() -> StringName:
	return big.variant_id

func try_activate_big() -> bool:
	var practice: bool = player.is_night_skill_practice()
	var recast: bool = nfertiti != null and big.recast_ready()
	if not player.is_skill_gameplay_active() or (not practice and not recast and ultimate_energy < Energy.CAPACITY):
		return false
	if not big.try_activate():
		return false
	if recast: return true
	player.blessing_controller.on_skill_cast(true, practice)
	if practice:
		night_practice_used = true
		night_ultimate_energy = 0.0
		night_energy_supply_remaining = 0.25
	else: ultimate_energy = 0.0
	if nfertiti != null: nfertiti.on_big_cast()
	return true

func finish_night_practice() -> void:
	if not night_practice_used: return
	small.reset_temporary_state()
	big.reset_temporary_state()
	if nfertiti != null: nfertiti.reset_day_state()
	for field: Node in player.get_tree().get_nodes_in_group("small_skill_fields"):
		if field.owner_player == player:
			field.remaining = 0.0
			if not field.is_queued_for_deletion(): field.queue_free()
	night_practice_used = false
	night_ultimate_energy = Energy.CAPACITY
	night_energy_supply_remaining = 0.0

func get_move_speed_multiplier() -> float:
	return 1.0 + small.get_personal_bonus() + Field.get_movement_bonus(player)

func get_cook_progress_multiplier() -> float:
	return get_work_progress_multiplier()

func get_work_progress_multiplier() -> float:
	return maxf(get_ordinary_work_multiplier(), 0.01) * total_work_multiplier

func get_ordinary_work_multiplier() -> float:
	return work_efficiency_multiplier + big.get_work_multiplier() - 1.0

func get_facility_work_multiplier(target: Node2D) -> float:
	return big.get_facility_work_multiplier(target) if big != null and big.has_method("get_facility_work_multiplier") else 1.0

func consume_instant_work(process_state: StringName = &"", station_state: StringName = &"", payload: Dictionary = {}, base_seconds: float = 0.0) -> bool:
	var event: StringName = &"cut"
	if ItemDefinitions.get_process_family(station_state) == &"grind":
		event = &"grind_fine" if ItemDefinitions.normalize_process_state(process_state) == ItemDefinitions.PROCESS_STATE_GRIND_COARSE else &"grind_coarse"
	elif process_state in [&"order", &"wash", &"cut", &"collect", &"repair", &"forage"]:
		event = process_state
	return player.blessing_controller.try_instant_work(event) or big.try_instant_work(event, payload) or (divinity != null and small.try_instant_work(base_seconds))

func on_work_completed(event: StringName) -> void:
	small.on_work_completed(event)
	big.on_work_completed(event)

func is_control_immune() -> bool:
	return big.is_control_immune()

func apply_forged_attribute(option: Dictionary) -> void:
	match StringName(option.get("attribute_id", &"")):
		&"work_efficiency":
			work_efficiency_multiplier += float(option.get("fixed", 0.0)) / 100.0
			total_work_multiplier += float(option.get("total_work", 0.0))

func reset_temporary_state() -> void:
	if nfertiti != null: nfertiti.reset_day_state()
	# Energy belongs to the run and survives day/night station resets.
	finish_night_practice()
	small.reset_temporary_state()
	big.reset_temporary_state()
	night_practice_used = false

func get_small_skill_progress() -> float:
	if nfertiti != null and small.second_ready(): return 1.0
	if player.is_night_skill_practice(): return 1.0
	return clampf(1.0 - small.cooldown_remaining / maxf(small.cooldown_duration, 0.01), 0.0, 1.0)

func get_small_skill_remaining() -> float:
	if nfertiti != null and small.second_ready(): return 0.0
	return 0.0 if player.is_night_skill_practice() else small.cooldown_remaining

func get_small_move_buff_progress() -> float:
	return clampf(1.0 - small.buff_remaining / maxf(small.buff_duration, 0.01), 0.0, 1.0)

func is_small_move_buff_active() -> bool:
	return get_move_speed_multiplier() > 1.0

func get_big_skill_progress() -> float:
	if player.is_night_skill_practice(): return night_ultimate_energy / Energy.CAPACITY
	return ultimate_energy / Energy.CAPACITY

func get_big_skill_remaining() -> float:
	return big.remaining

func get_big_skill_buff_progress() -> float:
	return big.get_progress()

func is_big_skill_buff_active() -> bool:
	return big.remaining > 0.0
