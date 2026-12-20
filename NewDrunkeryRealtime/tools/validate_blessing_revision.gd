extends "res://tools/validate_conveyor_serving.gd"

const Defs = preload("res://Scripts/Progression/BlessingDefs.gd")
const Eligibility = preload("res://Scripts/Progression/BlessingEligibility.gd")
const State = preload("res://Scripts/Core/RunProgressionState.gd")
const Selection = preload("res://Scripts/Progression/BlessingSelectionFlow.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
var runtime: RefCounted

class ScriptedDie extends "res://Scripts/Player/LuckyDicePassive.gd":
	var faces: Array[int] = []
	func _roll_face() -> int: return faces.pop_front()

func equip(names: Array) -> void:
	var empty: Array[StringName] = []
	player.set_owned_blessings_for_run(empty)
	runtime.temporary.clear()
	runtime.today_luck_stat = &""
	runtime.timers.clear()
	runtime.cooldowns.clear()
	runtime.counters.clear()
	runtime.end_player_attack()
	runtime.perfect_release = false
	runtime.pending_next_attack_multiplier = 1.0
	runtime.light_combo_stacks = 0
	runtime.light_combo_target_id = 0
	runtime.rhythm_stacks = 0
	flow.progression_state.blessing_runtime_snapshot.clear()
	for title in names: player.apply_blessing(Defs.get_id_by_title(title))

func near(actual: float, expected: float, message: String) -> void:
	check(absf(actual - expected) < 0.001, "%s: %.4f = %.4f" % [message, actual, expected])

func seed_probability(rate: float, success: bool) -> int:
	var random := RandomNumberGenerator.new()
	for i in range(10000):
		random.seed = i
		if (random.randf() < rate) == success: return i
	return -1

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	player = main.get_node("Player")
	runtime = player.blessing_controller
	clear()
	var all := Defs.create_default_blessings()
	check(all.size() == 90, "Exactly 90 approved blessings")
	var common := 0
	var ids := {}
	for data in all:
		check(not ids.has(data.id) and not String(data.summary).is_empty() and not String(data.description).is_empty(), "Unique ID, summary, detail: " + data.title)
		ids[data.id] = true
		if data.type == &"general": common += 1
	check(common == 60, "60 common and 30 character blessings")
	equip(["力量祝福", "战神之锋", "战神之瞩"])
	near(runtime.get_attack_stat_multiplier(), 1.3, "Attack stat is separate")
	var target := Node2D.new()
	main.add_child(target)
	near(runtime.modify_attack_damage(130, target, false, 0), 241, "Damage bonuses share damage layer, attack independent")
	equip(["迅捷祝福"])
	near(runtime.get_move_speed_multiplier(), 1.2, "Swiftness 20%")
	equip(["守护祝福"])
	near(player.get_current_max_health(), 130, "Guardian 30%")
	equip(["坚韧祝福"])
	player.combat_controller.current_health = 40
	player.combat_controller.heal(10)
	check(player.combat_controller.current_health == 54, "Healing bonus applies to direct heals")
	equip(["牛马赐福", "刀工娴熟", "磨刀精神"])
	runtime.still_time = 2
	near(runtime.get_work_multiplier(Items.PROCESS_STATE_CUT), 1.0 + .25 + .5 + .5, "Manual efficiency adds within the ordinary work layer")
	equip(["重力加速度", "一路向北"])
	player.movement_input_direction = Vector2.DOWN
	near(runtime.get_move_speed_multiplier(), 1.3, "South movement")
	player.movement_input_direction = Vector2.UP
	near(runtime.get_move_speed_multiplier(), 1.3, "North movement")
	equip(["长跑选手"])
	runtime.continuous_move_time = 5
	near(runtime.get_move_speed_multiplier(), 1.3, "Runner capped 30%")
	equip(["合理摸鱼"])
	runtime.day_elapsed = 0
	near(runtime.get_work_multiplier(), 0.7, "Slack starts -30%")
	runtime.day_elapsed = 240
	near(runtime.get_work_multiplier(), 1.5, "Slack ends net +50%")
	equip(["熟能生巧"])
	for i in range(10): runtime.on_work_completed(&"cut")
	runtime.tick(0.8)
	near(runtime.get_work_multiplier(), 1.05, "Practice counter does not tick down")
	runtime.begin_day()
	near(runtime.get_work_multiplier(), 1.05, "Practice persists next day")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	runtime.on_work_completed(&"cut")
	near(runtime.get_work_multiplier(), 1.05, "Night practice cannot farm permanent work")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	equip(["厚积薄发"])
	flow.magic_current = flow.magic_max
	runtime.tick(0.01)
	flow.magic_current -= 1
	near(runtime.get_attack_stat_multiplier(), 1.3, "Full-mana lingers after spending")
	runtime.tick(3.01)
	near(runtime.get_attack_stat_multiplier(), 1, "Full-mana expires after 3 seconds")
	equip(["猎神之风", "猎神之刃", "猎神之护"])
	check(runtime.on_unit_killed(target, 2) == 3, "One extra drop")
	runtime.on_unit_killed(target, 2)
	near(runtime.shield_amount, 50, "Kill shields stack to half max HP")
	near(runtime.get_move_speed_multiplier(), 1.3, "Kill speed 30%")
	equip(["玄武"])
	runtime.on_dash_started()
	runtime.turtle_shield -= 10
	runtime.on_dash_started()
	near(runtime.turtle_shield, 30, "Turtle refreshes, never stacks")
	equip(["玄武", "黄龙"])
	runtime.on_dash_started()
	near(runtime.turtle_shield, 60, "Yellow dragon doubles turtle")
	equip(["青龙", "黄龙"])
	player.combat_controller.current_health = 10
	runtime.on_magic_spent(2)
	check(player.combat_controller.current_health == 18, "Dragon heals 4% max per mana")
	equip(["白虎", "黄龙"])
	runtime.on_skill_cast(true, false)
	near(runtime.get_move_speed_multiplier(), 2, "Tiger doubled magnitude")
	near(runtime.timers.tiger, 10, "Tiger duration unchanged")
	equip(["破甲余波"])
	check(runtime.modify_attack_damage(100, target, true, 0) == 100, "First heavy applies exposure after hit")
	preload("res://Scripts/Progression/BlessingExposure.gd").apply(target)
	check(preload("res://Scripts/Facilities/FacilityControlEffect.gd").damage(target, 100) == 150, "Exposure affects hits from all sources")
	target.get_node("BlessingExposure")._process(3.1)
	check(preload("res://Scripts/Facilities/FacilityControlEffect.gd").damage(target, 100) == 100, "Exposure expires")
	equip(["回响利刃", "致命节奏"])
	for i in range(12):
		runtime.begin_player_attack(false)
		runtime.modify_attack_damage(100, target, false, 0)
		runtime.end_player_attack()
	check(runtime.light_combo_stacks == 10 and runtime.rhythm_stacks == 5, "Attack stacks cap correctly")
	near(runtime.get_attack_speed_multiplier(), 1.5, "Attack speed shortens cooldown")
	equip(["闪避突袭"])
	runtime.on_dash_finished()
	runtime.begin_player_attack(false)
	check(runtime.modify_attack_damage(100, target, false, 0) == 150, "Dash empowers next attack")
	runtime.end_player_attack()
	runtime.begin_player_attack(false)
	check(runtime.modify_attack_damage(100, target, false, 0) == 100, "Next attack consumed once")
	equip(["完美&精准"])
	runtime.record_heavy_release(.1)
	runtime.begin_player_attack(true)
	check(runtime.modify_attack_damage(100, target, true, 0) == 200, "Perfect 0.1 second window")
	equip(["战神之腕"])
	near(runtime.get_heavy_charge_duration(.85) + player.light_attack_release_window, 3, "Heavy wrist total charge 3 seconds")
	near(runtime.get_heavy_range_multiplier(true), 1.8, "Heavy wrist range 180%")
	near(runtime.get_heavy_damage_multiplier(2.2), 5.5, "Heavy wrist 550% attack")
	check(runtime.never_cancel_full_charge(), "Heavy wrist no overhold cancel")
	equip(["本能避险"])
	player.combat_controller.current_health = 30
	check(runtime.dash_magic_cost(1) == 0, "Low HP free dash")
	runtime.on_dash_paid(0)
	check(runtime.dash_magic_cost(1) == 1, "Free dash has 3 second cooldown")
	equip(["优雅"])
	flow.magic_current = 0
	runtime.on_dash_paid(1)
	runtime.on_skill_dodged()
	runtime.on_skill_dodged()
	check(flow.magic_current == 1, "Dodge refunds once per dash")
	equip(["农耕血脉"])
	runtime.rng.seed = seed_probability(.5, true)
	check(runtime.on_forage_yield(2) in [3, 4], "Farming extra 1-2")
	equip(["气运加身"])
	near(runtime.probability(.6), 1, "Probability cap 100%")
	near(runtime.probability(.25), .5, "Probability doubled")
	equip(["天生好运"])
	runtime.rng.seed = seed_probability(.25, true)
	check(runtime.on_magic_spent(3) == 3, "Luck refunds entire spend")
	equip(["准时开灶"])
	runtime.tick(60)
	check(runtime.try_instant_work(&"cut") and not runtime.try_instant_work(&"cut") and runtime.try_instant_work(&"wash"), "Instant work categories independent")
	runtime.tick(60)
	check(runtime.try_instant_work(&"cut"), "Instant work renews after 60 seconds")
	equip(["交流大师"])
	near(runtime.patience_recovery_multiplier({"special_guest": true}) * .1, .18, "Boss beverage restores 18%")
	near(runtime.patience_recovery_multiplier({"special_guest": true}) * .2, .36, "Boss dish restores 36%")
	equip(["巧妙拖延"])
	near(runtime.patience_recovery_multiplier({"elite_customer": true}), 2, "Elite recovery doubled")
	equip(["快速服务"])
	runtime.on_order_taken({}, true)
	near(runtime.timers.response_move, 5, "Quick service lasts five seconds")
	equip(["满足笑容", "古代复读机"])
	for i in range(4): runtime.on_order_completed({"dish_item_id": Items.DISH_CRISP_PLATE_ID, "gold_reward": 100, "xp_reward": 100})
	var reward: Dictionary = runtime.on_order_completed({"dish_item_id": Items.DISH_CRISP_PLATE_ID, "gold_reward": 100, "xp_reward": 100})
	check(reward.gold_reward == 130 and reward.xp_reward == 130, "Repeat dish boosts both rewards, max three")
	equip(["多彩餐盘"])
	for i in range(6): reward = runtime.on_order_completed({"dish_item_id": Items.DISH_CRISP_PLATE_ID if i % 2 == 0 else Items.DISH_WHITE_PLATE_ID, "gold_reward": 100, "xp_reward": 100})
	check(reward.gold_reward == 125 and reward.xp_reward == 125, "Variety max five")
	equip(["开门红"])
	reward = runtime.on_order_completed({"gold_reward": 100, "xp_reward": 100, "customer_completed": true, "day_completed_customer_index": 2})
	check(reward.gold_reward == 150 and reward.xp_reward == 100, "First three completed guests gold only")
	equip(["组合巧手"])
	runtime.on_assembly_result(true, Items.DISH_CRISP_PLATE_ID, [])
	near(runtime.timers.assembly_work, 10, "Assembly work ten seconds")
	equip(["烤炉工"])
	runtime.on_station_item_taken(Items.PROCESS_STATE_ROAST_MEDIUM, true)
	near(runtime.timers.hot_move, 1, "Roast pickup burst one second")
	equip(["批量处理", "刀锤交错"])
	runtime.on_manual_process_completed(Items.PROCESS_STATE_CUT)
	near(runtime.get_work_multiplier(Items.PROCESS_STATE_CUT), 1.5, "Repeat processing 50%")
	near(runtime.get_work_multiplier(Items.PROCESS_STATE_GRIND_FINE), 1.5, "Alternating processing 50%")
	equip(["玩水", "厨具亲和"])
	flow.magic_current = 0
	runtime.on_work_completed(&"wash")
	check(flow.magic_current == 2, "Wash restores two mana")
	near(runtime.get_work_multiplier(&"wash"), .7, "Wash speed penalty")
	runtime.on_manual_process_completed(Items.PROCESS_STATE_CUT)
	runtime.on_manual_process_completed(Items.PROCESS_STATE_GRIND_FINE)
	check(flow.magic_current == 3, "Two manual completions one mana")
	equip(["懒惰之手"])
	var gold: int = flow.progression_state.gold
	runtime.tick(1)
	check(flow.progression_state.gold == gold + 1, "Lazy one gold per second")
	runtime.on_order_completed({"automated_delivery": true})
	check(runtime._cooldown_ready("lazy"), "Conveyor service does not interrupt lazy")
	runtime.on_order_completed({})
	runtime.tick(1)
	check(flow.progression_state.gold == gold + 1, "Manual service interrupts lazy")
	equip(["魔力收藏家"])
	flow.magic_current = 3
	gold = flow.progression_state.gold
	runtime.tick(19)
	check(flow.progression_state.gold == gold, "Collector does not trigger early")
	runtime.tick(1)
	check(flow.progression_state.gold == gold + 6, "Collector every twenty seconds")
	equip(["火焰手", "冰块多多", "一生二", "魔力捕手"])
	for pair in [[&"fire_furnace", 2], [&"water_dispenser", 2], [&"duplicator", 3], [&"net_rack", 3]]:
		check(runtime.facility_cost(pair[0], pair[1]) == pair[1] - 1, "Facility cost reduced: " + String(pair[0]))
	await _eligibility_and_dice()
	await _facility_behaviors()
	await _integration_behaviors()
	await _remaining_behaviors()
	await _capture_ui()
	target.free()
	print("BLESSING REVISION: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(1 if not failures.is_empty() else 0)

func _eligibility_and_dice() -> void:
	var state := State.new()
	state.reset(0)
	equip([])
	for title in ["气运加身", "黄龙", "美食编辑之魂"]:
		check(not Eligibility.can_offer(Defs.get_definition(Defs.get_id_by_title(title)), state, player), "Ultimate gated before prerequisites: " + title)
	for title in ["青龙", "白虎", "朱雀", "玄武"]: state.add_blessing(Defs.get_id_by_title(title))
	var yellow := Defs.get_id_by_title("黄龙")
	check(Eligibility.can_offer(Defs.get_definition(yellow), state, player), "Four beasts unlock yellow dragon")
	check(state.add_blessing(yellow), "Claim ultimate")
	state.remove_blessing(yellow)
	check(not state.add_blessing(Defs.get_id_by_title("气运加身")), "Selling cannot reset ultimate lifetime slot")
	var restored := State.new()
	restored.apply_snapshot(state.get_snapshot())
	check(not restored.add_blessing(Defs.get_id_by_title("美食编辑之魂")), "Ultimate claim persists snapshot")
	state.reset(0)
	for title in Eligibility.PROBABILITY.slice(0, 5): state.add_blessing(Defs.get_id_by_title(title))
	check(Eligibility.can_offer(Defs.get_definition(Defs.get_id_by_title("气运加身")), state, player), "Five permanent probability blessings unlock ultimate")
	state.reset(0)
	runtime.counters = {"big_casts": 5, "assemblies": 30, "serves": 31}
	check(not Eligibility.can_offer(Defs.get_definition(Defs.get_id_by_title("美食编辑之魂")), state, player), "Editor needs strictly more than thirty assemblies")
	runtime.counters.assemblies = 31
	check(Eligibility.can_offer(Defs.get_definition(Defs.get_id_by_title("美食编辑之魂")), state, player), "Editor eligible only after all three milestones")
	state.add_blessing(Defs.get_id_by_title("加注骰"))
	for title in Eligibility.DICE:
		check(not Eligibility.can_offer(Defs.get_definition(Defs.get_id_by_title(title)), state, player), "Dice exclusivity: " + title)
	equip(["加注骰"])
	player.lucky_dice.reset()
	var reward := {"gold_reward": 100}
	player.lucky_dice._apply_face(reward, 3)
	near(player.lucky_dice.get_move_multiplier(), 1.18, "Raise die doubles speed magnitude")
	near(player.lucky_dice.move_remaining, 6, "Raise die doubles speed duration")
	player.lucky_dice._apply_face(reward, 6)
	near(player.lucky_dice.get_move_multiplier(), 1.09, "Raise die six normal")
	equip(["禁魔三角骰"])
	flow.magic_current = 0
	player.lucky_dice._apply_face(reward, 6)
	check(flow.magic_current == 0, "Triangle six excludes mana")
	near(player.lucky_dice.get_move_multiplier(), 1.18, "Triangle six doubles 3-5")
	equip(["赌怪！"])
	var faces: Array[int] = player.lucky_dice._roll_faces()
	check(faces.size() == 2 and faces[0] in [1, 6] and faces[1] in [1, 6], "Gambler two separate 1/6 dice")
	equip(["作弊骰"])
	for seed_value in range(50):
		player.lucky_dice.rng.seed = seed_value
		check(player.lucky_dice._roll_faces()[0] != 1, "Cheat die excludes one")
	equip(["奖励骰"])
	var chained := ScriptedDie.new()
	chained.setup(player)
	for i in range(20): chained.faces.append(6)
	chained.faces.append(2)
	var chain: Array[int] = chained._roll_faces()
	check(chain.size() == 21 and chain.back() == 2, "Reward die continues past twelve bonus rolls until non-six")
	equip(["美食编辑之魂"])
	runtime.begin_day()
	check(runtime.temporary.size() == 3, "Editor grants three temporary exclusive blessings")
	for id in runtime.temporary:
		check(not bool(Defs.get_definition(id).ultimate) and Defs.get_definition(id).type == &"chi_baobao", "Editor excludes common and ultimate")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	runtime.tick(.1)
	check(runtime.temporary.size() == 3, "Editor survives preparation phase")
	runtime.end_day()
	check(runtime.temporary.is_empty(), "Editor clears at night")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE

func _facility_behaviors() -> void:
	equip(["一生二", "火焰手", "冰块多多", "魔力捕手", "灯光指挥", "节约用水"])
	var copy := Catalog.create(&"duplicator")
	main.add_child(copy)
	stop(copy)
	flow.magic_current = 10
	Cargo.give(player, {"item_id": Items.get_recipe_for_dish(Items.DISH_CRISP_PLATE_ID)[0].item_id, "process_state": Items.PROCESS_STATE_NONE})
	check(copy.receive_item_from_player(player), "Duplicator accepts actual raw ingredient")
	check(flow.magic_current == 8, "Duplicator charges two mana")
	player.clear_held_item()
	check(copy.take_item_to_player(player), "First enhanced copy available")
	player.clear_held_item()
	check(copy.take_item_to_player(player), "Second enhanced copy available")
	player.clear_held_item()
	check(not copy.take_item_to_player(player), "No third enhanced copy")
	var water := Catalog.create(&"water_dispenser")
	main.add_child(water)
	stop(water)
	check(water.take_item_to_player(player), "Enhanced water produced")
	check(bool(player.get_held_item_payload().get("max_patience_water", false)), "Enhanced water carries restoration rule")
	player.clear_held_item()
	var net := Catalog.create(&"net_rack")
	main.add_child(net)
	stop(net)
	check(net.take_item_to_player(player), "Enhanced net produced")
	near(float(player.get_held_item_payload().get("net_duration_multiplier", 0)), 2, "Net preserves double duration in payload")
	player.clear_held_item()
	var lamp: Node = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	lamp.facility_type = &"lamp"
	main.add_child(lamp)
	stop(lamp)
	flow.magic_current = 10
	check(lamp.try_blessing_interaction(player), "Lamp accepts K boost")
	near(lamp.get_cook_speed_multiplier(), 1.4, "Lamp doubles bonus rather than entire speed")
	check(flow.magic_current == 8, "Lamp boost costs two")
	for node in [copy, water, net, lamp]: node.free()

func _integration_behaviors() -> void:
	clear()
	var storage: Node = main.get_node("StorageManager")
	var base_id: StringName = Items.get_recipe_for_dish(Items.DISH_CRISP_PLATE_ID)[0].item_id
	equip(["节约用水"])
	var barrel: Node = main.get_node("FixedBarrelLeftD")
	barrel.show()
	barrel.reset_state()
	Cargo.give(player, {"item_id": Items.RICE_ID})
	runtime.rng.seed = seed_probability(.25, true)
	check(barrel.receive_item_from_player(player), "Real barrel accepts depositor ingredient")
	barrel._advance_fill(100)
	check(barrel.serving_count == (barrel.servings_per_fill + barrel.extra_servings_per_fill) * 2, "Double brewing yield not clipped by barrel capacity")
	barrel.reset_state()
	Cargo.give(player, {"item_id": Items.RICE_ID})
	var cargo := Cargo.drop(main, Vector2.ZERO, Cargo.held(player))
	player.clear_held_item()
	runtime.rng.seed = seed_probability(.25, true)
	check(barrel.receive_item_from_player(cargo), "Belt cargo can brew")
	check(barrel.queued_yield_multipliers[0] == 2, "Belt brewing resolves original depositor blessing")
	cargo.free()
	barrel.reset_state()
	equip(["化肥知识"])
	var culture := Catalog.create(&"culture")
	main.add_child(culture)
	stop(culture)
	Cargo.give(player, {"item_id": base_id})
	check(culture.receive_item_from_player(player), "Culture accepts seed")
	culture._process(10)
	near(culture.growth, 15, "Culture depositor produces fifty percent faster")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	culture._process(10)
	near(culture.growth, 15, "Enhanced culture still grows daytime only")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	culture.free()
	equip(["营销话术"])
	var flyer := Catalog.create(&"flyer")
	main.add_child(flyer)
	stop(flyer)
	flow.magic_current = 10
	check(flyer.take_item_to_player(player), "Marketing summons a real customer")
	var marketed := false
	for customer in manager.customers.values():
		if is_equal_approx(float(customer.get("facility_reward_multiplier", 1)), 1.2): marketed = true
	for customer in flow.customer_traffic.waiting_guests:
		if is_equal_approx(float(customer.get("facility_reward_multiplier", 1)), 1.2): marketed = true
	check(marketed, "Marketing total bonus twenty percent, queued or seated")
	flyer.free()
	clear()
	equip(["交流大师"])
	var orders: Array[Dictionary] = Groups.get_boss_special_orders(&"scarab")
	manager.set_orders(orders)
	check(manager.take_order_at_slot(1, player), "Boss accepts current course")
	var duration: float = manager.special_guest_patience_duration
	manager.special_guest_time_remaining = duration * .1
	var first: Dictionary = manager.get_active_orders()[0]
	var fraction := .1 if Items.is_drink(StringName(first.dish_item_id)) else .2
	manager.complete_current_order(1, true, String(first.order_id), {"serving_player_id": player.get_instance_id()})
	near(manager.special_guest_time_remaining / duration, .1 + fraction * 1.8, "Real boss serving applies 1.8 base recovery")
	clear()
	equip(["效率证明"])
	manager.add_orders([Groups._order("a", 1, Items.DISH_CRISP_PLATE_ID, 100), Groups._order("b", 2, Items.DISH_CRISP_PLATE_ID, 100)])
	manager.take_order_at_slot(1, player)
	var waiting: Dictionary = manager.customers["slot:2"]
	waiting.order_take_time_remaining = 10
	var before := float(waiting.order_take_time_remaining)
	var lost := float(waiting.order_take_patience_duration) - before
	runtime.on_other_customer_completed()
	near(waiting.order_take_time_remaining, before + lost * .2, "Efficiency restores twenty percent lost waiting patience")
	clear()
	equip(["热情好客"])
	order(1)
	runtime.rng.seed = seed_probability(.5, true)
	check(manager.process_take_order_at_slot(1, .01, player) and manager.get_active_orders().size() == 1, "Hospitality actually accepts order instantly")
	clear()
	equip(["快速服务"])
	order(1)
	manager.customers["slot:1"].order_take_time_remaining -= 4.9
	manager.process_take_order_at_slot(1, .01, player)
	manager.customers["slot:1"].order_take_time_remaining -= 2
	manager.process_take_order_at_slot(1, 1, player)
	check(float(runtime.timers.get("response_move", 0)) == 5, "Quick service evaluates start, not readbar completion")
	clear()
	equip(["剩料大师"])
	var old_stock: int = storage.get_stock(base_id)
	runtime.rng.seed = seed_probability(.5, true)
	runtime.on_assembly_result(true, Items.DISH_CRISP_PLATE_ID, [{"item_id": base_id, "process_state": Items.PROCESS_STATE_CUT}])
	check(storage.get_stock(base_id) == old_stock + 1, "Leftovers refunds directly into stock")
	equip(["垃圾处理者"])
	var assembly: Node = main.get_node("AssemblyStation")
	assembly.stored_items.assign([{"item_id": Items.TRASH_ID, "payload": {"trash_ingredients": [{"item_id": base_id}, {"item_id": base_id}, {"item_id": Items.DRINK_GOLD_ALE_ID}]}}])
	old_stock = storage.get_stock(base_id)
	check(runtime.try_dispose_trash(assembly), "Trash can be disposed in assembly empty-handed")
	check(assembly.stored_items.is_empty() and storage.get_stock(base_id) == old_stock + 1, "Trash returns half eligible ingredients, excludes beverage")
	var table: Node = main.get_node("PrepTable")
	table.has_item = true
	table.item_id = Items.TRASH_ID
	table.item_payload = {"uses_plate": true, "trash_ingredients": [{"item_id": base_id}, {"item_id": base_id}]}
	check(runtime.try_dispose_trash(table) and table.item_id == Items.DIRTY_PLATE_ID, "Plated garbage cleanup preserves finite plate")
	equip(["轻装铁皮车", "驾照持有者"])
	var vehicle := Catalog.create(&"forklift")
	main.add_child(vehicle)
	stop(vehicle)
	vehicle.driver = player
	check(not vehicle.take_damage(100, Vector2.RIGHT, &"contact") and vehicle.health == vehicle.MAX_HEALTH, "Light vehicle ignores collision damage")
	vehicle.driver = null
	vehicle.free()
	equip(["除虫专家"])
	var scarab: Node = load("res://Scripts/Enemies/ScarabEnemy.gd").new()
	main.add_child(scarab)
	stop(scarab)
	scarab.receive_player_hit(100, Vector2.RIGHT, player, false)
	check(scarab.is_dead, "Pest expert light attack removes three scarab pips")
	scarab.free()
	equip(["止沙铲"])
	player.quicksand_pull_velocity = Vector2.ZERO
	player.apply_quicksand_pull(Vector2(100, 0))
	near(player.quicksand_pull_velocity.x, 50, "Sand pull halved")
	player.quicksand_pull_velocity = Vector2.ZERO
	equip(["清障大锤"])
	var map: Node = main.get_node("PrototypeMap")
	var art: Node = map.environment_art
	var obstacle: Dictionary = {}
	for item in art.environment_decorations:
		if bool(item.get("solid", false)):
			obstacle = item
			break
	check(not obstacle.is_empty(), "Map fixture has breakable solid obstacle")
	if not obstacle.is_empty():
		check(art.break_obstacles(player, obstacle.position + Vector2(-100, 0), Vector2.RIGHT, 130, PI / 3) > 0, "Heavy hammer clears obstacle")
		check(not bool(obstacle.solid) and bool(obstacle.destroyed), "Hammer updates both collision data and artwork state")
	equip(["转运"])
	var personal: int = flow.progression_state.personal_blessing_refreshes.get("1", 0)
	var shared: int = flow.progression_state.blessing_refreshes
	check(personal >= 4 and flow.progression_state.spend_personal_or_shared_refresh("1"), "Turn luck adds personal refreshes")
	check(flow.progression_state.personal_blessing_refreshes["1"] == personal - 1 and flow.progression_state.blessing_refreshes == shared, "Personal refresh spends before shared stock")
	var effects: Node = main.run_effects_panel
	effects.host = main
	effects.state = flow.progression_state
	effects.player = player
	effects.entries(0)
	effects.entries(1)
	effects.entries(2)
	check(true, "All three effects panel categories render new runtime safely")

func _remaining_behaviors() -> void:
	clear()
	var map: Node = main.get_node("PrototypeMap")
	var kitchen: Rect2 = map.get_region_bounds(&"kitchen")
	player.global_position = kitchen.get_center()
	equip(["欢迎光临！"])
	near(runtime.get_move_speed_multiplier(), 1.3, "Welcome applies in actual kitchen")
	equip(["热盘快递"])
	Cargo.give(player, {"item_id": Items.DISH_CRISP_PLATE_ID})
	near(runtime.get_move_speed_multiplier(), 1.3, "Hot delivery accelerates food")
	player.clear_held_item()
	Cargo.give(player, {"item_id": Items.DRINK_GOLD_ALE_ID})
	near(runtime.get_move_speed_multiplier(), 1, "Hot delivery excludes drinks")
	player.clear_held_item()
	equip(["虚空步伐"])
	runtime.on_door_crossed()
	near(runtime.get_move_speed_multiplier(), 1.5, "Door crossing fifty percent speed")
	runtime.tick(3.1)
	runtime.on_door_crossed()
	near(runtime.get_move_speed_multiplier(), 1, "Door crossing respects ten second cooldown")
	equip(["囤积癖"])
	var storage: Node = main.get_node("StorageManager")
	for id in storage.fresh_stock.keys(): storage.clear_item_stock(id)
	storage.add_stock(Items.VEG_LEAF_ID, 60)
	near(runtime.get_move_speed_multiplier(), 1.1, "Hoarder starts at fifty inventory")
	equip(["今日大吉"])
	for stat in [&"attack", &"move", &"work"]:
		runtime.today_luck_stat = stat
		near(runtime.get_attack_stat_multiplier(), 1.4 if stat == &"attack" else 1.0, "Daily attack roll isolated")
		near(runtime.get_work_multiplier(), 1.35 if stat == &"work" else 1.0, "Daily work roll isolated")
		near(runtime.get_move_speed_multiplier(), 1.3 if stat == &"move" else 1.0, "Daily move roll isolated")
	equip(["异界来客的威压"])
	var enemy: Node2D = load("res://Scenes/Enemies/chicken_enemy.tscn").instantiate()
	main.add_child(enemy)
	stop(enemy)
	enemy.global_position = player.global_position + Vector2(70, 0)
	enemy.current_health = 5000
	runtime.rng.seed = seed_probability(.05, true)
	check(runtime.modify_attack_damage(100, enemy, false, 0) == 100000000, "Otherworld five percent instakill")
	enemy.add_to_group("bosses")
	runtime.rng.seed = seed_probability(.05, true)
	check(runtime.modify_attack_damage(100, enemy, false, 0) == 100, "Otherworld never instakills boss")
	equip(["巨型猎手"])
	check(runtime.modify_attack_damage(100, enemy, false, 0) == 125, "Giant hunter boss bonus")
	enemy.remove_from_group("bosses")
	equip(["朱雀"])
	runtime.on_skill_cast(false, false)
	check(enemy.current_health == 4400, "Phoenix damages actual nearby enemy for 600 percent attack")
	enemy.free()
	equip(["天降小费"])
	runtime.rng.seed = seed_probability(.25, true)
	var reward: Dictionary = runtime.on_order_completed({"gold_reward": 100, "xp_reward": 100, "exact_recipe": true})
	check(reward.gold_reward == 140 and reward.xp_reward == 140, "Tip improves gold and XP")
	runtime.rng.seed = seed_probability(.25, true)
	reward = runtime.on_order_completed({"gold_reward": 100, "xp_reward": 100, "quality_mismatch": true})
	check(reward.gold_reward == 100, "Wrong maturity is not perfect service")
	equip(["捡钱"])
	flow.progression_state.gold = 2000
	runtime.rng.seed = seed_probability(.05, true)
	runtime.on_dash_started()
	check(flow.progression_state.gold == 2020, "Found money one percent of team gold")
	equip(["甜品笑容"])
	var dessert: StringName = flow.progression_state.menu_non_drink_ids[0]
	for id in Items.get_all_dish_ids():
		if Items.is_dessert(id):
			dessert = id
			break
	reward = runtime.on_order_completed({"dish_item_id": dessert, "gold_reward": 0, "xp_reward": 10})
	check(reward.xp_reward == 10 + roundi(Items.get_dish_xp_reward(dessert) * .5), "Dessert adds half base XP")
	reward = runtime.on_order_completed({"dish_item_id": dessert, "gold_reward": 0, "xp_reward": 0, "rewards_disabled": true})
	check(reward.xp_reward == 0, "Summoned zero reward guests remain zero")
	equip(["火焰手"])
	var furnace := Catalog.create(&"fire_furnace")
	main.add_child(furnace)
	stop(furnace)
	flow.magic_current = 10
	Cargo.give(player, {"item_id": Items.DISH_CRISP_PLATE_ID})
	check(furnace.receive_item_from_player(player) and flow.magic_current == 9 and furnace.blessing_time == 2, "Flame hand one mana and two seconds")
	furnace._process(2)
	check(bool(furnace.stored.payload.get("flame_blessed", false)), "Flame hand produces blessed dish")
	furnace.free()
	player.clear_held_item()
	equip(["并行意识"])
	var first: Node2D = main.get_node("CuttingStation")
	var second: Node2D = main.get_node("GrindCooker")
	first.global_position = player.global_position + Vector2(150, 0)
	second.global_position = player.global_position + Vector2(0, 150)
	for cooker in [first, second]:
		cooker.has_item = true
		cooker.processing_active = true
	near(runtime.get_work_multiplier(), 1.3, "Parallel work two active stations within three cells")
	near(runtime.get_move_speed_multiplier(), 1.15, "Parallel movement bonus")
	equip(["手抖刀法"])
	runtime.rng.seed = seed_probability(.2, true)
	check(runtime.modify_tap_progress_count(1, 1) > 100, "Knife twitch completes entire cutting task")
	equip(["美食编辑之魂"])
	flow.progression_state.owned_shop_blessings.clear()
	for iteration in range(50):
		runtime.begin_day()
		var dice := 0
		for id in runtime.temporary:
			if Defs.get_definition(id).title in Eligibility.DICE: dice += 1
		check(runtime.temporary.size() == 3 and dice <= 1, "Editor random grants obey dice exclusivity")
	equip([])
	var state := State.new()
	state.reset(0)
	state.blessing_points = 1
	var choose := Selection.new()
	check(not choose.confirm_blessing(Defs.get_definition(Defs.get_id_by_title("黄龙")), state, player) and state.blessing_points == 1 and not runtime.has_title("黄龙"), "Ineligible ultimate confirmation atomically rejects")
	check(choose.confirm_blessing(Defs.get_definition(Defs.get_id_by_title("力量祝福")), state, player) and state.blessing_points == 0 and runtime.has_title("力量祝福"), "Legal blessing commits state and runtime")
	equip(["战神之腕", "完美&精准"])
	var combat: RefCounted = player.combat_controller
	combat.dash_time_remaining = 0
	combat.attack_cooldown_remaining = 0
	check(combat.begin_attack_hold(Vector2.RIGHT), "Real heavy charge starts")
	combat.tick_cooldowns(2.99)
	check(not combat.is_heavy_charge_full(), "Heavy wrist not full before three seconds")
	combat.tick_cooldowns(.01)
	check(combat.is_heavy_charge_full() and runtime.full_flash_done, "Heavy wrist full at three seconds and flashes")
	combat.tick_cooldowns(5)
	check(combat.is_attack_button_held, "Wrist remains held past ordinary overhold timeout")
	combat.cancel_attack_charge()
	equip(["气运加身"])
	flow.progression_state.ultimate_blessing_claimed = true
	var selector: Node = flow.blessing_select_controller
	selector.clear_state()
	flow.progression_state.seen_blessings.clear()
	var excluded: Array[Dictionary] = []
	for i in range(15):
		var options: Array = selector._build_available_blessing_options(excluded, false)
		check(options.all(func(data: Dictionary) -> bool: return not bool(data.ultimate)), "Actual selector excludes already-claimed ultimate")
	flow.progression_state.ultimate_blessing_claimed = false
	equip(["效率证明"])
	flow.customer_traffic.waiting_guests.assign([{"visit": 1, "remaining": 10.0, "duration": 50.0}])
	runtime.on_other_customer_completed()
	near(flow.customer_traffic.waiting_guests[0].remaining, 18, "Efficiency also restores outside queue patience")
	flow.customer_traffic.waiting_guests.clear()
	equip(["设施亲和"])
	player.combat_controller.dash_cooldown_remaining = 0
	flow.magic_current = 10
	check(player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT), "Carry blessing keeps ordinary paid dash path")
	equip(["优雅"])
	player.combat_controller.dash_time_remaining = .1
	runtime.on_dash_paid(1)
	flow.magic_current = 1
	var health: int = player.combat_controller.current_health
	check(not player.take_damage(20, Vector2.RIGHT, &"special") and player.combat_controller.current_health == health, "Elegant dash avoids actual enemy skill hit")
	check(flow.magic_current == 2 and runtime.pending_next_attack_multiplier == 2, "Actual elegant dodge refunds and primes attack")
	player.combat_controller.dash_time_remaining = 0
	equip(["青龙"])
	flow.run_context.state = Context.LevelState.NIGHT_REST
	player.combat_controller.current_health = 30
	flow.magic_current = 10
	check(player.try_spend_magic(2) and flow.magic_current == 8 and player.combat_controller.current_health == 34, "Night supply still pays mana and triggers dragon")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	equip(["熟能生巧"])
	runtime.on_work_completed(&"cut")
	var saved: Dictionary = flow.progression_state.get_snapshot()
	var restored := State.new()
	restored.apply_snapshot(saved)
	check(restored.blessing_runtime_snapshot.get("practice", 0) == 1, "Practice progression survives state snapshot")
	equip(["御风鞋"])
	var battle: Rect2 = map.get_region_bounds(&"near")
	player.global_position = battle.get_center()
	var pad: Node2D = load("res://Scripts/Hazards/WindSandPad.gd").new()
	main.add_child(pad)
	stop(pad)
	pad.global_position = player.global_position
	pad.state = pad.State.READY
	pad.state_remaining = 7
	pad.direction = Vector2.DOWN
	player.combat_controller.dash_time_remaining = 0
	pad._process(.01)
	check(not pad.is_queued_for_deletion() and player.wind_jump_remaining == 0, "Wind shoes do not trigger pad while standing")
	player.combat_controller.dash_direction = Vector2.RIGHT
	player.combat_controller.dash_time_remaining = .1
	pad._process(.01)
	check(player.wind_jump_remaining > 0 and player.wind_jump_velocity.x > 0 and absf(player.wind_jump_velocity.y) < 1, "Wind shoes launch along chosen dash direction")
	player.wind_jump_remaining = 0
	pad.free()

func _capture_ui() -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	if DisplayServer.get_name() == "headless": return
	var path := "D:/NP/NewDrunkeryRealtime/outputs/blessings"
	DirAccess.make_dir_recursive_absolute(path)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.hide_toast()
	flow._set_overlay_visible(true)
	flow._set_blessing_overlay_visible(true)
	flow._set_overlay_layout_mode(true)
	var selector: Node = flow.blessing_select_controller
	selector.blessing_options.assign([Defs.get_definition(Defs.get_id_by_title("气运加身")), Defs.get_definition(Defs.get_id_by_title("黄龙")), Defs.get_definition(Defs.get_id_by_title("美食编辑之魂"))])
	selector.enter_selection()
	selector.detailed_descriptions = true
	selector.refresh_cards()
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path.path_join("ultimate_cards.png"))
	var panels: Array = selector.blessing_card_panels
	for panel: Control in panels:
		if not panel.visible: continue
		var content: Control = panel.get_child(0)
		check(panel.get_global_rect().encloses(content.get_global_rect()), "Ultimate text content fits card")
	flow._set_overlay_visible(false)
	equip(["加注骰"])
	player.lucky_dice_hud.clear()
	player.lucky_dice._apply_face({"gold_reward": 100}, 3)
	player.lucky_dice_hud._process(.63)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path.path_join("raised_die.png"))
