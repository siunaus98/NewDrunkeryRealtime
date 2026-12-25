extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
const Service = preload("res://Scripts/Player/VanillaServiceRules.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var failures: Array[String] = []
var checks: int = 0

class SkillTarget extends Node2D:
	var current_health: int = 1
	var is_dead: bool = false
	func receive_hit(damage: int, _direction: Vector2 = Vector2.ZERO) -> void:
		current_health = maxi(current_health - damage, 0)
		is_dead = current_health == 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func check_order_effect_hud(main: Node, player: Node, flow: Node) -> void:
	var small: RefCounted = player.skill_controller.small
	var manager: Node = main.get_node("OrderManager")
	var orders: Node = main.get_node("OrderHud")
	var hud: Node = main.get_node("RunStatusHud")
	small.set_variant(Defs.SMALL)
	small.reset_temporary_state()
	small.current_card = 2
	small.bag.assign([1, 3, 4, 5])
	flow.magic_current = flow.magic_max
	check(small.try_activate(), "Menu cast succeeds and publishes its pending type")
	var category: StringName = small.category
	var matching: StringName = &""
	for dish: StringName in flow.progression_state.get_menu_dish_ids():
		if Items.get_item_category(dish) == category: matching = dish
	var other: StringName = Items.DRINK_OASIS_WINE_ID if category != &"drink" else Items.DISH_CRISP_PLATE_ID
	manager.clear_orders()
	manager.add_orders([Groups._order("hud-other", 1, other, 0)])
	manager.take_order_at_slot(1)
	hud.sync_skill_states(player)
	check(hud.pending_skill_words.visible and hud.pending_skill_words.text == "御定菜单 · " + small.category_name(category), "Pending type stays visible with no matching customer, after card rotation")
	check(orders.order_cards["slot:1"].get_meta("effect_tags", []).is_empty(), "Unmatched order has no menu bonus tag")
	manager.add_orders([Groups._order("hud-match", 2, matching, 0)])
	manager.take_order_at_slot(2)
	var card: Panel = orders.order_cards["slot:2"]
	check(card.get_meta("effect_tags", []).has("御定加成"), "Later matching order gains a tag without recasting")
	small.buff_remaining = 5
	small.current_card = 2
	hud.sync_skill_states(player)
	check(hud.pending_skill_words.visible and hud.small_skill_words.text.contains("瞬间工作待触发"), "Menu status coexists with instant-work buff and a locked menu card")
	var order: Dictionary = manager.get_active_order_for_slot(2)
	small.reroll_target = {"customer": order.customer_id, "visit": order.day_customer_index, "until": small.divinity().clock + 25, "enhanced": true, "random": false}
	small.tick(0, 1)
	check(card.get_meta("effect_tags", []).size() == 2, "Customer-specific reward and category tags coexist")
	orders.set_visibility_mode(false, true)
	var column: Control = card.get_node("OrderEffectTags")
	check(column.visible and column.position.y + column.size.y <= card.get_node("PatienceBarFrame").position.y, "Compact card keeps reward tags above patience bar")
	orders.set_visibility_mode(true, true)
	check(column.position.y >= card.get_node("Dishes").get_child(0).position.y + card.get_node("Dishes").get_child(0).size.y, "Expanded reward tags stay below the recipe")
	small.divinity().clock += 26
	small.tick(0, 1)
	check(card.get_meta("effect_tags", []).size() == 1, "Expired reroll reward disappears without an order mutation")
	small.consume_category_bonus(other)
	hud.sync_skill_states(player)
	check(not hud.pending_skill_words.visible and card.get_meta("effect_tags", []).is_empty(), "Even a mismatched personal serving clears consumed status and all category tags")
	small.category = category
	small.order_effects_changed.emit()
	small.consume_category_bonus(matching)
	check(card.get_meta("effect_tags", []).is_empty(), "Matching personal serving also clears category tags immediately")
	small.category = category
	small.order_effects_changed.emit()
	small.reset_temporary_state()
	hud.sync_skill_states(player)
	check(not hud.pending_skill_words.visible and card.get_meta("effect_tags", []).is_empty(), "Day reset clears both pending type and order tags")
	manager.clear_orders()

func run() -> void:
	set_meta("run_setup", {"character_id": &"vanilla", "small_skill_variant": Defs.SMALL, "big_skill_variant": Defs.BIG})
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	stop_ticks(main)
	paused = false
	var player: Node = main.get_node("Player")
	var flow: Node = main.get_node("LevelFlowController")
	var manager: Node = main.get_node("OrderManager")
	var skills: RefCounted = player.skill_controller
	check(skills.divinity != null and skills.small.variant_id == Defs.SMALL and skills.big.variant_id == Defs.BIG, "Real run setup selects Vanilla controllers")
	if skills.divinity == null:
		main.queue_free()
		await process_frame
		quit(1)
		return
	var divinity: RefCounted = skills.divinity
	var small: RefCounted = skills.small
	var big: RefCounted = skills.big
	var progress: RefCounted = flow.progression_state
	check(not player.lucky_dice.is_enabled(), "Vanilla never rolls Chi Baobao's dice")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	divinity.add_power(1000)
	check(divinity.stage() == 0, "Preparation cannot farm divine power")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.magic_current = 10
	flow.magic_max = 10
	divinity.on_energy_event(&"forage", {"source_region": &"left"})
	divinity.on_energy_event(&"kill", {"source_region": &"right"})
	divinity.on_energy_event(&"process", {})
	check(is_equal_approx(float(divinity.state().power), 8.0), "Forage and kills use source region; processing gives nothing")
	divinity.add_power(132)
	check(divinity.stage() == 1 and progress.get_divine_refreshes() == 1, "140 unlocks XP and immediate refresh")
	var ordinary_refresh: int = progress.skill_refreshes
	check(progress.spend_skill_refresh() and progress.skill_refreshes == ordinary_refresh and progress.get_divine_refreshes() == 0, "Goddess skill refresh spends daily bonus first")
	progress.refund_skill_refresh()
	check(progress.get_divine_refreshes() == 1 and progress.skill_refreshes == ordinary_refresh, "Failed replacement refunds the original daily credit")
	progress.spend_blessing_refresh()
	check(progress.get_divine_refreshes() == 0, "Skill and blessing share one daily credit")
	progress.day_index += 1
	check(progress.get_divine_refreshes() == 1, "Next day refills one daily credit")
	progress.day_index += 1
	check(progress.get_divine_refreshes() == 1, "Unused daily credits never accumulate")
	var previous_xp: int = progress.xp
	progress.add_xp(40)
	# XP is cumulative inside the current level; compare a separate snapshot
	# below for progression retention rather than assuming no level-up.
	check(progress.level > 1 or progress.xp > previous_xp, "Unlocked XP bonus participates in real progression")
	var base_move: float = player.get_current_move_speed()
	var base_work: float = player.get_work_progress_multiplier()
	var base_magic_max: int = flow.magic_max
	divinity.add_power(1360)
	check(divinity.stage() == 7 and flow.magic_max == base_magic_max + 2, "All seven thresholds unlock; magic capacity added once")
	check(is_equal_approx(player.get_current_move_speed() / base_move, 1.15) and is_equal_approx(player.get_work_progress_multiplier() / base_work, 1.2), "Passive speed increases use total multipliers")
	check(small.cost() == 1, "Stage six reduces revelation to one mana")
	skills.ultimate_energy = 0
	skills.add_energy(20)
	check(is_equal_approx(skills.ultimate_energy, 30), "Stage seven increases energy gain, not energy capacity")
	var snapshot: Dictionary = progress.get_snapshot()
	progress.apply_snapshot(snapshot)
	divinity.add_power(100)
	check(int(divinity.state().growth) == 1, "Snapshot retains divinity; first excess growth is at 1600")
	skills.reset_temporary_state()
	check(divinity.stage() == 7 and float(divinity.state().power) == 1600, "Day reset retains passive progress")
	var round_a: Array[int] = []
	var round_b: Array[int] = []
	small.bag.clear()
	small.previous_round.clear()
	for i in range(10):
		small._advance_card()
		if i < 5: round_a.append(small.current_card)
		else: round_b.append(small.current_card)
	var sorted_a := round_a.duplicate()
	var sorted_b := round_b.duplicate()
	sorted_a.sort()
	sorted_b.sort()
	check(sorted_a == [1,2,3,4,5] and sorted_b == [1,2,3,4,5] and round_a != round_b and round_a.back() != round_b.front(), "Each shuffled round includes every card once without repeat at boundary")
	var mana_before: int = flow.magic_current
	small.set_variant(&"vanilla_small_3")
	manager.clear_orders()
	check(not small.try_activate() and flow.magic_current == mana_before and small.cooldown_remaining == 0, "Invalid reroll spends no mana or cooldown")
	manager.add_orders([Groups._order("vanilla-reroll", 1, Items.DISH_CRISP_PLATE_ID, 0)])
	manager.take_order_at_slot(1)
	manager.customers["slot:1"].time_remaining = float(manager.customers["slot:1"].patience_duration) * 0.1
	var menu: Array[StringName] = [Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID]
	var visit: int = manager.customers["slot:1"].day_customer_index
	check(manager.can_divine_reroll(1, menu), "Accepted ordinary guest can choose a different menu dish")
	manager.divine_reroll(1, menu, 0.3, small.rng)
	check(StringName(manager.get_active_order_for_slot(1).dish_item_id) == Items.DISH_WHITE_PLATE_ID and is_equal_approx(float(manager.customers["slot:1"].time_remaining) / float(manager.customers["slot:1"].patience_duration), 0.4) and int(manager.customers["slot:1"].day_customer_index) == visit, "Reroll preserves visit and patience percentage before restoring fraction")
	manager.customers["slot:1"]["elite_customer"] = true
	check(not manager.can_divine_reroll(1, menu), "Elite guests cannot be rerolled")
	manager.customers["slot:1"]["elite_customer"] = false
	small.set_variant(&"vanilla_small_5")
	progress.gold = 100
	small.buff_remaining = 10
	check(small.try_instant_work(2.0) and progress.gold == 100, "Instant work reserves fee without charging before completion")
	var expected_bill: int = ceili(20 * (0.75 + 0.25 / player.get_work_progress_multiplier()))
	small.on_work_completed(&"wash")
	check(progress.gold == 100 - expected_bill, "Completed instant work pays modest work-speed-discounted fee")
	small.on_work_completed(&"wash")
	check(progress.gold == 100 - expected_bill, "Duplicate completion cannot charge twice")
	progress.gold = 3
	small.buff_remaining = 10
	small.try_instant_work(20)
	small.on_work_completed(&"repair")
	check(progress.gold == 0, "Insufficient gold clamps to zero while work succeeds")
	# Token travels through nested plate/assembly payload and can pay only once.
	small.set_variant(&"vanilla_small_4")
	player.clear_held_item()
	small._grant_ingredient(Items.VEG_LEAF_ID)
	var payload: Dictionary = player.get_held_item_payload()
	var tokens := Service.collect_tokens(payload)
	check(tokens.size() == 1, "Granted ingredient receives one authoritative token")
	var final_payload := Service.assembled([{"payload": payload}, {"payload": payload.duplicate(true)}])
	check(Service.collect_tokens(final_payload).size() == 1, "Assembly deduplicates tokens from portions")
	var order := {"dish_item_id": Items.DISH_CRISP_PLATE_ID, "gold_reward": 100, "xp_reward": 100}
	order.merge(final_payload)
	var paid: Dictionary = Service.reward_order(self, order, player)
	check(int(paid.gold_reward) == 150 and int(paid.xp_reward) == 150, "Enhanced ingredient served in time gives 50 percent reward")
	var second: Dictionary = Service.reward_order(self, order, player)
	check(int(second.gold_reward) == 100, "Copied payload cannot duplicate ingredient reward")
	var power_before: float = divinity.state().power
	Service.after_served(self, paid, player)
	check(is_equal_approx(float(divinity.state().power) - power_before, Defs.serve_power(Items.DISH_CRISP_PLATE_ID) + 20), "Serving pays base power plus personal ingredient bonus")
	player.clear_held_item()
	small.set_variant(&"vanilla_small_2")
	small.category = Items.get_item_category(Items.DISH_CRISP_PLATE_ID)
	small.category_enhanced = true
	paid = Service.reward_order(self, {"dish_item_id": Items.DISH_CRISP_PLATE_ID, "gold_reward": 100, "xp_reward": 100}, player)
	check(int(paid.gold_reward) == 135 and small.category == &"", "Correct personal serving consumes category for enhanced reward")
	Service.after_served(self, paid, player)
	# Teammate service contributes half power without consuming personal jobs.
	var teammate := Node.new()
	main.add_child(teammate)
	teammate.add_to_group("player")
	small.category = Items.get_item_category(Items.DISH_CRISP_PLATE_ID)
	power_before = divinity.state().power
	paid = Service.reward_order(self, {"dish_item_id": Items.DISH_CRISP_PLATE_ID, "gold_reward": 100, "xp_reward": 100}, teammate)
	Service.after_served(self, paid, teammate)
	check(is_equal_approx(float(divinity.state().power) - power_before, Defs.serve_power(Items.DISH_CRISP_PLATE_ID) * 0.5) and small.category != &"" and int(paid.gold_reward) == 100, "Teammates earn half divine power without consuming personal category")
	small.category = &""
	big.set_variant(Defs.BIG)
	big.try_activate()
	check(is_equal_approx(big.reward_bonus().x, 0.2), "Two players scale feast rewards by 0.8")
	big.reset_temporary_state()
	teammate.remove_from_group("player")
	teammate.queue_free()
	# Real input edges: aim start is free; movement moves only the cursor;
	# release commits once, including source-region kills and upgrade six.
	small.set_variant(&"vanilla_small_6")
	small.current_card = 1
	flow.magic_current = flow.magic_max
	player.input_gate.blocked_actions.clear()
	player.window_input_focused = true
	var old_position: Vector2 = player.global_position
	player.global_position = main.get_node("PrototypeMap").get_region_bounds(&"near").get_center()
	var target := SkillTarget.new()
	target.current_health = roundi(player.combat_controller.get_current_attack_damage() * 7.0)
	main.add_child(target)
	target.add_to_group("damageables")
	target.add_to_group("enemies")
	target.set_meta("spawn_region", &"right")
	target.global_position = player.global_position
	var starting_position: Vector2 = player.global_position
	mana_before = flow.magic_current
	power_before = divinity.state().power
	Input.action_press("skill_small")
	check(not small.try_activate() and small.aiming and flow.magic_current == mana_before, "Holding lightning starts aiming without spending")
	Input.action_press("move_right")
	small.tick(0.1, 1)
	player._physics_process(0.1)
	check(small.aim_position.x > starting_position.x and player.global_position.is_equal_approx(starting_position), "WASD moves lightning cursor while the character stays still")
	Input.action_release("move_right")
	Input.action_release("skill_small")
	small.tick(0.01, 1)
	check(target.is_dead and flow.magic_current == mana_before - 1 and not small.aiming, "Releasing lightning hits targets and commits one mana")
	check(is_equal_approx(float(divinity.state().power) - power_before, 17), "Random upgraded lightning earns source-region five plus six kill and six completion power")
	small.cooldown_remaining = 0
	small.current_card = 1
	target.remove_from_group("damageables")
	target.queue_free()
	small.aiming = true
	small.aim_position = player.global_position
	mana_before = flow.magic_current
	check(not small.release_lightning() and flow.magic_current == mana_before and small.current_card == 1, "Empty lightning releases neither consume mana nor rotate")
	player.global_position = old_position
	# Actual station processing settles fee at completion, preserves payload.
	small.set_variant(&"vanilla_small_5")
	var cutting: Node = main.get_node("CuttingStation")
	cutting.reset_state()
	player.clear_held_item()
	player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	check(cutting.receive_item_from_player(player), "Real cutting station receives raw ingredient")
	small.buff_remaining = 10
	progress.gold = 100
	cutting._advance_processing(0, player, true)
	check(not cutting.processing_active and progress.gold < 100 and small.instant_bill.is_empty(), "Real instant cutting finishes and charges immediately on work completion")
	var sink: Node = main.get_node_or_null("PlateSink")
	if sink != null:
		player.global_position = sink.to_global(sink.WASH_OFFSET)
		sink.visible = true
		sink.dirty_plates = 1
		sink.wash_progress = 0.5
		small.buff_remaining = 10
		progress.gold = 100
		sink.process_hold_interaction(player, 0.01)
		check(sink.dirty_plates == 0 and progress.gold < 100, "Instant washing supports an already partially completed bar")
		player.global_position = old_position
	# Actual order-taking uses remaining base seconds and settles once.
	manager.clear_orders()
	manager.add_orders([Groups._order("instant-order", 1, Items.DISH_CRISP_PLATE_ID, 0)])
	small.buff_remaining = 10
	progress.gold = 100
	check(manager.process_take_order_at_slot(1, 0.01, player) and bool(manager.customers["slot:1"].accepted) and progress.gold < 100 and small.instant_bill.is_empty(), "Real order taking instantly completes and settles its fee")
	# All six fixed/random upgrades remain selectable and use one mana after
	# stage six. Category, ingredient and instant work can cast in an empty room.
	for index in [2, 4, 5]:
		small.set_variant(StringName("vanilla_small_%d" % index))
		small.cooldown_remaining = 0
		flow.magic_current = flow.magic_max
		check(small.try_activate(), "Fixed small upgrade %d actually casts" % index)
	check(not Service.collect_tokens(player.get_held_item_payload()).is_empty(), "Food grant passes a token through real held-item payload")
	player.clear_held_item()
	# Real assembly -> plated dish -> serving counter -> progression payment.
	small.set_variant(&"vanilla_small_4")
	small._grant_ingredient(Items.VEG_LEAF_ID)
	payload = player.get_held_item_payload()
	player.clear_held_item()
	var assembly: Node = main.get_node("AssemblyStation")
	assembly.stored_items.clear()
	manager.clear_orders()
	manager.add_orders([Groups._order("vanilla-actual-service", 1, Items.DISH_CRISP_PLATE_ID, 0)])
	manager.take_order_at_slot(1)
	var actual_order: Dictionary = manager.get_active_order_for_slot(1)
	var first_ingredient := true
	for ingredient: Dictionary in actual_order.recipe_items:
		for i in range(int(ingredient.get("count", 1))):
			player.pick_up_item(StringName(ingredient.item_id), Items.get_item_texture(StringName(ingredient.item_id)), StringName(ingredient.get("process_state", &"")), "", payload if first_ingredient else {})
			check(assembly.receive_item_from_player(player), "Real assembly accepts recipe ingredient with token")
			first_ingredient = false
	check(assembly.interact_with_player(player), "Real assembly creates a tagged final dish")
	player.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	check(assembly.take_item_to_player(player) and not Service.collect_tokens(player.get_held_item_payload()).is_empty(), "Plating preserves the original ingredient token")
	small.category = Items.get_item_category(Items.DISH_CRISP_PLATE_ID)
	small.category_enhanced = true
	small.category_random = false
	big.set_variant(Defs.BIG)
	big.try_activate()
	var gold_before: int = progress.gold
	power_before = divinity.state().power
	var counter: Node = main.get_node("ServingCounter")
	check(counter._deliver_item(player, 0, false), "Real serving counter accepts the plated tagged dish")
	check(progress.gold - gold_before == roundi(float(actual_order.gold_reward) * 2.1), "Category, ingredient and feast add on one real gold payment")
	check(is_equal_approx(float(divinity.state().power) - power_before, Defs.serve_power(Items.DISH_CRISP_PLATE_ID) + 15 + 20 + 8), "Real delivery grants each divine reward once")
	big.reset_temporary_state()
	player.clear_held_item()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	# Timed ingredient completion expires to its ordinary enhanced reward.
	small._grant_ingredient(Items.VEG_LEAF_ID)
	final_payload = Service.assembled(player.get_held_item_payload())
	divinity.clock += 36
	order = {"dish_item_id": Items.DISH_CRISP_PLATE_ID, "gold_reward": 100, "xp_reward": 100}
	order.merge(final_payload)
	paid = Service.reward_order(self, order, player)
	check(int(paid.gold_reward) == 130 and Array(paid.get("vanilla_pending_power", [])).is_empty(), "Late ingredient dish retains 30 percent reward without timely power")
	player.clear_held_item()
	# Enhanced reroll reward belongs to the owner even when a teammate serves.
	small.reroll_target = {"customer": "slot:1", "visit": 1234, "until": divinity.clock + 25, "enhanced": true, "random": true}
	power_before = divinity.state().power
	small.on_served({"customer_id": "slot:1", "day_customer_index": 1233}, null)
	check(float(divinity.state().power) == power_before and not small.reroll_target.is_empty(), "Replacement visitor cannot claim a previous reroll job")
	small.on_served({"customer_id": "slot:1", "day_customer_index": 1234}, null)
	check(float(divinity.state().power) - power_before == 21 and small.reroll_target.is_empty(), "Timely reroll rewards its owner including random-upgrade completion")
	manager.clear_orders()
	manager.add_orders([Groups._order("freeze-active", 1, Items.DISH_CRISP_PLATE_ID, 0), Groups._order("freeze-waiting", 2, Items.DISH_WHITE_PLATE_ID, 0)])
	manager.take_order_at_slot(1)
	for index in range(0, 7):
		big.set_variant(Defs.BIG if index == 0 else StringName("vanilla_big_%d" % index))
		big.reset_temporary_state()
		check(big.try_activate(), "Feast variant %d activates" % index)
		var energy_before: float = skills.ultimate_energy
		skills.add_energy(100)
		check(skills.ultimate_energy == energy_before, "Active feast blocks new energy for variant %d" % index)
		if index == 3: check(big.reward_bonus() == Vector2(0.8, 0), "Gold feast changes only gold")
		if index == 6: check(big.reward_bonus() == Vector2(0, 0.8), "Experience feast changes only XP")
		if index == 4:
			var remaining: float = manager.customers["slot:1"].time_remaining
			var waiting_remaining: float = manager.customers["slot:2"].order_take_time_remaining
			manager._process(2)
			check(manager.customers["slot:1"].time_remaining == remaining and Service.patience_frozen(self), "Freeze stops accepted ordinary patience")
			check(manager.customers["slot:2"].order_take_time_remaining == waiting_remaining, "Freeze also stops unaccepted guest patience")
			manager.special_guest_active = true
			manager.special_guest_time_remaining = 0
			manager.special_guest_overdue = true
			manager.special_guest_penalty_cooldown = 1
			manager._process(2)
			check(manager.special_guest_penalty_cooldown == 1, "Freeze stops zero-patience BOSS penalties")
			manager.special_guest_active = false
		if index == 5:
			check(big.remaining == 40 and is_equal_approx(big.reward_bonus().x, 0.05), "Long feast starts at five percent for forty seconds")
			for i in range(30): big.on_served(player)
			check(is_equal_approx(big.reward_bonus().x, 0.65), "Long feast stacks cap at sixty-five percent")
		if index == 2:
			flow.magic_current = 0
			for i in range(10): big.on_served(player)
			check(flow.magic_current == 6, "Mana conversion consumes feast extra power only, capped at six")
		big.tick(100)
		check(big.stacks == 0 and big.remaining == 0, "Feast expiry clears all stacks")
	check_order_effect_hud(main, player, flow)
	# The real effects panel can inspect every Vanilla state while paused.
	small.buff_remaining = 5
	main.run_effects_panel.open_effects(main)
	check(not main.run_effects_panel.entries(0).is_empty() and not main.run_effects_panel.entries(2).is_empty(), "Effects panel renders passive and pending instant-work status")
	main.run_effects_panel.close()
	# Boss buffer retains earnings; after result / night they stop.
	flow.run_context.boss_arrival_countdown_remaining = 30
	power_before = divinity.state().power
	divinity.add_power(3)
	check(float(divinity.state().power) == power_before + 3, "BOSS thirty-second buffer continues divine earnings")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	power_before = divinity.state().power
	divinity.add_power(100)
	check(float(divinity.state().power) == power_before, "Night practice cannot farm divine power")
	small._grant_ingredient(Items.VEG_LEAF_ID)
	check(Service.collect_tokens(player.get_held_item_payload()).is_empty(), "Night practice cannot mint persistent divine ingredient tags")
	flow.run_context.state = Context.LevelState.LEVEL_SUCCESS
	power_before = divinity.state().power
	divinity.add_power(999)
	check(float(divinity.state().power) == power_before, "Result state cannot earn divine power")
	check(preload("res://Scripts/Player/SkillUpgradeDefs.gd").get_pool(&"small", Defs.SMALL).size() == 6, "Goddess upgrade pool contains six Vanilla small upgrades")
	main.queue_free()
	await process_frame
	var start: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(start)
	await process_frame
	start._select_character(&"vanilla", true)
	check(start.character_name_label.text == "梵倪拉" and start.is_character_confirmed, "Title allows selecting Vanilla with descriptions")
	start._show_prepare()
	for i in range(4): await process_frame
	check(start.prepare_start_button.get_global_rect().end.y <= root.get_visible_rect().end.y, "Character descriptions never push the start button outside the viewport")
	var skill_briefings: Node = start.prepare_root.find_child("VanillaSmallSkillBriefings", true, false)
	check(skill_briefings is GridContainer and skill_briefings.get_child_count() == 5, "Vanilla character page shows all five small-skill descriptions together")
	check(start.prepare_root.find_child("CharacterContentScroll", true, false) == null, "Character information requires no scrolling page")
	start.queue_free()
	await process_frame
	print("VANILLA CHARACTER: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
