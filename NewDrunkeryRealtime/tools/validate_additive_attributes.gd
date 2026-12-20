extends "res://tools/validate_conveyor_auto_feed.gd"

const Forge := preload("res://Scripts/Progression/AttributeForgeDefs.gd")
const Blessings := preload("res://Scripts/Progression/BlessingDefs.gd")

func near(value: float, expected: float, message: String) -> void:
	check(absf(value - expected) < 0.001, "%s: got %.4f expected %.4f" % [message, value, expected])

func own(titles: Array[String]) -> void:
	var ids: Array[StringName] = []
	for title in titles: ids.append(Blessings.get_id_by_title(title))
	player.set_owned_blessings_for_run(ids)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	player.position = CENTRE
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	var combat: RefCounted = player.combat_controller
	var skills: RefCounted = player.skill_controller
	var blessing: RefCounted = player.blessing_controller
	own(["长跑选手", "欢迎光临！", "迅捷祝福"])
	blessing.continuous_move_time = 3.0
	skills.small.buff_remaining = 4.0
	skills.small.speed_bonus = 0.6
	near(player.get_current_move_speed(), player.move_speed * 2.2 * 1.2, "Skill and two ordinary blessings add; swift multiplies total")
	player.apply_forged_attribute({"attribute_id": &"move_speed", "fixed": 0.1})
	player.apply_forged_attribute({"attribute_id": &"move_speed", "total_move_speed": 0.12})
	near(player.get_current_move_speed(), player.move_speed * 2.3 * 1.32, "Ordinary forge and total forge enter separate shared layers")
	combat.add_shop_move_speed_bonus(1.1)
	combat.add_shop_move_speed_bonus(1.1)
	near(player.get_current_move_speed(), player.move_speed * 2.5 * 1.32, "Repeated shop move upgrades add, not compound")
	var unpenalized: float = player.get_current_move_speed()
	combat.is_heavy_charging = true
	combat.is_attack_button_held = true
	combat.attack_hold_time = 10.0
	near(player.get_current_move_speed(), unpenalized * combat.heavy_charge_move_slow_max, "Charge penalty stays an independent multiplier")
	combat.is_heavy_charging = false
	combat.is_attack_button_held = false
	var carry: Node2D = preload("res://Scripts/Facilities/FacilityCatalog.gd").create(&"stack_table")
	carry.position = CENTRE + Vector2(256, 0)
	main.add_child(carry)
	stop(carry)
	check(player.facility_carry_controller.pick_up(carry), "Carry fixture uses production facility pickup")
	near(player.get_current_move_speed(), unpenalized * player.carried_facility_move_speed_multiplier, "Carry penalty multiplies the completed speed stat")
	player.facility_carry_controller.cancel_carry()
	carry.free()
	own(["力量祝福", "今日大吉", "厚积薄发"])
	blessing.today_luck_stat = &"attack"
	blessing.timers["full_magic"] = 3.0
	combat.add_shop_attack_damage_bonus(1.1)
	combat.add_shop_attack_damage_bonus(1.1)
	player.apply_forged_attribute({"attribute_id": &"attack_damage", "fixed": 20.0, "total_attack": 0.15})
	check(combat.get_current_attack_damage() == 304, "Attack fixed bonus precedes summed ordinary bonuses and total attack (120 * 2.2 * 1.15)")
	player.apply_forged_attribute({"attribute_id": &"work_efficiency", "fixed": 20.0})
	player.apply_forged_attribute({"attribute_id": &"work_efficiency", "fixed": 20.0, "total_work": 0.35})
	own(["牛马赐福"])
	skills.big.remaining = 10.0
	near(player.get_work_progress_multiplier(), 2.65 * 1.35, "Forge, big skill and blessing work bonuses add before total work")
	near(player.get_work_progress_multiplier(&"cut", [1.3, 2.0]), 3.95 * 1.35, "Lamp and station boost join the same ordinary work layer")
	# Actual cutting progress, not just the displayed work multiplier.
	var cutter: Node = main.get_node("CuttingStation")
	player.clear_held_item()
	cutter.has_item = true
	cutter.item_id = Items.RICE_ID
	cutter.item_process_state = Items.PROCESS_STATE_NONE
	cutter.process_progress = 0.0
	cutter.processing_speed_multiplier = 1.3
	var required: float = cutter._get_required_process_progress()
	cutter._advance_processing(0.01, player, true)
	near(cutter.process_progress, required / cutter.required_interact_presses * (2.95 * 1.35), "Live cutting advancement uses additive player and equipment bonuses")
	var boost_script = preload("res://Scripts/Player/UltimateFacilityBoost.gd")
	var roast: Node = main.get_node("BakeCooker")
	roast.has_item = true
	roast.item_id = Items.RICE_ID
	roast.item_process_state = Items.PROCESS_STATE_NONE
	roast.process_progress = 0.0
	roast.processing_speed_multiplier = 1.3
	flow.progression_state.events.roast_speed = 1.4
	boost_script.attach(roast, player, 2.0, 10.0)
	roast._advance_processing(0.01, null)
	near(roast.process_progress, roast._get_required_process_progress() * 0.01 / roast.auto_process_duration * 2.7, "Automatic roast adds event/equipment/boost without manual player work bonuses")
	var barrel: Node = get_first_node_in_group("drink_barrels")
	barrel.current_drink_item_id = Items.DRINK_GOLD_ALE_ID
	barrel.queued_fill_count = 1
	barrel.fill_progress = 0.0
	boost_script.attach(barrel, player, 2.0, 10.0)
	barrel._advance_fill(0.1)
	near(barrel.fill_progress, 0.2, "Automatic brewing retains station boost without inheriting manual work attributes")
	var sink: Node = get_first_node_in_group("plate_sinks")
	sink.dirty_plates = 1
	sink.wash_progress = 0.0
	player.position = sink.to_global(sink.WASH_OFFSET)
	flow.progression_state.events.wash_speed = 1.25
	boost_script.attach(sink, player, 2.0, 10.0)
	sink.process_hold_interaction(player, 0.01)
	near(sink.wash_progress, 0.01 * 3.9 * 1.35, "Actual washing flattens player, event and facility bonuses before total work")
	player.position = CENTRE
	flow.progression_state.events.roast_speed = 1.0
	flow.progression_state.events.wash_speed = 1.0
	player.apply_forged_attribute({"attribute_id": &"skill_power", "fixed": 20.0, "total_skill_power": 0.2})
	player.apply_forged_attribute({"attribute_id": &"skill_power", "fixed": 20.0, "total_skill_power": 0.2})
	check(not skills.get_property_list().any(func(property: Dictionary) -> bool: return StringName(property.name) == &"skill_power_multiplier"), "Removed legacy skill power cannot affect skills")
	own(["守护祝福"])
	player.apply_forged_attribute({"attribute_id": &"max_health", "fixed": 20.0, "total_health": 0.15})
	check(player.get_current_max_health() == 174, "Guardian and forged total health add: 120 * 1.45")
	combat.set_event_max_health_penalty(20)
	check(player.get_current_max_health() == 145, "Fixed health penalties are applied before percentage layers")
	combat.set_event_max_health_penalty(0)
	player.apply_forged_attribute({"attribute_id": &"armor", "final_damage_reduction": 0.2})
	player.apply_forged_attribute({"attribute_id": &"armor", "final_damage_reduction": 0.2})
	near(combat.total_damage_reduction, 0.36, "Damage reductions multiply remaining damage")
	combat.current_health = player.get_current_max_health()
	var hp: int = combat.current_health
	combat.take_damage(100)
	check(hp - combat.current_health == 64, "Live damage applies two twenty-percent reductions as 0.8 * 0.8")
	own(["战神之瞩"])
	preload("res://Scripts/Facilities/FacilityControlEffect.gd").attach(player, 0.0, 3.0, 1.0, 0.0, false, 2.0)
	combat.current_health = player.get_current_max_health()
	hp = combat.current_health
	combat.take_damage(10)
	check(hp - combat.current_health == 14, "Player vulnerability adds net and blessing before multiplicative reduction")
	player.get_node("FacilityControlEffect").queue_free()
	flow.progression_state.add_forged_attribute({"attribute_id": &"armor", "final_damage_reduction": 0.2})
	flow.progression_state.add_forged_attribute({"attribute_id": &"armor", "final_damage_reduction": 0.2})
	near(flow.progression_state.get_forged_attribute(&"armor").final_damage_reduction, 0.36, "Saved/UI reduction agrees with live combat")
	check(not Forge.SILVER_VALUES.has(&"cooldown_haste") and not Forge.GOLD_VALUES.has(&"cooldown_haste"), "Silver/gold pool has no cooldown haste")
	check(not Forge.DIAMOND_OPTIONS.any(func(data: Dictionary) -> bool: return data.attribute_id == &"cooldown_haste"), "Diamond pool has no cooldown haste")
	var cooldown: float = skills.small.definition.cooldown
	player.apply_forged_attribute({"attribute_id": &"cooldown_haste", "fixed": 100.0, "skill_cooldown_multiplier": 0.1})
	near(skills.small.definition.cooldown, cooldown, "Legacy haste entry cannot alter skill cooldown")
	flow.progression_state.add_forged_attribute({"attribute_id": &"cooldown_haste", "fixed": 100.0})
	check(not flow.progression_state.forged_attributes.has(&"cooldown_haste"), "Removed attribute cannot be added to run state")
	var shop: Node = flow.night_shop_controller
	for tier: StringName in [Forge.SILVER, Forge.GOLD, Forge.DIAMOND]:
		for option: Dictionary in shop._build_forge_options(tier):
			check(option.attribute_id != &"cooldown_haste", "Actual shop forge generator excludes removed haste")
	var modifiers: RefCounted = flow.progression_state.modifiers
	modifiers.global_history.assign([{"buff": {"key": &"move", "multiplier": 1.2}, "debuff": {"key": &"work", "multiplier": 0.9}}, {"buff": {"key": &"move", "multiplier": 1.3}, "debuff": {"key": &"work", "multiplier": 0.9}}])
	modifiers._rebuild_multipliers()
	near(modifiers.multiplier(&"move", 0, false), 1.5, "Repeated nightly percentage move rewards add")
	near(modifiers.multiplier(&"work", 0, false), 0.8, "Ordinary work debuffs subtract in the same layer")
	var events: RefCounted = flow.progression_state.events
	events.apply_multiplier(&"move", 1.2)
	events.apply_multiplier(&"move", 1.3)
	near(flow.get_run_modifier_multiplier(&"move"), 2.0, "Events and nightly choices combine additively across systems")
	flow.magic_regen_interval = 8.0
	flow.add_magic_regen_multiplier(1.12)
	flow.add_magic_regen_multiplier(1.12)
	near(flow.magic_regen_interval, 8.0 / 1.24, "Mana regeneration bonuses add")
	var before_upgrade: float = flow.kitchen_processing_speed_multiplier
	flow.purchase_kitchen_upgrade({"upgrade_id": &"station_speed"})
	flow.purchase_kitchen_upgrade({"upgrade_id": &"station_speed"})
	near(flow.kitchen_processing_speed_multiplier, before_upgrade + 0.30, "Repeated station purchases add fifteen points each")
	check(shop._format_kitchen_upgrade_state(&"station_speed", 3).contains("45%"), "Shop description matches three additive equipment purchases")
	check(shop._format_kitchen_upgrade_state(&"magic_regen", 3).contains("36%"), "Shop description matches three additive regeneration purchases")
	var target := Node2D.new()
	main.add_child(target)
	preload("res://Scripts/Facilities/FacilityControlEffect.gd").attach(target, 0.0, 3.0, 1.0, 0.0, false, 2.0)
	preload("res://Scripts/Progression/BlessingExposure.gd").apply(target)
	check(preload("res://Scripts/Facilities/FacilityControlEffect.gd").damage(target, 100) == 250, "Net and exposure add to the same increased-damage-taken layer")
	main.queue_free()
	await process_frame
	print("ADDITIVE ATTRIBUTES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
