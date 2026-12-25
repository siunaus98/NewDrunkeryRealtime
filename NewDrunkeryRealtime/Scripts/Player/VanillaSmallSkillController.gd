extends RefCounted

signal order_effects_changed()

const Defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Service = preload("res://Scripts/Player/VanillaServiceRules.gd")
const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")
var player: CharacterBody2D
var variant_id: StringName = Defs.SMALL
var definition: Dictionary = Defs.small_definition()
var cooldown_duration: float = 6.0
var cooldown_remaining: float = 0.0
var buff_remaining: float = 0.0
var buff_duration: float = 10.0
var current_card: int = 1
var bag: Array[int] = []
var previous_round: Array[int] = []
var rng := RandomNumberGenerator.new()
var aiming: bool = false
var aim_position: Vector2
var flash_remaining: float = 0.0
var flash_position: Vector2
var category: StringName = &""
var category_enhanced: bool = false
var category_random: bool = false
var category_power: float = 0.0
var reroll_target: Dictionary = {}
var instant_enhanced: bool = false
var instant_random: bool = false
var instant_bill: Dictionary = {}
var token_sequence: int = 0
var last_reroll_seconds: int = 0

func setup(host: CharacterBody2D, _config: Dictionary = {}) -> void:
	player = host
	rng.randomize()
	_advance_card()

func divinity() -> RefCounted: return player.skill_controller.divinity
func enhanced() -> bool: return Defs.small_index(variant_id) > 0
func random_upgrade() -> bool: return Defs.small_index(variant_id) == 6
func cost() -> int: return 1 if divinity().stage() >= 6 else 2
func cell_size() -> float:
	var map: Node = player.get_prototype_map_node()
	return float(map.get_tile_size().x) if map != null else 128.0

func set_variant(id: StringName) -> void:
	if id == variant_id: return
	reset_temporary_state()
	variant_id = id
	var index := Defs.small_index(id)
	if index in range(1, 6): current_card = index
	_refresh_definition()

func _refresh_definition() -> void:
	definition = Defs.small_definition(variant_id)
	definition["name"] = "神力乍现 · " + Defs.CARDS[current_card - 1]
	definition["cost"] = cost()
	definition["detail"] = Defs.CARD_DETAILS[current_card - 1] + ("\n强化：" + Defs.ENHANCED_DETAILS[current_card - 1] if enhanced() else "")
	definition["icon"] = Defs.icon_path(current_card)

func _advance_card() -> void:
	if Defs.small_index(variant_id) in range(1, 6): return
	if bag.is_empty():
		var last := current_card
		while true:
			bag.assign([1, 2, 3, 4, 5])
			for i in range(4, 0, -1):
				var j := rng.randi_range(0, i)
				var swap := bag[i]
				bag[i] = bag[j]
				bag[j] = swap
			if bag != previous_round and (previous_round.is_empty() or bag[0] != last): break
		previous_round.assign(bag)
	current_card = bag.pop_front()

func tick(delta: float, cooldown_rate: float) -> void:
	var reroll_seconds := reroll_reward_seconds()
	if reroll_seconds != last_reroll_seconds:
		last_reroll_seconds = reroll_seconds
		order_effects_changed.emit()
	cooldown_remaining = maxf(cooldown_remaining - delta * cooldown_rate, 0.0)
	buff_remaining = maxf(buff_remaining - delta, 0.0)
	flash_remaining = maxf(flash_remaining - delta, 0.0)
	_refresh_definition()
	if aiming:
		if player.is_downed() or not player.window_input_focused or not player.is_skill_gameplay_active() or player.input_gate.is_blocked(&"skill_small") or player.storm_controller.blocks_actions() or preload("res://Scripts/Facilities/FacilityControlEffect.gd").rooted(player):
			aiming = false
		else:
			aim_position += player.input_gate.get_movement() * cell_size() * 4.0 * delta
			aim_position = player.global_position + (aim_position - player.global_position).limit_length(cell_size() * 5.0)
			if player.input_gate.is_just_released(&"skill_small"): release_lightning()
		player.queue_redraw()

func _can_cast() -> bool:
	var level: Node = player._get_level_flow_controller()
	return player.is_skill_gameplay_active() and (player.is_night_skill_practice() or cooldown_remaining <= 0.0) and level != null and level.can_spend_magic(cost())

func try_activate(_cooldown_multiplier: float = 1.0) -> bool:
	if not _can_cast(): return false
	if current_card == 1:
		aiming = true
		aim_position = player.global_position
		player.combat_controller.cancel_input_actions()
		player.show_hint("按住瞄准 · WASD 移动落点 · 松开释放")
		return false # Costs and cast triggers belong to release, never aim start.
	var pending: Dictionary = {}
	match current_card:
		2:
			var categories: Array[StringName] = []
			for dish: StringName in divinity().progression().get_menu_dish_ids():
				var item_category := Items.get_item_category(dish)
				if item_category != &"" and not categories.has(item_category): categories.append(item_category)
			if categories.is_empty(): return false
			pending.category = categories[rng.randi_range(0, categories.size() - 1)]
		3:
			var manager: Node = player._get_level_flow_controller().order_manager
			var slot := _facing_slot()
			if slot <= 0 or not manager.can_divine_reroll(slot, divinity().progression().get_menu_dish_ids()):
				player.show_hint("面向已接单的普通客人；菜单需有另一道可选菜品")
				return false
			pending.slot = slot
		4:
			var ingredients: Array[StringName] = []
			for dish: StringName in divinity().progression().get_menu_dish_ids():
				for entry: Dictionary in Items.get_display_recipe_for_dish(dish):
					var id := StringName(entry.get("item_id", &""))
					if Items.is_barrel_drink(id): id = Items.get_barrel_input_item_id(id)
					if Items.is_ingredient(id) and not Items.is_boss_ingredient(id) and not ingredients.has(id): ingredients.append(id)
			if ingredients.is_empty(): return false
			pending.ingredient = ingredients[rng.randi_range(0, ingredients.size() - 1)]
		5:
			if not instant_bill.is_empty(): return false
	if not player.try_spend_magic(cost()): return false
	match current_card:
		2:
			category = StringName(pending.category)
			category_enhanced = enhanced()
			category_random = random_upgrade()
			player.show_hint("御定菜单 · 下次本人上菜：" + category_name(category))
		3:
			var manager: Node = player._get_level_flow_controller().order_manager
			var target: Dictionary = manager.divine_reroll(int(pending.slot), divinity().progression().get_menu_dish_ids(), 0.5 if enhanced() else 0.3, rng)
			reroll_target = {"customer": target.get("customer_id", ""), "visit": target.get("day_customer_index", -1), "until": divinity().clock + 25.0, "enhanced": enhanced(), "random": random_upgrade()}
		4: _grant_ingredient(StringName(pending.ingredient))
		5:
			buff_remaining = 10.0
			instant_enhanced = enhanced()
			instant_random = random_upgrade()
	_complete_cast()
	order_effects_changed.emit()
	return true

func _complete_cast() -> void:
	cooldown_remaining = 0.0 if player.is_night_skill_practice() else cooldown_duration
	_advance_card()
	_refresh_definition()

func release_lightning() -> bool:
	if not aiming: return false
	aiming = false
	if not _can_cast(): return false
	var targets: Array[Node2D] = []
	var radius := cell_size() * (2.5 if enhanced() else 1.5)
	for target: Node in player.get_tree().get_nodes_in_group("damageables"):
		if not (target.is_in_group("enemies") or target.is_in_group("scarab_enemies")) or not target.has_method("receive_hit") or bool(target.get("is_dead")): continue
		if target.global_position.distance_to(aim_position) <= radius and player._can_damage_target_across_zones(target.global_position): targets.append(target)
	if targets.is_empty():
		player.show_hint("范围内没有敌人 · 未消耗魔力")
		return false
	if not player.try_spend_magic(cost()): return false
	var kills := 0
	var damage := roundi(player.combat_controller.get_current_attack_damage() * (7.0 if enhanced() else 4.0))
	for target: Node2D in targets:
		if target.has_method("receive_player_hit"): target.receive_player_hit(damage, (target.global_position - aim_position).normalized(), player, false)
		else: target.receive_hit(damage, (target.global_position - aim_position).normalized())
		if bool(target.get("is_dead")):
			kills += 1
			Energy.award(player, &"kill", {"enemy_type": target.get_meta("enemy_type", &"chaser"), "source_region": target.get_meta("spawn_region", &"near")})
	if enhanced() and kills > 0: divinity().add_power(mini(kills * 6, 18) + (6 if random_upgrade() else 0))
	flash_position = aim_position
	flash_remaining = 0.45
	_complete_cast()
	player.skill_controller.notify_small_activated()
	return true

func _facing_slot() -> int:
	var origin: Vector2 = player.get_interaction_origin_world()
	var aim: Vector2 = player.get_aim_direction_world().normalized()
	var best := INF
	var slot := -1
	for table: Node2D in player.get_tree().get_nodes_in_group("serving_counters"):
		var point: Vector2 = player._get_facility_focus_point(table, origin)
		var offset := point - origin
		if offset.length() <= player._get_facility_interaction_radius(table) and offset.length() < best and (offset.length() < 0.01 or absf(aim.angle_to(offset)) <= deg_to_rad(player.interaction_angle_degrees * 0.5)):
			best = offset.length()
			slot = int(table.slot_number_offset) + 1
	return slot

func _grant_ingredient(id: StringName) -> void:
	var payload: Dictionary = {}
	if divinity().active():
		# A new blessing replaces the previous pending ingredient effect, so
		# losing its item never traps the five-card rotation for the whole day.
		for old_token: String in divinity().progression().divine_ingredient_tokens:
			if old_token.begins_with(str(player.get_instance_id()) + ":"): divinity().progression().divine_ingredient_tokens[old_token].claimed = true
		token_sequence += 1
		var token := "%d:%d" % [player.get_instance_id(), token_sequence]
		divinity().progression().divine_ingredient_tokens[token] = {"created": divinity().clock, "enhanced": enhanced(), "random_upgrade": random_upgrade(), "claimed": false, "made": false}
		payload[Service.TOKEN_KEY] = [token]
	if not player.is_holding_item() and player.pick_up_item(id, Items.get_item_texture(id), Items.PROCESS_STATE_NONE, "", payload): return
	var item: Node2D = load("res://Scenes/Restaurant/loose_item.tscn").instantiate()
	player.get_parent().add_child(item)
	item.global_position = player.global_position + player.get_aim_direction_world() * 70.0
	item.setup_item(id, Items.get_item_texture(id), Items.PROCESS_STATE_NONE, "", payload)

func consume_category_bonus(dish: StringName) -> float:
	if category == &"": return 0.0
	var matches := Items.get_item_category(dish) == category
	category = &""
	order_effects_changed.emit()
	if not matches: return 0.0
	category_power += (15.0 + (6.0 if category_random else 0.0)) if category_enhanced else 0.0
	return 0.35 if category_enhanced else 0.2

func on_served(order: Dictionary, _actor: Node) -> void:
	if category_power > 0.0:
		divinity().add_power(category_power)
		category_power = 0.0
	if reroll_target.is_empty(): return
	if String(order.get("customer_id", "")) != String(reroll_target.customer) or int(order.get("day_customer_index", -2)) != int(reroll_target.visit): return
	if bool(reroll_target.enhanced) and divinity().clock <= float(reroll_target.until): divinity().add_power(15.0 + (6.0 if bool(reroll_target.random) else 0.0))
	reroll_target.clear()
	order_effects_changed.emit()

func reroll_reward_seconds() -> int:
	if reroll_target.is_empty() or not bool(reroll_target.get("enhanced", false)): return 0
	return maxi(ceili(float(reroll_target.until) - divinity().clock), 0)

func try_instant_work(base_seconds: float) -> bool:
	if buff_remaining <= 0.0 or not instant_bill.is_empty(): return false
	buff_remaining = 0.0
	var speed: float = maxf(player.get_work_progress_multiplier(), 1.0)
	instant_bill = {"cost": ceili((10.0 + 5.0 * maxf(base_seconds, 0.0)) * (0.75 + 0.25 / speed)), "enhanced": instant_enhanced, "random": instant_random}
	return true

func settle_instant_work() -> void:
	if instant_bill.is_empty(): return
	var progress: RefCounted = divinity().progression()
	if progress != null and not player.is_night_skill_practice():
		var paid := mini(int(instant_bill.cost), progress.gold)
		progress.spend_gold(paid)
		if bool(instant_bill.enhanced):
			var power := minf(paid / 5.0, 10.0)
			divinity().add_power(power + (minf(power, 6.0) if bool(instant_bill.random) else 0.0))
	instant_bill.clear()

func category_name(id: StringName) -> String:
	return String({&"drink": "酒水", &"small_plate": "小菜", &"main_dish": "主菜", &"dessert": "甜品"}.get(id, "菜品"))

func status_text() -> String:
	var result := String(definition.name) + "\n" + (Defs.ENHANCED_DETAILS[current_card - 1] if enhanced() else Defs.CARD_DETAILS[current_card - 1])
	if enhanced() and current_card == 1: result += "\n按住瞄准 · WASD移动 · 松开释放"
	if category != &"": result += "\n待完成：下次本人上菜 · " + category_name(category)
	if buff_remaining > 0.0: result += "\n瞬间工作待触发：%.1f秒" % buff_remaining
	if not reroll_target.is_empty() and bool(reroll_target.enhanced): result += "\n改单奖励剩余：%.1f秒" % maxf(float(reroll_target.until) - divinity().clock, 0.0)
	return result

func before_motion(_direction: Vector2) -> void: pass
func after_motion(_direction: Vector2, _from: Vector2, _to: Vector2, _expected: float) -> void: pass
func on_work_completed(_event: StringName) -> void: settle_instant_work()
func get_personal_bonus() -> float: return 0.0
func reset_temporary_state() -> void:
	aiming = false
	cooldown_remaining = 0.0
	buff_remaining = 0.0
	category = &""
	category_power = 0.0
	reroll_target.clear()
	instant_bill.clear()
	flash_remaining = 0.0
	order_effects_changed.emit()
	if is_instance_valid(player) and divinity() != null and divinity().progression() != null:
		for token: String in divinity().progression().divine_ingredient_tokens:
			if token.begins_with(str(player.get_instance_id()) + ":"): divinity().progression().divine_ingredient_tokens[token].claimed = true
func draw_feedback() -> void:
	if aiming or flash_remaining > 0.0:
		var center: Vector2 = player.to_local(aim_position if aiming else flash_position)
		var radius := cell_size() * (2.5 if enhanced() else 1.5)
		player.draw_circle(center, radius, Color(0.65, 0.5, 1.0, 0.12))
		player.draw_arc(center, radius, 0, TAU, 64, Color("dac8ff"), 4, true)
		if flash_remaining > 0.0: player.draw_line(center + Vector2(30, -220), center, Color("fff3b0"), 14, true)
