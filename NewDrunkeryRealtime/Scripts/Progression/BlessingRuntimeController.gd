extends RefCounted

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const BlessingDefs = preload("res://Scripts/Progression/BlessingDefs.gd")
const Eligibility = preload("res://Scripts/Progression/BlessingEligibility.gd")
const Refs = preload("res://Scripts/Core/LevelRefs.gd")
const Feedback = preload("res://Scripts/UI/ProcFeedback.gd")

signal effect_triggered(title: String, detail: String)

func notify_effect(title: String, detail: String) -> void:
	effect_triggered.emit(title, detail)
	Feedback.show_for(player, title, detail)

var player: CharacterBody2D
var owned: Dictionary = {}
var temporary: Dictionary = {}
var counters: Dictionary = {}
var timers: Dictionary = {}
var cooldowns: Dictionary = {}
var rng := RandomNumberGenerator.new()
var runtime_clock := 0.0
var day_elapsed := 0.0
var continuous_move_time := 0.0
var still_time := 0.0
var last_position := Vector2.ZERO
var last_zone_id: StringName = &""
var last_dash_active := false
var today_luck_stat: StringName = &""
var shield_amount := 0.0
var shield_remaining := 0.0
var turtle_shield := 0.0
var turtle_remaining := 0.0
var pending_next_attack_multiplier := 1.0
var current_attack_multiplier := 1.0
var light_combo_target_id := 0
var light_combo_stacks := 0
var light_combo_remaining := 0.0
var rhythm_stacks := 0
var attack_hit_counted := false
var last_manual_process_family: StringName = &""
var last_dish_id: StringName = &""
var same_dish_stacks := 0
var varied_dish_stacks := 0
var lazy_gold_elapsed := 0.0
var collector_elapsed := 0.0
var dash_cost_paid := 0
var last_magic_refund := 0
var dodge_rewarded := false
var perfect_release := false
var full_flash_done := false

func setup(actor: CharacterBody2D) -> void:
	player = actor
	rng.randomize()
	last_position = player.global_position

func set_owned_blessings(ids: Array[StringName]) -> void:
	owned.clear()
	for id in ids:
		if BlessingDefs.is_valid_id(id): owned[id] = true
	var state := _state()
	if state != null and counters.is_empty(): counters = state.blessing_runtime_snapshot.duplicate(true)

func apply_blessing(id: StringName) -> bool:
	if not BlessingDefs.is_valid_id(id) or owned.has(id): return false
	owned[id] = true
	if has_title("今日大吉") and today_luck_stat == &"": _roll_daily_stat()
	if BlessingDefs.get_definition(id).title == "转运":
		var state := _state()
		if state != null: state.add_personal_blessing_refreshes(String(player.get_meta("player_slot", "1")), 4)
	if BlessingDefs.get_definition(id).title == "准时开灶":
		for event in [&"cut", &"grind_coarse", &"grind_fine", &"wash", &"forage", &"order", &"collect", &"repair"]: cooldowns["instant_" + String(event)] = 60.0
	return true

func has_title(title: String) -> bool:
	var id := BlessingDefs.get_id_by_title(title)
	return id != &"" and (owned.has(id) or temporary.has(id))

func probability(base: float) -> float:
	return clampf(base * (2.0 if has_title("气运加身") else 1.0), 0.0, 1.0)

func roll(base: float) -> bool:
	return rng.randf() < probability(base)

func _count(key: String, amount: int = 1) -> void:
	counters[key] = int(counters.get(key, 0)) + amount
	var state := _state()
	if state != null: state.blessing_runtime_snapshot = counters.duplicate(true)

func _state() -> Object:
	var flow := _level_flow()
	return flow.get("progression_state") if flow != null else null

func _roll_daily_stat() -> void:
	var choices: Array[StringName] = [&"attack", &"work", &"move"]
	today_luck_stat = choices[rng.randi_range(0, 2)]
	notify_effect("今日大吉", {&"attack": "攻击力 +40% · 今日有效", &"work": "工作效率 +35% · 今日有效", &"move": "移动速度 +30% · 今日有效"}[today_luck_stat])

func begin_day() -> void:
	day_elapsed = 0.0
	timers.clear()
	cooldowns.clear()
	temporary.clear()
	continuous_move_time = 0.0
	still_time = 0.0
	lazy_gold_elapsed = 0.0
	collector_elapsed = 0.0
	last_dish_id = &""
	same_dish_stacks = 0
	varied_dish_stacks = 0
	shield_amount = 0.0
	turtle_shield = 0.0
	shield_remaining = 0.0
	turtle_remaining = 0.0
	last_manual_process_family = &""
	light_combo_target_id = 0
	light_combo_stacks = 0
	light_combo_remaining = 0
	rhythm_stacks = 0
	pending_next_attack_multiplier = 1
	current_attack_multiplier = 1
	perfect_release = false
	last_zone_id = _get_player_zone_id()
	last_position = player.global_position
	if has_title("准时开灶"):
		for event in [&"cut", &"grind_coarse", &"grind_fine", &"wash", &"forage", &"order", &"collect", &"repair"]: cooldowns["instant_" + String(event)] = 60.0
	if has_title("今日大吉"): _roll_daily_stat()
	if has_title("美食编辑之魂"):
		var candidates := BlessingDefs.create_default_blessings()
		# Shuffle with this controller's stream, so tests and replays can seed it.
		for i in range(candidates.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var value: Dictionary = candidates[i]
			candidates[i] = candidates[j]
			candidates[j] = value
		for data in candidates:
			if temporary.size() == 3: break
			if data.type == &"chi_baobao" and Eligibility.can_offer(data, _state(), player, true):
				temporary[data.id] = true
				notify_effect("美食编辑之魂", "今日获得：" + String(data.title))
				if data.title == "转运" and _state() != null: _state().add_personal_blessing_refreshes(String(player.get_meta("player_slot", "1")), 4)
				if data.title == "准时开灶":
					for event in [&"cut", &"grind_coarse", &"grind_fine", &"wash", &"forage", &"order", &"collect", &"repair"]: cooldowns["instant_" + String(event)] = 60.0
		if has_title("今日大吉"): _roll_daily_stat()

func end_day() -> void:
	temporary.clear()
	# Timers are gameplay effects, not removable blessing ownership. Existing
	# temporary buffs expire naturally even after their source disappears.

func tick(delta: float) -> void:
	if player == null or not player.is_inside_tree() or player.get_tree().paused: return
	runtime_clock += delta
	if _is_service_active(): day_elapsed += delta
	_tick_dictionary(timers, delta)
	_tick_dictionary(cooldowns, delta)
	shield_remaining = maxf(shield_remaining - delta, 0)
	turtle_remaining = maxf(turtle_remaining - delta, 0)
	if shield_remaining <= 0: shield_amount = 0
	if turtle_remaining <= 0: turtle_shield = 0
	light_combo_remaining = maxf(light_combo_remaining - delta, 0)
	if light_combo_remaining <= 0:
		light_combo_stacks = 0
		light_combo_target_id = 0
	if float(timers.get("rhythm", 0)) <= 0: rhythm_stacks = 0
	if float(timers.get("next_attack", 0)) <= 0: pending_next_attack_multiplier = 1
	if has_title("厚积薄发") and _is_magic_full(): timers["full_magic"] = 3.0
	elif not has_title("厚积薄发"): timers.erase("full_magic")
	if player.global_position.distance_to(last_position) > 0.5:
		continuous_move_time += delta
		still_time = 0
	else:
		still_time += delta
		if still_time >= 0.5: continuous_move_time = 0
	last_position = player.global_position
	var zone := _get_player_zone_id()
	if last_zone_id != &"" and zone != &"" and last_zone_id != zone: on_door_crossed()
	if zone != &"": last_zone_id = zone
	var dash: bool = player.is_dash_active_for_blessings()
	if last_dash_active and not dash: on_dash_finished()
	last_dash_active = dash
	if not _is_service_active():
		var flow := _level_flow()
		if flow != null and flow.has_method("is_night_rest_active") and flow.is_night_rest_active(): end_day()
		return
	if has_title("懒惰之手") and _cooldown_ready("lazy"):
		lazy_gold_elapsed += delta
		var amount := floori(lazy_gold_elapsed)
		if amount > 0:
			lazy_gold_elapsed -= amount
			_gold(amount)
	if has_title("魔力收藏家"):
		collector_elapsed += delta
		while collector_elapsed >= 20:
			collector_elapsed -= 20
			var flow := _level_flow()
			if flow != null: _gold(int(flow.get("magic_current")) * 2)

func _gold(amount: int) -> void:
	var flow := _level_flow()
	if flow != null: flow.add_blessing_gold(amount)

func _interrupt_lazy_gold() -> void:
	cooldowns["lazy"] = 10.0
	lazy_gold_elapsed = 0

func _full_bonus() -> bool:
	return has_title("厚积薄发") and (_is_magic_full() or float(timers.get("full_magic", 0)) > 0)

func reset_run() -> void:
	owned.clear()
	temporary.clear()
	counters.clear()
	timers.clear()
	cooldowns.clear()
	today_luck_stat = &""
	shield_amount = 0
	shield_remaining = 0
	turtle_shield = 0
	turtle_remaining = 0
	pending_next_attack_multiplier = 1
	current_attack_multiplier = 1
	rhythm_stacks = 0
	light_combo_stacks = 0
	light_combo_remaining = 0
	last_magic_refund = 0

func _slack_multiplier() -> float:
	return 0.7 + minf(floorf(day_elapsed / 15) * 0.05, 0.8) if has_title("合理摸鱼") and _is_service_active() else 1.0

func get_move_speed_multiplier() -> float:
	return get_ordinary_move_multiplier() * get_total_move_multiplier()

func get_total_move_multiplier() -> float:
	return 1.1 if has_title("迅捷祝福") else 1.0

func get_ordinary_move_multiplier() -> float:
	var result := _slack_multiplier()
	var direction: Vector2 = player.movement_input_direction if player != null else Vector2.ZERO
	if has_title("重力加速度") and direction.y > 0.1: result += 0.2
	if has_title("一路向北") and direction.y < -0.1: result += 0.2
	if has_title("长跑选手"): result += minf(floorf(continuous_move_time) * 0.1, 0.3)
	if has_title("欢迎光临！") and _is_player_in_kitchen(): result += 0.2
	if has_title("热盘快递") and _held_item_is_finished_dish() and not ItemDefinitions.is_drink(player.get_held_item_id()): result += 0.2
	if has_title("设施亲和") and player.is_carrying_facility(): result += 0.2
	if has_title("并行意识") and _nearby_working_station_count() >= 2: result += 0.15
	if has_title("今日大吉") and today_luck_stat == &"move": result += 0.3
	if _full_bonus(): result += 0.3
	if has_title("囤积癖"): result += minf(maxf(_inventory_count() - 50, 0) / 5.0 * 0.01, 0.20)
	var move_buffs := {"kill_move": 1.2, "door_move": 1.3, "serve_move": 1.2, "hot_move": 1.5, "response_move": 1.3, "tiger": 1.3 if has_title("黄龙") else 1.2}
	for key in move_buffs:
		if float(timers.get(key, 0)) > 0: result += float(move_buffs[key]) - 1.0
	return result

func get_work_multiplier(station_state: StringName = &"") -> float:
	var result := _slack_multiplier()
	var family := ItemDefinitions.get_process_family(station_state)
	if has_title("牛马赐福"): result += 0.25
	if has_title("磨刀精神") and still_time >= 2: result += 0.5
	if has_title("并行意识") and _nearby_working_station_count() >= 2: result += 0.3
	if has_title("刀工娴熟") and family == &"cut": result += 0.5
	if has_title("玩水") and station_state == &"wash": result -= 0.3
	if float(timers.get("assembly_work", 0)) > 0: result += 0.25
	if family in [&"cut", &"grind"] and float(timers.get("manual_chain", 0)) > 0:
		if has_title("批量处理") and family == last_manual_process_family: result += 0.5
		if has_title("刀锤交错") and family != last_manual_process_family: result += 0.5
	if has_title("熟能生巧"): result += int(counters.get("practice", 0)) * 0.005
	if _full_bonus(): result += 0.3
	if has_title("今日大吉") and today_luck_stat == &"work": result += 0.35
	return result

func get_attack_stat_multiplier() -> float:
	return 1.0 + (0.3 if has_title("力量祝福") else 0.0) + (0.4 if has_title("今日大吉") and today_luck_stat == &"attack" else 0.0) + (0.3 if _full_bonus() else 0.0)

func get_attack_speed_multiplier() -> float:
	return 1.0 + rhythm_stacks * 0.1

func get_health_regen_multiplier() -> float:
	return 1.4 if has_title("坚韧祝福") else 1.0

func modify_attack_damage(base: int, target: Node, heavy: bool, _distance: float) -> int:
	var bonus := 0.0
	if has_title("战神之锋") and not heavy: bonus += 0.45
	if has_title("战神之利") and heavy: bonus += 0.45
	if has_title("战神之瞩"): bonus += 0.4
	if has_title("巨型猎手") and _is_boss_target(target): bonus += 0.25
	if target != null and target.is_in_group("scarab_enemies") and has_title("除虫专家"): bonus += 2
	if target != null and not heavy:
		var id := target.get_instance_id()
		if has_title("回响利刃"):
			if id != light_combo_target_id: light_combo_stacks = 0
			light_combo_target_id = id
			light_combo_stacks = mini(light_combo_stacks + 1, 10)
			light_combo_remaining = 3
			bonus += light_combo_stacks * 0.05
		if has_title("致命节奏") and not attack_hit_counted:
			rhythm_stacks = mini(rhythm_stacks + 1, 5)
			timers["rhythm"] = 3.0
			notify_effect("致命节奏", "攻击速度 +%d%% · %d层 · 3秒" % [rhythm_stacks * 10, rhythm_stacks])
	attack_hit_counted = true
	var result := base * (1 + bonus + current_attack_multiplier - 1.0)
	if target != null:
		if has_title("异界来客的威压") and not _is_boss_target(target) and roll(0.05):
			notify_effect("异界来客的威压", "秒杀！")
			return 100000000
	return maxi(roundi(result), 1)

func modify_incoming_damage(damage: int, _charging: bool, external_multiplier: float = 1.0) -> int:
	_interrupt_lazy_gold()
	var value := damage * maxf(external_multiplier + (0.2 if has_title("战神之瞩") else 0.0), 0.01)
	var absorb := minf(turtle_shield, value)
	turtle_shield -= absorb
	value -= absorb
	absorb = minf(shield_amount, value)
	shield_amount -= absorb
	return maxi(roundi(value - absorb), 0)

func prevent_fatal_damage(_health: int, _damage: int) -> bool: return false
func is_invulnerable() -> bool: return false
func get_heavy_range_multiplier(charge_ratio: float) -> float:
	return lerpf(1.0, 1.8, clampf(charge_ratio, 0.0, 1.0)) if has_title("战神之腕") else 1.0
func get_dash_cooldown_rate_multiplier() -> float: return 1.0
func get_skill_cooldown_rate_multiplier() -> float: return 1.0
func get_next_dash_distance_multiplier() -> float: return 1.0
func get_heavy_charge_duration(base: float) -> float:
	# Combat counts startup separately; the blessing's three seconds includes it.
	return maxf(3.0 - player.light_attack_release_window, 0.001) if has_title("战神之腕") and player != null else base
func never_cancel_full_charge() -> bool: return has_title("战神之腕")
func get_heavy_damage_multiplier(base: float) -> float: return 5.5 if has_title("战神之腕") else base

func on_charge_full() -> void:
	if has_title("完美&精准") and not full_flash_done:
		full_flash_done = true
		_flash()

func record_heavy_release(elapsed_since_full: float) -> void:
	perfect_release = has_title("完美&精准") and elapsed_since_full >= 0 and elapsed_since_full <= 0.10001

func begin_player_attack(_heavy: bool) -> void:
	attack_hit_counted = false
	current_attack_multiplier = pending_next_attack_multiplier if float(timers.get("next_attack", 0)) > 0 else 1.0
	if perfect_release: current_attack_multiplier += 1.0
	perfect_release = false
	full_flash_done = false
	pending_next_attack_multiplier = 1
	timers["next_attack"] = 0.0

func end_player_attack() -> void: current_attack_multiplier = 1

func dash_magic_cost(base: int) -> int:
	return 0 if has_title("本能避险") and _health_ratio() < 0.35 and _cooldown_ready("instinct") else base

func on_dash_paid(cost: int) -> void:
	dash_cost_paid = maxi(cost - last_magic_refund, 0) if cost > 0 else 0
	dodge_rewarded = false
	if cost == 0 and has_title("本能避险") and _health_ratio() < 0.35: cooldowns["instinct"] = 3.0

func on_dash_started() -> float:
	if has_title("玄武"):
		turtle_shield = _max_health() * (0.6 if has_title("黄龙") else 0.3)
		turtle_remaining = 3
	if has_title("捡钱") and roll(0.05):
		var state := _state()
		if state != null:
			var amount := floori(state.gold * 0.01)
			_gold(amount)
			notify_effect("捡钱", "金币 +%d" % amount)
	return 1.0

func on_dash_finished() -> void:
	if has_title("闪避突袭"):
		pending_next_attack_multiplier = maxf(pending_next_attack_multiplier, 1.5)
		timers["next_attack"] = 3.0

func on_skill_dodged() -> void:
	if not has_title("优雅") or dodge_rewarded: return
	dodge_rewarded = true
	player.add_magic(dash_cost_paid)
	pending_next_attack_multiplier = 2
	timers["next_attack"] = 3.0
	_flash()

func _flash() -> void:
	if player != null and player.is_inside_tree():
		player.modulate = Color(1.8, 1.8, 1.2)
		player.create_tween().tween_property(player, "modulate", Color.WHITE, 0.18)

func on_unit_killed(_target: Node, count: int) -> int:
	if has_title("猎神之风"): timers["kill_move"] = 3.0
	if has_title("猎神之护"):
		shield_amount = minf(shield_amount + _max_health() * 0.25, _max_health() * 0.5)
		shield_remaining = 10
	return count + (1 if has_title("猎神之刃") else 0)

func on_forage_yield(amount: int) -> int:
	if has_title("农耕血脉") and roll(0.5):
		var extra := rng.randi_range(1, 2)
		notify_effect("农耕血脉", "本次采集额外 +%d份食材" % extra)
		return amount + extra
	return amount

func should_consume_storage_item() -> bool: return true

func on_magic_spent(amount: int) -> int:
	if has_title("厚积薄发"): timers["full_magic"] = maxf(float(timers.get("full_magic", 0)), 3.0) if _magic_ratio_before_spend(amount) >= 0.999 else float(timers.get("full_magic", 0))
	if has_title("青龙"): _heal_fraction(amount * (0.04 if has_title("黄龙") else 0.02))
	last_magic_refund = amount if amount > 0 and has_title("天生好运") and roll(0.25) else 0
	if last_magic_refund > 0: notify_effect("天生好运", "返还 %d点魔力" % last_magic_refund)
	return last_magic_refund

func _magic_ratio_before_spend(amount: int) -> float:
	var flow := _level_flow()
	return float(int(flow.get("magic_current")) + amount) / maxi(int(flow.get("magic_max")), 1) if flow != null else 0.0

func on_work_completed(event: StringName) -> void:
	if event in [&"collect", &"cut", &"grind_coarse", &"grind_fine", &"wash", &"forage", &"order", &"repair"]: _interrupt_lazy_gold()
	if event in [&"cut", &"grind_coarse", &"grind_fine", &"wash", &"forage"] and has_title("熟能生巧") and _is_service_active(): _count("practice")
	if event == &"wash" and has_title("玩水"): player.add_magic(2)

func on_damage_dealt() -> void:
	_interrupt_lazy_gold()

func try_instant_work(event: StringName) -> bool:
	if not has_title("准时开灶"): return false
	var key := "instant_" + String(event)
	if not _cooldown_ready(key): return false
	cooldowns[key] = 60.0
	notify_effect("准时开灶", "本次工作瞬间完成")
	return true

func on_door_crossed() -> void:
	if has_title("虚空步伐") and _cooldown_ready("door"):
		timers["door_move"] = 3.0
		cooldowns["door"] = 10.0

func modify_waiting_order(data: Dictionary) -> Dictionary: return data.duplicate(true)

func on_order_taken(data: Dictionary, quick: bool) -> Dictionary:
	_interrupt_lazy_gold()
	if has_title("快速服务") and quick: timers["response_move"] = 5.0
	return data.duplicate(true)

func on_order_completed(data: Dictionary) -> Dictionary:
	_count("serves")
	if not bool(data.get("automated_delivery", false)): _interrupt_lazy_gold()
	var result := data.duplicate(true)
	var dish := StringName(data.get("dish_item_id", &""))
	var bonus := 0.0
	if has_title("古代复读机"):
		same_dish_stacks = mini(same_dish_stacks + 1, 3) if dish == last_dish_id else 0
		bonus += same_dish_stacks * 0.1
	if has_title("多彩餐盘"):
		varied_dish_stacks = mini(varied_dish_stacks + 1, 5) if last_dish_id != &"" and dish != last_dish_id else 0
		bonus += varied_dish_stacks * 0.05
	if has_title("天降小费") and bool(data.get("exact_recipe", true)) and not bool(data.get("quality_mismatch", false)) and roll(0.25):
		bonus += 0.4
		notify_effect("天降小费", "本次金币与经验收益 +40%")
	for key in ["gold_reward", "xp_reward"]: result[key] = roundi(float(data.get(key, 0)) * (1 + bonus))
	if has_title("开门红") and bool(data.get("customer_completed", false)) and int(data.get("day_completed_customer_index", 99)) < 3: result.gold_reward = roundi(float(result.gold_reward) * 1.5)
	if has_title("甜品笑容") and ItemDefinitions.is_dessert(dish) and not bool(data.get("rewards_disabled", false)): result.xp_reward += roundi(ItemDefinitions.get_dish_xp_reward(dish) * 0.5)
	if has_title("满足笑容"): timers["serve_move"] = 3.0
	last_dish_id = dish
	return result

func on_other_customer_completed() -> void:
	var manager := _order_manager()
	if not has_title("效率证明"): return
	if manager != null: manager.restore_all_lost_patience_fraction(0.2)
	var flow := _level_flow()
	if flow != null and flow.get("customer_traffic") != null:
		for guest: Dictionary in flow.customer_traffic.waiting_guests:
			guest["remaining"] = float(guest.remaining) + maxf(float(guest.duration) - float(guest.remaining), 0) * 0.2

func patience_recovery_multiplier(customer: Dictionary) -> float:
	if bool(customer.get("special_guest", false)): return 1.8 if has_title("交流大师") else 1.0
	return 2.0 if bool(customer.get("elite_customer", false)) and has_title("巧妙拖延") else 1.0

func on_assembly_result(success: bool, output: StringName, inputs: Array) -> Dictionary:
	if not success: return {}
	_count("assemblies")
	if has_title("组合巧手"): timers["assembly_work"] = 10.0
	if has_title("剩料大师"):
		var tier := clampi(ItemDefinitions.get_dish_difficulty(output), 1, 3)
		if roll([0.5, 0.3, 0.2][tier - 1]):
			var refund := _pick_refund_item(inputs)
			_refund_to_stock(refund)
			if not refund.is_empty(): notify_effect("剩料大师", "%s +1 · 已回仓" % ItemDefinitions.get_item_display_name(StringName(refund.item_id)))
	return {}

func on_station_item_taken(state: StringName, finished: bool) -> void:
	if finished and ItemDefinitions.get_process_family(state) == &"roast" and has_title("烤炉工"): timers["hot_move"] = 1.0

func on_manual_process_completed(state: StringName) -> void:
	last_manual_process_family = ItemDefinitions.get_process_family(state)
	timers["manual_chain"] = 10.0
	if has_title("厨具亲和"):
		_count("utensils")
		if int(counters.get("utensils", 0)) % 2 == 0: player.add_magic(1)

func modify_tap_progress_count(base: int, _press: int) -> int:
	if has_title("手抖刀法") and roll(0.2):
		notify_effect("手抖刀法", "切菜瞬间完成！")
		return 100000
	return base

func on_skill_cast(big: bool, practice: bool) -> void:
	if big:
		if not practice: _count("big_casts")
		if has_title("白虎"): timers["tiger"] = 10.0
	elif has_title("朱雀") and player != null and player.is_inside_tree():
		var damage: int = roundi(player.combat_controller.get_current_attack_damage() * (12.0 if has_title("黄龙") else 6.0))
		for target in player.get_tree().get_nodes_in_group("damageables"):
			if target is Node2D and (target.is_in_group("enemies") or target.is_in_group("scarab_enemies")) and player.global_position.distance_to(target.global_position) <= 256 and player._can_damage_target_across_zones(target.global_position):
				var was_alive := not bool(target.get("is_dead"))
				_interrupt_lazy_gold()
				if target.has_method("receive_player_hit"): target.receive_player_hit(damage, (target.global_position - player.global_position).normalized(), player, false)
				elif target.has_method("receive_hit"): target.receive_hit(damage, Vector2.ZERO)
				if was_alive: preload("res://Scripts/Player/VanillaServiceRules.gd").indirect_kill(player, target)

func facility_cost(id: StringName, base: int) -> int:
	return preload("res://Scripts/Progression/FacilityUpgradeDefs.gd").magic_cost(player, id, base)

func get_initial_grind_progress_ratio() -> float: return 0.0
func get_auto_stage_duration_multiplier() -> float: return 1.0
func on_grind_completed() -> void: pass
func get_grind_rebound_ratio() -> float: return 0.0
func on_revived() -> void: pass
func on_bullet_warning_started(_duration: float = 2) -> void: pass
func on_bullet_dodged() -> void: pass # A barrage simply missing is not proof of a dash dodge.
func on_other_player_magic_spent() -> void: pass
func get_drop_attract_range_multiplier(_at: Vector2) -> float: return 1.0
func get_end_of_day_gold(_mana: int) -> int: return 0
func get_low_cost_skill_duration_multiplier(_cost: int) -> float: return 1.0

func _inventory_count() -> int:
	var storage := _storage()
	if storage == null or player == null or not player.is_inside_tree(): return 0
	var visible_box_ids: Dictionary = {}
	for cabinet: Node in player.get_tree().get_nodes_in_group("storage_facilities"):
		if is_instance_valid(cabinet) and cabinet.is_visible_in_tree():
			var id: StringName = StringName(cabinet.get("stored_item_id"))
			if id != &"": visible_box_ids[id] = true
	var count := 0
	for id: StringName in visible_box_ids.keys():
		count += storage.get_stock(id)
	return count

func _storage() -> Node:
	var refs := Refs.find_from(player) if player != null and player.is_inside_tree() else null
	return refs.get_storage_manager() if refs != null else null

func _refund_to_stock(item: Dictionary) -> void:
	var storage := _storage()
	if storage != null and not item.is_empty(): storage.add_stock(StringName(item.item_id), 1)

func _tick_dictionary(values: Dictionary, delta: float) -> void:
	for key in values: values[key] = maxf(float(values[key]) - delta, 0)

func _cooldown_ready(key: String) -> bool: return float(cooldowns.get(key, 0)) <= 0

func _level_flow() -> Node:
	return player.get_level_flow_controller_for_blessings() if player != null and player.has_method("get_level_flow_controller_for_blessings") else null

func _order_manager() -> Node:
	var flow := _level_flow()
	return flow.get_order_manager_for_blessings() if flow != null and flow.has_method("get_order_manager_for_blessings") else null

func _active_order_count() -> int:
	var manager := _order_manager()
	return manager.get_active_orders().size() if manager != null and manager.has_method("get_active_orders") else 0

func _waiting_order_count() -> int:
	var manager := _order_manager()
	return manager.get_waiting_orders().size() if manager != null and manager.has_method("get_waiting_orders") else 0

func _active_orders_require_state(station_state: StringName) -> bool:
	var manager := _order_manager()
	if manager == null or not manager.has_method("get_active_orders"):
		return false
	var family := ItemDefinitions.get_process_family(station_state)
	for order_data in manager.get_active_orders():
		for recipe_item in order_data.get("recipe_items", []):
			if ItemDefinitions.get_process_family(StringName(recipe_item.get("process_state", &""))) == family:
				return true
	return false

func _nearby_working_station_count() -> int:
	if player == null:
		return 0
	var count := 0
	for station in player.get_tree().get_nodes_in_group("cooking_stations"):
		if station is Node2D and player.global_position.distance_to(station.global_position) <= 384.0 and station.has_method("is_processing_for_blessings") and station.is_processing_for_blessings():
			count += 1
	return count

func _is_other_manual_family(station_state: StringName) -> bool:
	var family := ItemDefinitions.get_process_family(station_state)
	return last_manual_process_family != &"" and family != &"" and family != last_manual_process_family

func _is_player_in_kitchen() -> bool:
	if player == null:
		return false
	var map: Node = player.get_prototype_map_node() if player.has_method("get_prototype_map_node") else null
	return map != null and map.has_method("is_point_in_kitchen_zone") and map.is_point_in_kitchen_zone(player.global_position)

func _get_player_zone_id() -> StringName:
	if player == null:
		return &""
	var map: Node = player.get_prototype_map_node() if player.has_method("get_prototype_map_node") else null
	return StringName(map.get_zone_for_point(player.global_position)) if map != null and map.has_method("get_zone_for_point") else &""

func _held_item_is_finished_dish() -> bool:
	return player != null and player.has_method("get_held_item_id") and ItemDefinitions.is_dish(player.get_held_item_id())

func _held_item_is_raw() -> bool:
	return (
		player != null
		and player.has_method("get_held_item_id")
		and player.has_method("get_held_item_process_state")
		and ItemDefinitions.is_ingredient(player.get_held_item_id())
		and ItemDefinitions.is_raw_state(player.get_held_item_process_state())
	)

func _held_item_is_processed_ingredient() -> bool:
	return player != null and player.has_method("get_held_item_id") and ItemDefinitions.is_ingredient(player.get_held_item_id()) and not _held_item_is_raw()

func _health_ratio() -> float:
	return player.get_health_ratio_for_blessings() if player != null and player.has_method("get_health_ratio_for_blessings") else 1.0

func _max_health() -> int:
	return player.get_current_max_health() if player != null and player.has_method("get_current_max_health") else 100

func _heal_fraction(value: float) -> void:
	if player != null and player.has_method("heal_for_blessings"):
		player.heal_for_blessings(maxi(int(round(float(_max_health()) * value)), 1))

func _magic_ratio() -> float:
	var flow := _level_flow()
	return flow.get_magic_ratio_for_blessings() if flow != null and flow.has_method("get_magic_ratio_for_blessings") else 1.0

func _is_magic_full() -> bool:
	return _magic_ratio() >= 0.999

func _is_service_active() -> bool:
	var flow := _level_flow()
	return flow != null and flow.has_method("is_service_active_for_blessings") and flow.is_service_active_for_blessings()

func _is_boss_target(target: Node) -> bool:
	return target != null and (target.is_in_group("bosses") or bool(target.get_meta("is_boss", false)))

func _is_elite_target(target: Node) -> bool:
	return target != null and (target.is_in_group("elites") or bool(target.get_meta("is_elite", false)))

func _is_battle_region_center(point: Vector2) -> bool:
	if player == null:
		return false
	var map: Node = player.get_prototype_map_node() if player.has_method("get_prototype_map_node") else null
	if map == null or not map.has_method("get_battle_region_for_point") or not map.has_method("get_region_bounds"):
		return false
	var region_id: StringName = map.get_battle_region_for_point(point)
	if region_id == &"":
		return false
	var rect: Rect2 = map.get_region_bounds(region_id)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	# "中心范围"使用区域中央 50% 的矩形，边界清楚且不会把沙丘附近算进去。
	return rect.grow_individual(-rect.size.x * 0.25, -rect.size.y * 0.25, -rect.size.x * 0.25, -rect.size.y * 0.25).has_point(point)

func _pick_refund_item(input_items: Array) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for item_data in input_items:
		if item_data is Dictionary and StringName(item_data.get("item_id", &"")) == ItemDefinitions.SEASONING_BOX_ID:
			var ingredient := StringName(item_data.get("payload", {}).get("item_id", &""))
			if ItemDefinitions.is_ingredient(ingredient): candidates.append({"item_id": ingredient})
		if item_data is Dictionary and ItemDefinitions.is_ingredient(StringName(item_data.get("item_id", &""))) and not ItemDefinitions.is_drink(StringName(item_data.get("item_id", &""))):
			candidates.append((item_data as Dictionary).duplicate(true))
	return candidates[rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else {}

func try_dispose_trash(target: Node) -> bool:
	if not can_dispose_trash(target): return false
	var items: Array = target.get("stored_items") if target.get("stored_items") is Array else []
	var index := -1
	var entry: Dictionary = {}
	for i in range(items.size()):
		if StringName(items[i].get("item_id", &"")) == ItemDefinitions.TRASH_ID:
			index = i
			entry = items[i]
			break
	if entry.is_empty() and target.get("item_id") == ItemDefinitions.TRASH_ID:
		entry = {"item_id": ItemDefinitions.TRASH_ID, "payload": target.get("item_payload")}
	if entry.is_empty(): return false
	var payload: Dictionary = entry.get("payload", {})
	var inputs: Array = Array(payload.get("trash_ingredients", [])).duplicate(true)
	var eligible: Array = []
	for input in inputs:
		if input is Dictionary and ItemDefinitions.is_ingredient(StringName(input.get("item_id", &""))): eligible.append(input)
		elif input is Dictionary and StringName(input.get("item_id", &"")) == ItemDefinitions.SEASONING_BOX_ID:
			var ingredient := StringName(input.get("payload", {}).get("item_id", &""))
			if ItemDefinitions.is_ingredient(ingredient): eligible.append({"item_id": ingredient})
	var count := floori(eligible.size() * 0.5)
	for i in range(count):
		var pick := rng.randi_range(0, eligible.size() - 1)
		_refund_to_stock(eligible[pick])
		eligible.remove_at(pick)
	if index >= 0:
		if bool(payload.get("uses_plate", false)): items[index] = {"item_id": ItemDefinitions.DIRTY_PLATE_ID, "texture": ItemDefinitions.get_item_texture(ItemDefinitions.DIRTY_PLATE_ID), "process_state": &"", "payload": {}}
		else: items.remove_at(index)
	elif bool(payload.get("uses_plate", false)):
		target.item_id = ItemDefinitions.DIRTY_PLATE_ID
		target.item_payload = {}
		if target.get("item_texture") != null: target.item_texture = ItemDefinitions.get_item_texture(ItemDefinitions.DIRTY_PLATE_ID)
	else:
		if target.get("has_item") != null:
			target.has_item = false
			target.item_payload = {}
			target.item_id = &""
		else: target.queue_free()
	if target.has_method("_update_item_visual"): target._update_item_visual()
	elif target.has_method("_refresh_visual"): target._refresh_visual()
	return true

func can_dispose_trash(target: Node) -> bool:
	if target == null or not has_title("垃圾处理者") or player.is_holding_item(): return false
	if target.get("stored_items") is Array:
		for entry in target.get("stored_items"):
			if StringName(entry.get("item_id", &"")) == ItemDefinitions.TRASH_ID: return true
	return target.get("item_id") == ItemDefinitions.TRASH_ID and target.get("has_item") != false
