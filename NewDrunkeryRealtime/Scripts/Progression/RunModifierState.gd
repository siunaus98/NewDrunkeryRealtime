extends RefCounted

const Defs = preload("res://Scripts/Progression/RunModifierDefs.gd")

var run_seed: int = 0
var offer_day: int = -1
var day_offers: Array[Dictionary] = []
var global_choices: Array[Dictionary] = []
var global_history: Array[Dictionary] = []
var global_multipliers: Dictionary = {}
var selected_day: Dictionary = {}
var selected_day_index: int = -1
var resolved_global_day: int = 0
var pending_forges: Array[StringName] = []
var settled_day: int = -1
var permanent_seen: Dictionary = {}
var daily_seen: Dictionary = {}
var shown_global: Dictionary = {}
var shown_daily: Dictionary = {}
var chaos_offers: Dictionary = {}

func reset(seed_value: int = -1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	run_seed = rng.randi() if seed_value < 0 else seed_value
	offer_day = -1
	day_offers.clear()
	global_choices.clear()
	global_history.clear()
	global_multipliers.clear()
	selected_day.clear()
	selected_day_index = -1
	resolved_global_day = 0
	pending_forges.clear()
	settled_day = -1
	permanent_seen.clear()
	daily_seen.clear()
	shown_global.clear()
	shown_daily.clear()
	chaos_offers.clear()

func ensure_offers(day_index: int) -> void:
	if offer_day == day_index:
		return
	offer_day = day_index
	var rng := _rng(day_index, 11)
	day_offers = Defs.difficulty_offers(day_index, rng, daily_seen)
	global_choices.clear()
	if day_index in [1, 3, 5]:
		global_choices = Defs.global_offers(_rng(day_index, 23))
	if shown_daily.has(str(day_index)): day_offers.assign(shown_daily[str(day_index)].duplicate(true))
	if shown_global.has(str(day_index)): global_choices.assign(shown_global[str(day_index)].duplicate(true))

func needs_global_choice(day_index: int) -> bool:
	return day_index in [1, 3, 5] and resolved_global_day < day_index

func show_global_offers(day_index: int) -> Array[Dictionary]:
	ensure_offers(day_index)
	if not needs_global_choice(day_index): return []
	var key := str(day_index)
	if not shown_global.has(key):
		var rng := _rng(day_index, 37)
		var prepared: Array[Dictionary] = []
		var axes: Array = []
		for buff: Dictionary in Defs.global_offers(_rng(day_index, 23)):
			var excluded := axes.duplicate()
			excluded.append(StringName(buff.key))
			var debuff := Defs.Penalties.draw(int(buff.tier), rng, permanent_seen, false, 1.0 + (day_index - 1) * 0.25, excluded)
			if debuff.is_empty(): continue
			buff["debuff"] = debuff
			axes.append(StringName(debuff.key))
			Defs.Penalties.mark_seen(permanent_seen, debuff)
			prepared.append(buff)
		shown_global[key] = prepared.duplicate(true)
	global_choices.assign(shown_global[key].duplicate(true))
	return global_choices.duplicate(true)

func show_daily_offers(day_index: int) -> Array[Dictionary]:
	ensure_offers(day_index)
	var key := str(day_index)
	if not shown_daily.has(key):
		day_offers = Defs.difficulty_offers(day_index, _rng(day_index, 11), daily_seen)
		for entry: Dictionary in day_offers:
			if not entry.get("debuff", {}).is_empty(): Defs.Penalties.mark_seen(daily_seen, entry.debuff, int(entry.difficulty))
		shown_daily[key] = day_offers.duplicate(true)
	day_offers.assign(shown_daily[key].duplicate(true))
	return day_offers.duplicate(true)

func show_chaos_offers(day_index: int) -> Array[Dictionary]:
	var key := str(day_index)
	if not chaos_offers.has(key):
		var offers: Array[Dictionary] = preload("res://Scripts/Progression/NightEventDefs.gd").chaos_choices(hash("chaos:%d:%d" % [run_seed, day_index]), permanent_seen)
		for entry: Dictionary in offers: Defs.Penalties.mark_seen(permanent_seen, entry.debuff)
		chaos_offers[key] = offers.duplicate(true)
	var result: Array[Dictionary] = []
	result.assign(chaos_offers[key].duplicate(true))
	return result

func choose_global(index: int, day_index: int) -> Dictionary:
	show_global_offers(day_index)
	if not needs_global_choice(day_index) or index < 0 or index >= global_choices.size():
		return {}
	var buff := global_choices[index].duplicate(true)
	var debuff: Dictionary = buff.debuff.duplicate(true)
	buff.erase("debuff")
	var pair := {"day_index": day_index, "buff": buff, "debuff": debuff}
	global_history.append(pair)
	resolved_global_day = day_index
	_rebuild_multipliers()
	return pair.duplicate(true)

func choose_day(index: int, day_index: int) -> bool:
	show_daily_offers(day_index)
	if index < 0 or index >= day_offers.size():
		return false
	selected_day = day_offers[index].duplicate(true)
	selected_day_index = day_index
	return true

func multiplier(key: StringName, day_index: int, include_day: bool = true) -> float:
	var result := float(global_multipliers.get(key, 1.0))
	if not include_day or selected_day_index != day_index:
		return result
	var debuff: Dictionary = selected_day.get("debuff", {})
	if StringName(debuff.get("key", &"")) == key and float(debuff.get("multiplier", 1.0)) >= 1.0:
		result += float(debuff.get("multiplier", 1.0)) - 1.0
	if StringName(selected_day.get("reward", &"")) == key:
		result += float(selected_day.get("reward_multiplier", 1.0)) - 1.0
	return result

func penalty_multiplier(key: StringName, day_index: int, include_day: bool = true) -> float:
	var result := 1.0
	for pair: Dictionary in global_history:
		var entry: Dictionary = pair.debuff
		if StringName(entry.key) == key and float(entry.multiplier) < 1.0: result *= float(entry.multiplier)
	var daily: Dictionary = selected_day.get("debuff", {})
	if include_day and selected_day_index == day_index and StringName(daily.get("key", &"")) == key and float(daily.get("multiplier", 1.0)) < 1.0:
		result *= float(daily.multiplier)
	return result

func settle_success(day_index: int) -> void:
	if settled_day == day_index:
		return
	settled_day = day_index
	if selected_day_index == day_index and StringName(selected_day.get("reward", &"")) == &"forge":
		pending_forges.append([&"silver", &"gold", &"diamond"][clampi(int(selected_day.tier) - 1, 0, 2)])

func history_text() -> String:
	var lines: Array[String] = []
	for pair in global_history:
		lines.append("第%d夜：%s；代价：%s" % [int(pair.day_index), pair.buff.description, pair.debuff.description])
	return "\n".join(lines) if not lines.is_empty() else "尚未获得全局强化。"

func snapshot() -> Dictionary:
	return {"run_seed": run_seed, "offer_day": offer_day, "day_offers": day_offers.duplicate(true),
		"global_choices": global_choices.duplicate(true), "global_history": global_history.duplicate(true),
		"selected_day": selected_day.duplicate(true), "selected_day_index": selected_day_index,
		"resolved_global_day": resolved_global_day, "pending_forges": pending_forges.duplicate(), "settled_day": settled_day,
		"permanent_seen": permanent_seen.duplicate(true), "daily_seen": daily_seen.duplicate(true),
		"shown_global": shown_global.duplicate(true), "shown_daily": shown_daily.duplicate(true), "chaos_offers": chaos_offers.duplicate(true)}

func restore(data: Dictionary) -> void:
	run_seed = int(data.get("run_seed", run_seed))
	offer_day = int(data.get("offer_day", -1))
	day_offers.assign(Array(data.get("day_offers", [])).duplicate(true))
	global_choices.assign(Array(data.get("global_choices", [])).duplicate(true))
	global_history.assign(Array(data.get("global_history", [])).duplicate(true))
	selected_day = Dictionary(data.get("selected_day", {})).duplicate(true)
	selected_day_index = int(data.get("selected_day_index", -1))
	resolved_global_day = int(data.get("resolved_global_day", 0))
	pending_forges.assign(data.get("pending_forges", []))
	settled_day = int(data.get("settled_day", -1))
	permanent_seen = Dictionary(data.get("permanent_seen", {})).duplicate(true)
	daily_seen = Dictionary(data.get("daily_seen", {})).duplicate(true)
	shown_global = Dictionary(data.get("shown_global", {})).duplicate(true)
	shown_daily = Dictionary(data.get("shown_daily", {})).duplicate(true)
	chaos_offers = Dictionary(data.get("chaos_offers", {})).duplicate(true)
	for pair: Dictionary in global_history:
		pair.debuff = Defs.Penalties.migrate(pair.debuff)
		Defs.Penalties.mark_seen(permanent_seen, pair.debuff)
	if selected_day.has("debuff"): selected_day.debuff = Defs.Penalties.migrate(selected_day.debuff)
	for entry: Dictionary in day_offers:
		if entry.has("debuff"): entry.debuff = Defs.Penalties.migrate(entry.debuff)
	_rebuild_multipliers()

func _rng(day_index: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%d" % [run_seed, day_index, salt])
	return rng

func _rebuild_multipliers() -> void:
	global_multipliers.clear()
	for pair in global_history:
		for entry: Dictionary in [pair.buff, pair.debuff]:
			if entry == pair.debuff and float(entry.multiplier) < 1.0: continue
			var key := StringName(entry.key)
			global_multipliers[key] = float(global_multipliers.get(key, 1.0)) + float(entry.multiplier) - 1.0
