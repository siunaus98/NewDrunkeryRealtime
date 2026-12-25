extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const SmallSkills = preload("res://Scripts/Player/SmallSkillDefs.gd")
var failures: Array[String] = []

class TrackedSlot extends "res://Scripts/UI/SkillCooldownSlot.gd":
	var updates: int = 0
	func set_slot_state(value: float, remaining: float, key: String = "") -> void:
		updates += 1
		super.set_slot_state(value, remaining, key)

class TrackedHud extends "res://Scripts/UI/RunStatusHud.gd":
	var updates: int = 0
	var fill_updates: int = 0
	func set_gold(value: int) -> void:
		updates += 1
		super.set_gold(value)
	func set_level(value: int) -> void:
		updates += 1
		super.set_level(value)
	func set_blessing_points(value: int) -> void:
		updates += 1
		super.set_blessing_points(value)
	func set_xp(value: int, ratio: float = 0.0, needed: int = 0) -> void:
		updates += 1
		super.set_xp(value, ratio, needed)
	func set_reputation(value: int, maximum: int, danger: bool = false) -> void:
		updates += 1
		super.set_reputation(value, maximum, danger)
	func set_magic(value: int, maximum: int, cost: int = 0, affordable: bool = true) -> void:
		updates += 1
		super.set_magic(value, maximum, cost, affordable)
	func _set_magic_segment_fill(segment: ColorRect, fraction: float) -> void:
		fill_updates += 1
		super._set_magic_segment_fill(segment, fraction)

class HudPlayer extends Node:
	var skill_controller := preload("res://Scripts/Player/PlayerSkillController.gd").new()
	func _init() -> void:
		skill_controller.small = preload("res://Scripts/Player/PlayerSmallSkillController.gd").new()
		skill_controller.small.definition = SmallSkills.get_definition(SmallSkills.BASE)
		skill_controller.big = preload("res://Scripts/Player/PlayerBigSkillController.gd").new()
		skill_controller.big.definition = preload("res://Scripts/Player/BigSkillDefs.gd").get_definition(&"steady_pot")
	func get_small_skill_display_data() -> Dictionary:
		return skill_controller.small.definition
	var preview_cost: int = 0
	var dash_progress: float = 1.0
	var dash_remaining: float = 0.0
	var dash_cost: int = 1
	var small_progress: float = 1.0
	var small_remaining: float = 0.0
	var big_progress: float = 0.0
	var big_remaining: float = 0.0
	var skill_id: StringName = SmallSkills.BASE
	var skill_cost: int = 2
	func get_carried_facility_magic_cost() -> int:
		return preview_cost
	func get_dash_cooldown_progress() -> float:
		return dash_progress
	func get_dash_cooldown_remaining() -> float:
		return dash_remaining
	func get_dash_magic_cost() -> int:
		return dash_cost
	func get_small_skill_progress() -> float:
		return small_progress
	func get_small_skill_remaining() -> float:
		return small_remaining
	func get_big_skill_progress() -> float:
		return big_progress
	func get_big_skill_remaining() -> float:
		return big_remaining
	func get_small_skill_display_id() -> StringName:
		return skill_id
	func get_small_skill_display_cost() -> int:
		return skill_cost

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var hud := TrackedHud.new()
	root.add_child(hud)
	hud.set_process(false)
	var player := HudPlayer.new()
	root.add_child(player)
	var dash := TrackedSlot.new()
	var small := TrackedSlot.new()
	var big := TrackedSlot.new()
	root.add_child(dash)
	root.add_child(small)
	root.add_child(big)
	hud.action_slot_dash.queue_free()
	hud.skill_slot_small.queue_free()
	hud.skill_slot_big.queue_free()
	hud.action_slot_dash = dash
	hud.skill_slot_small = small
	hud.skill_slot_big = big
	var context := Context.new()
	context.state = Context.LevelState.WAVE_ACTIVE
	var progress := Progression.new()
	progress.gold = 34
	progress.level = 3
	progress.blessing_points = 2
	progress.xp = 5
	progress.xp_for_next_level = 20
	hud.update_run_status(context, progress, player, 3, 8)
	hud.set_magic_recovery_progress(0.0)
	hud.updates = 0
	hud.fill_updates = 0
	dash.updates = 0
	small.updates = 0
	big.updates = 0
	for frame in range(120):
		hud.update_run_status(context, progress, player, 3, 8)
		hud.set_magic_recovery_progress(0.0)
	check(hud.updates == 0 and hud.fill_updates == 0, "120 unchanged status synchronizations must skip statistic and mana geometry updates.")
	check(dash.updates == 0 and small.updates == 0 and big.updates == 0, "Ready skills and unchanged energy must not regenerate labels or queue redraws.")
	progress.gold += 9
	hud.update_run_status(context, progress, player, 3, 8)
	check(hud.updates == 1 and hud.gold_value_label.text == "43", "Changing gold updates only gold.")
	progress.level = 4
	progress.blessing_points = 7
	progress.xp = 10
	progress.xp_for_next_level = 40
	context.reputation = 23
	context.danger_active = true
	hud.update_run_status(context, progress, player, 3, 8)
	check(hud.xp_level_label.text == "Lv 4 · ✦ 7" and hud.xp_value_label.text == "10 / 40" and hud.reputation_state_label.text == "危险", "Progression and danger changes remain immediate.")
	hud.set_magic_recovery_progress(0.5)
	check(is_equal_approx(hud.magic_segment_fills[3].size.y, hud.magic_segments[3].size.y * 0.5), "Recovery changes update the partial mana point.")
	hud.update_run_status(context, progress, player, 4, 8)
	hud.set_magic_recovery_progress(0.0)
	check(not hud.magic_segment_fills[4].visible and hud.magic_segment_fills[3].visible, "Completing a mana point resets the next point to empty.")
	player.preview_cost = 2
	hud.update_run_status(context, progress, player, 4, 8)
	var before: Color = hud.magic_segment_fills[2].color
	await create_timer(0.09).timeout
	hud._process(0.0)
	check(before != hud.magic_segment_fills[2].color, "Affordable preview still flashes while its cost is unchanged.")
	player.preview_cost = 6
	hud.update_run_status(context, progress, player, 4, 8)
	check(not hud.magic_preview_can_afford and hud.magic_value_label.text == "4 / 8  -6", "Unaffordable preview remains visible without spending mana.")
	player.preview_cost = 0
	hud.update_run_status(context, progress, player, 4, 100)
	await process_frame
	check(hud.magic_segments.size() == 100 and hud.magic_segment_fills.size() == 100 and hud.magic_fill_holder.get_children().filter(func(node: Node) -> bool: return node is ColorRect).size() == 100, "Capacity changes replace mana segments without retaining old segments; outline is separate.")
	check(hud.magic_segment_fills[0].color == Color(0.24, 0.72, 1.0, 1.0), "Cancelling preview restores the normal mana color.")
	player.dash_progress = 0.5
	player.dash_remaining = 0.25
	player.small_progress = 0.4
	player.small_remaining = 6.0
	player.big_progress = 1.0
	player.big_remaining = 2.5
	player.skill_cost = 5
	player.dash_cost = 0
	player.skill_id = SmallSkills.KITCHEN
	hud.sync_skill_states(player)
	check(is_equal_approx(hud.action_slot_dash.progress, 0.5) and is_equal_approx(hud.skill_slot_small.remaining_seconds, 6.0), "Dash and small-skill cooldowns continue updating.")
	check(hud.skill_slot_big.cooldown_label.text.contains("2.5") and hud.action_slot_dash.magic_cost == 0 and hud.skill_slot_small.magic_cost == 5, "Energy buff timer and costs update independently of cooldowns.")
	check(dash.updates == 1 and small.updates == 1 and big.updates == 1, "Changed skill states refresh exactly once each.")
	check(small.tooltip_text == SmallSkills.get_description(SmallSkills.KITCHEN), "Changing the skill variant refreshes its description.")
	# Public setters must not leave the synchronizer's cache stale.
	hud.set_gold(999)
	hud.set_magic(1, 8)
	hud.update_run_status(context, progress, player, 4, 100)
	check(hud.gold_value_label.text == "43" and hud.magic_segments.size() == 100, "Live state supersedes a temporary direct HUD update.")
	hud.clear_status()
	hud.update_run_status(context, progress, player, 4, 100)
	check(hud.visible and hud.gold_value_label.text == "43" and hud.current_blessing_points == 7, "Cleared HUD restores unchanged gameplay values.")
	hud.update_day_clock(context, 120.0, 60.0, 180.0)
	hud.update_day_clock(context, 119.25, 60.0, 180.0)
	check(is_equal_approx(hud.day_clock.progress_layer.remaining, 119.25), "The clock still receives subsecond changes.")
	player.queue_free()
	dash.queue_free()
	small.queue_free()
	big.queue_free()
	hud.queue_free()
	await process_frame
	print("RUN HUD UPDATES: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
