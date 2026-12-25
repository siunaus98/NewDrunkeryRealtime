extends "res://tools/validate_conveyor_auto_feed.gd"

const Penalties = preload("res://Scripts/Progression/RunPenaltyDefs.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
var flow: Node

func apply_penalties(entries: Array) -> void:
	var saved: Dictionary = flow.progression_state.modifiers.snapshot()
	saved.global_history = []
	saved.selected_day = {}
	saved.selected_day_index = -1
	for entry: Dictionary in entries:
		saved.global_history.append({"day_index": 1, "buff": {"key": &"gold", "multiplier": 1.0, "tier": 1, "title": "fixture", "description": "fixture"}, "debuff": entry})
	flow.progression_state.modifiers.restore(saved)
	flow.progression_state.events.permanent_penalties.clear()

func fixture(id: StringName) -> Node2D:
	var node := Catalog.create(id)
	main.add_child(node)
	node.global_position = CENTRE + Vector2(700, -400)
	stop(node)
	return node

func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.magic_current = 10
	flow.magic_max = 10
	player.clear_held_item()
	var base_move: float = player.get_current_move_speed()
	var base_work: float = player.get_work_progress_multiplier()
	var base_cook: float = player.get_station_cook_progress_multiplier(&"cut")
	var base_regen: float = flow.get_effective_magic_regen_interval()
	apply_penalties([Penalties.effect(&"move", 2, true), Penalties.effect(&"move", 2, true)])
	flow.progression_state.events.permanent_penalties.append(Penalties.effect(&"move", 2, true))
	check(is_equal_approx(player.get_current_move_speed(), base_move * 0.512), "Independent movement costs multiply remaining speed")
	check(is_equal_approx(player.get_work_progress_multiplier(), base_work), "Movement costs do not reduce work efficiency")
	apply_penalties([Penalties.effect(&"magic_regen", 2, true)])
	check(is_equal_approx(flow.get_effective_magic_regen_interval(), base_regen / 0.7), "Magic penalty slows natural regeneration rate, not its amount")
	flow.magic_current = 2
	player.add_magic(2)
	check(flow.magic_current == 4, "Direct skill and blessing magic grants remain intact")
	apply_penalties([Penalties.effect(&"cooking", 2, true)])
	check(is_equal_approx(player.get_station_cook_progress_multiplier(&"cut"), base_cook * 0.6), "Cooking penalty applies to the actual station work multiplier")
	check(is_equal_approx(player.get_work_progress_multiplier(), base_work), "Cooking penalty leaves gathering, serving and other manual work untouched")
	var oven: Node = main.get_node("BakeCooker")
	oven.reset_state()
	player.pick_up_item(Items.MEAT_RED_ID, Items.get_item_texture(Items.MEAT_RED_ID))
	check(oven.receive_item_from_player(player), "Real oven receives a raw ingredient")
	oven._advance_processing(0.1, null)
	var slow_progress: float = oven.process_progress
	oven.process_progress = 0
	apply_penalties([])
	oven._advance_processing(0.1, null)
	check(is_equal_approx(slow_progress, oven.process_progress * 0.6), "Automatic roasting also receives the cooking penalty exactly once")
	apply_penalties([Penalties.effect(&"facility", 2, true)])
	var furnace := fixture(&"fire_furnace")
	furnace.stored = {"item_id": Items.DISH_CRISP_PLATE_ID, "payload": {}}
	furnace.blessing_time = 6
	furnace._process(1)
	check(is_equal_approx(furnace.blessing_time, 5.2), "Furnace blessing time advances at reduced facility efficiency")
	var culture := fixture(&"culture")
	culture.seed = Items.VEG_LEAF_ID
	culture._process(1)
	check(is_equal_approx(culture.growth, 0.8), "Culture production uses reduced facility rate")
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	barrel.reset_state()
	player.clear_held_item()
	var raw: StringName = Items.VEG_LEAF_ID
	barrel.show()
	player.pick_up_item(raw, Items.get_item_texture(raw))
	check(barrel.receive_item_from_player(player), "Real barrel receives its brewing raw material")
	barrel._advance_fill(0.1)
	var slow_fill: float = barrel.fill_progress
	barrel.fill_progress = 0
	apply_penalties([])
	barrel._advance_fill(0.1)
	check(is_equal_approx(slow_fill, barrel.fill_progress * 0.8) and slow_fill > 0, "Barrel brewing uses reduced facility rate")
	player.clear_held_item()
	var forage: Node = load("res://Scenes/Forage/forage_point.tscn").instantiate() if ResourceLoader.exists("res://Scenes/Forage/forage_point.tscn") else null
	if forage == null:
		for node: Node in get_nodes_in_group("forage_points"):
			forage = node
			break
	check(forage != null, "A real gathering fixture is available")
	if forage != null:
		if not forage.is_inside_tree(): main.add_child(forage)
		player.global_position = forage.global_position
		forage._start_search(player)
		forage.search_duration = 20
		apply_penalties([Penalties.effect(&"forage", 2, true)])
		forage.process_hold_interaction(player, 0.1)
		check(is_equal_approx(forage.search_progress, base_work * 0.07), "Real gathering progress slows by thirty percent without reducing yield")
		forage._cancel_search()
	apply_penalties([Penalties.effect(&"facility", 2, true)])
	var portal := fixture(&"portal")
	var partner := fixture(&"portal")
	portal.partner = partner
	partner.partner = portal
	portal.transit = {"item_id": Items.VEG_LEAF_ID, "payload": {}}
	portal.travel_time = 10
	portal.remaining = 10
	portal._process(1)
	check(is_equal_approx(portal.remaining, 9.2), "Portal transport speed uses the facility penalty")
	var conveyor := belt(CENTRE)
	var cargo := loose(CENTRE, Items.VEG_LEAF_ID)
	var slow_motion: Vector2 = Transport.velocity_for(cargo, CENTRE, 0.01, {}, true)
	apply_penalties([])
	var ordinary_motion: Vector2 = Transport.velocity_for(cargo, CENTRE, 0.01, {}, true)
	check(ordinary_motion.length() > 0 and slow_motion.is_equal_approx(ordinary_motion * 0.8), "Conveyor transport speed receives facility penalty once")
	apply_penalties([Penalties.effect(&"facility", 2, true)])
	var manager: Node = main.get_node("OrderManager")
	manager.clear_orders()
	manager.add_orders([Groups._order("penalty-water", 1, Items.DISH_CRISP_PLATE_ID, 0)])
	manager.take_order_at_slot(1)
	manager.customers["slot:1"].patience_duration = 100.0
	manager.customers["slot:1"].time_remaining = 20.0
	var water := fixture(&"water_dispenser")
	water.global_position = main.get_node("ServingCounter").get_slot_world_position(0)
	player.clear_held_item()
	flow.magic_current = flow.magic_max
	check(water.take_item_to_player(player), "Real water dispenser still launches its targeted cup")
	water._process(1)
	check(is_equal_approx(manager.customers["slot:1"].time_remaining, 52.0), "Water restores forty percent of lost patience after twenty percent facility penalty")
	var spring := fixture(&"healing_spring")
	player.combat_controller.current_health = 10
	flow.magic_current = flow.magic_max
	check(spring.take_item_to_player(player), "Healing spring remains usable")
	check(player.combat_controller.current_health == 10 + roundi(player.get_current_max_health() * 0.4), "Healing spring recovery amount receives the facility penalty")
	apply_penalties([Penalties.effect(&"patience_decay", 2, true)])
	manager.customers["slot:1"].time_remaining = 80.0
	manager._process(1)
	check(is_equal_approx(manager.customers["slot:1"].patience_duration, 100.0) and is_equal_approx(manager.customers["slot:1"].time_remaining, 78.8), "Patience cost increases drain rate without shrinking the maximum")
	apply_penalties([Penalties.effect(&"reputation", 2, true)])
	flow.run_context.reputation = 100
	flow._on_special_guest_penalty_tick(10)
	check(flow.run_context.reputation == 85, "Reputation loss multiplier applies to the shared run balance")
	apply_penalties([])
	player.combat_controller.dash_cooldown_remaining = 0
	player.combat_controller.dash_time_remaining = 0
	flow.magic_current = flow.magic_max
	player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT)
	var normal_dash: float = player.combat_controller.dash_time_remaining
	apply_penalties([Penalties.effect(&"dash_distance", 2, true)])
	player.combat_controller.dash_cooldown_remaining = 0
	player.combat_controller.dash_time_remaining = 0
	player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT)
	check(normal_dash > 0 and is_equal_approx(player.combat_controller.dash_time_remaining, normal_dash * 0.7), "Base dash distance shortens without weakening character skill dashes")
	main.queue_free()
	await process_frame
	print("PENALTY RUNTIME: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
