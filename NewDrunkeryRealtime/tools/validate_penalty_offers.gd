extends SceneTree

const State = preload("res://Scripts/Progression/RunModifierState.gd")
const Penalties = preload("res://Scripts/Progression/RunPenaltyDefs.gd")
var failures: Array[String] = []
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _initialize() -> void:
	var state := State.new()
	state.reset(19)
	state.ensure_offers(1)
	check(state.permanent_seen.is_empty() and state.daily_seen.is_empty(), "Generating hidden candidates consumes no seen slots")
	var shown: Dictionary = {}
	for day in [1, 3, 5]:
		var offers: Array[Dictionary] = state.show_global_offers(day)
		check(offers.size() == 3, "Each contract night displays three complete pairs")
		for offer: Dictionary in offers:
			var slot := "%s:%s" % [offer.tier, offer.debuff.key]
			check(not shown.has(slot), "Previously displayed permanent penalty never returns at the same tier")
			shown[slot] = true
			var expected := Penalties.effect(offer.debuff.key, offer.tier, false, 1 + (day - 1) * 0.25)
			check(is_equal_approx(offer.debuff.multiplier, expected.multiplier), "Night-specific strength is applied to the penalty")
		check(state.show_global_offers(day) == offers, "Reopening preserves all visible contract pairs")
		var pair: Dictionary = state.choose_global(0, day)
		check(pair.debuff == offers[0].debuff, "Selection applies the exact displayed cost without another roll")
		check(state.choose_global(0, day).is_empty(), "A contract can only be claimed once")
		if day == 3:
			var chaos: Array[Dictionary] = state.show_chaos_offers(day)
			for offer: Dictionary in chaos:
				var slot := "%s:%s" % [offer.tier, offer.debuff.key]
				check(not shown.has(slot), "Prankster shares the permanent seen pool")
				shown[slot] = true
				var expected := Penalties.effect(offer.debuff.key, offer.tier, false, 2)
				check(is_equal_approx(offer.debuff.multiplier, expected.multiplier), "Prankster always uses fifth-night penalty strength")
			check(state.show_chaos_offers(day) == chaos, "Prankster reopening preserves the displayed choices")
	for day in range(7): check(state.needs_global_choice(day) == false, "Resolved or non-contract night never blocks progression")
	var daily_shown: Dictionary = {}
	for day in [1, 2, 4, 5]:
		var offers: Array[Dictionary] = state.show_daily_offers(day)
		check(offers.size() == 3, "Normal service offers safe, medium and hard choices")
		for offer: Dictionary in offers:
			if offer.difficulty == 0: continue
			var slot := "%s:%s" % [offer.difficulty, offer.debuff.key]
			check(not daily_shown.has(slot), "Daily seen penalties are excluded independently by difficulty")
			daily_shown[slot] = true
		check(state.show_daily_offers(day) == offers, "Daily reopening does not consume more penalties")
	var restored := State.new()
	restored.restore(state.snapshot())
	check(restored.snapshot() == state.snapshot(), "All shown pairs, pools and history survive snapshots")
	check(is_equal_approx(Penalties.effect(&"enemy_attack", 3, false, 2).multiplier, 1.8), "Prankster top enemy attack cost is exactly eighty percent")
	check(is_equal_approx(Penalties.effect(&"forage", 2, true).multiplier, 0.7), "Thirty percent gathering efficiency loss leaves seventy percent speed")
	var expected_daily := [[0.20, 0.40], [0.30, 0.60], [-0.15, -0.30], [-0.10, -0.20], [-0.20, -0.40], [0.10, 0.20], [0.25, 0.50], [-0.10, -0.20], [-0.15, -0.30], [-0.15, -0.30]]
	var expected_global := [[0.10, 0.15, 0.20], [0.20, 0.30, 0.40], [-0.10, -0.15, -0.20], [-0.05, -0.08, -0.12], [-0.10, -0.15, -0.20], [0.05, 0.08, 0.12], [0.12, 0.18, 0.24], [-0.05, -0.08, -0.12], [-0.08, -0.12, -0.16], [-0.08, -0.12, -0.16]]
	for index in range(Penalties.ROWS.size()):
		var axis: StringName = Penalties.ROWS.keys()[index]
		for rank in range(1, 3): check(is_equal_approx(Penalties.effect(axis, rank, true).multiplier, 1 + expected_daily[index][rank - 1]), "Daily numeric contract for " + String(axis))
		for tier in range(1, 4):
			for scale in [1.0, 1.5, 2.0]: check(is_equal_approx(Penalties.effect(axis, tier, false, scale).multiplier, 1 + expected_global[index][tier - 1] * scale), "Permanent numeric contract for " + String(axis))
	var before_selection: Dictionary = state.snapshot()
	var isolated := State.new()
	isolated.reset(10)
	var first: Array[Dictionary] = isolated.show_global_offers(1)
	var reloaded := State.new()
	reloaded.restore(isolated.snapshot())
	check(reloaded.show_global_offers(1) == first, "Unselected but shown offers survive a save and reload")
	check(reloaded.permanent_seen == isolated.permanent_seen, "Reload never consumes another candidate set")
	var events := preload("res://Scripts/Progression/NightEventState.gd").new()
	var event_choice: Dictionary = isolated.show_chaos_offers(1)[0]
	events.apply_chaos(event_choice, 1)
	var event_copy := preload("res://Scripts/Progression/NightEventState.gd").new()
	event_copy.restore(events.snapshot())
	check(event_copy.snapshot() == events.snapshot() and event_copy.temporary_debuff.is_empty(), "Permanent prankster penalties survive a save without temporary expiration")
	check(before_selection == state.snapshot(), "Read-only checks never mutate live offer history")
	print("PENALTY OFFERS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
