extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var flow: Node
var actor: Node
var assembly: Node
var sink: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func key_l() -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_L
	event.pressed = true
	return event

func trade(id: StringName, day: int) -> void:
	var events: Node = flow.night_event_controller
	flow.progression_state.day_index = day
	flow.progression_state.events.night_index = day
	flow.progression_state.events.event_id = &"porcelain"
	flow.progression_state.events.resolved = false
	flow.progression_state.modifiers.resolved_global_day = day
	flow._enter_night_rest()
	events.spawned_night = -1
	events.refresh_night()
	events.open_dialogue(&"porcelain")
	for index in range(events.options.size()):
		if events.options[index].id == id:
			events._on_choice_selected(index)
			events.close_dialogue()
			return
	check(false, "Missing porcelain trade")

func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await physics_frame
	stop_ticks(main)
	paused = false
	flow = main.get_node("LevelFlowController")
	actor = main.get_node("Player")
	assembly = main.get_node("AssemblyStation")
	sink = main.get_node("PlateSink")
	check(assembly.clean_plates == 3 and sink.clean_plates == 0, "Fresh run starts with exactly three plates")
	var table: Node2D = main.get_node("TestTable")
	for data: Dictionary in [{"id": Items.DRINK_OASIS_WINE_ID, "state": &""}, {"id": Items.VEG_LEAF_ID, "state": Items.PROCESS_STATE_CUT}, {"id": Items.PLATE_ID, "state": &""}]:
		actor.pick_up_item(data.id, Items.get_item_texture(data.id), data.state, "held", {"test": 7})
		actor.interaction_controller._set_current_interaction_target(table)
		actor._handle_interact()
		check(not actor.is_carrying_facility() and actor.get_held_item_id() == data.id, "K preserves held item instead of carrying a facility")
		check(not actor.facility_carry_controller.pick_up(table), "Carry commit rejects occupied hands")
		actor.facility_carry_controller.cancel_carry()
		check(actor.get_held_item_payload().get("test") == 7, "Rejected carry preserves item payload")
		actor.clear_held_item()
	check(actor.facility_carry_controller.pick_up(table), "Empty hands can still carry a table")
	check(not actor.can_pick_up_item(Items.DRINK_OASIS_WINE_ID) and not actor.pick_up_item(Items.DRINK_OASIS_WINE_ID, Items.get_item_texture(Items.DRINK_OASIS_WINE_ID)), "Facility carry reserves hands against item pickup")
	actor.clear_held_item()
	actor.facility_carry_controller.cancel_carry()
	var barrels: Array[Node] = get_nodes_in_group("drink_barrels")
	check(barrels.size() == 4, "The restaurant starts with four drink barrels")
	var barrel_positions: Array[Vector2] = []
	var kitchen: Rect2 = main.get_node("PrototypeMap").get_kitchen_zone_bounds()
	for barrel: Node2D in barrels:
		barrel_positions.append(barrel.global_position)
		check(barrel.validate_placement(barrel.global_position), "Starting barrel stands on valid kitchen floor")
		check(not barrel.validate_placement(kitchen.position + Vector2(384, 0)), "Barrels reject the kitchen boundary wall")
		check(not barrel.validate_placement(Vector2(2560, 576)), "Barrels reject their former outdoor mount")
		check(barrel.is_in_group("movable_facilities") and barrel.can_be_moved_by_player(actor), "Single-cell barrel can be moved")
		check(actor.facility_carry_controller.pick_up(barrel), "Empty-handed player can carry a barrel")
		check(actor.facility_carry_controller.get_sprite_previews().any(func(entry: Dictionary) -> bool: return entry.texture == barrel.get_node("BodySprite").texture), "Carry preview includes the upright barrel artwork")
		actor.facility_carry_controller.cancel_carry()
	barrel_positions.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for index in range(barrel_positions.size()):
		check(barrel_positions[index] == Vector2(1344 + index * 128, 1216), "Four initial barrels form an adjacent grid-aligned upper-left row")
	var brewing_barrel: Node2D = barrels[0]
	actor.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	check(brewing_barrel.receive_item_from_player(actor) and not actor.is_holding_item(), "Floor barrel consumes raw wine ingredients")
	brewing_barrel._advance_fill(brewing_barrel.fill_duration)
	check(brewing_barrel.serving_count == 2, "Floor barrel still brews two servings")
	check(brewing_barrel.take_item_to_player(actor) and actor.get_held_item_id() == Items.DRINK_OASIS_WINE_ID, "Finished wine remains retrievable")
	actor.clear_held_item()
	check(brewing_barrel.take_item_to_player(actor) and brewing_barrel.serving_count == 0, "Both servings can be collected without loss")
	actor.clear_held_item()
	flow.progression_state.add_gold(1000)
	trade(&"sell", 1)
	check(assembly.clean_plates + sink.clean_plates == 2, "Selling one starting plate leaves two, not one")
	for index in range(3): flow.night_event_controller.refresh_night()
	check(assembly.clean_plates + sink.clean_plates == 2, "Reopening event cannot remove another plate")
	assembly.reset_state()
	sink.reset_state()
	check(assembly.clean_plates + sink.clean_plates == 2, "Reset applies sold plate capacity once")
	check(not flow.night_event_controller._can_choose(&"sell"), "Cannot sell below two plates")
	trade(&"buy", 2)
	check(assembly.clean_plates == 3 and sink.clean_plates == 0, "Buying back one plate restores three at assembly")
	trade(&"buy", 3)
	check(assembly.clean_plates == 4 and sink.clean_plates == 0, "Buying an extra plate adds exactly one")
	sink.reset_state()
	assembly.reset_state()
	check(assembly.clean_plates == 4 and sink.clean_plates == 0, "Reset does not duplicate purchased plates")
	var saved: Dictionary = flow.progression_state.get_snapshot()
	flow.progression_state.apply_snapshot(saved)
	sink.event_plate_bonus = 0
	assembly.reset_state()
	sink.reset_state()
	flow.night_event_controller.refresh_night()
	check(assembly.clean_plates == 4 and sink.clean_plates == 0, "Restoring event allocation cannot add purchased plates twice")
	# Leave cached goddess choices alive, then exercise unrelated overlays.
	flow.progression_state.add_blessing_points(1)
	flow._enter_blessing_select()
	check(flow.blessing_select_controller.refresh_selected(), "Goddess blessing refresh still works")
	flow._close_blessing_select()
	flow.progression_state.pending_small_skill_upgrade = true
	flow._enter_skill_upgrade_select(&"small")
	check(flow.skill_upgrade_select_controller.refresh_selected(), "Goddess skill refresh still works")
	flow._close_blessing_select()
	var before: Dictionary = flow.progression_state.get_snapshot()
	for state: int in [Context.LevelState.NIGHT_SHOP, Context.LevelState.NIGHT_EVENT, Context.LevelState.GLOBAL_MODIFIER_SELECT, Context.LevelState.MENU_DISH_SELECT]:
		flow.run_context.state = state
		check(Adapter.decode(key_l(), state) != Adapter.Action.REFRESH, "Only goddess selection decodes L as refresh")
		flow._handle_flow_input_action(Adapter.Action.REFRESH)
		check(not flow.blessing_select_controller.refresh_selected(), "Hidden blessing selector cannot spend refreshes")
		check(not flow.skill_upgrade_select_controller.refresh_selected(), "Hidden skill selector cannot spend refreshes")
	check(flow.progression_state.blessing_refreshes == before.blessing_refreshes and flow.progression_state.skill_refreshes == before.skill_refreshes and flow.progression_state.menu_refreshes == before.menu_refreshes, "Unrelated overlays preserve every refresh budget")
	flow.progression_state.create_next_non_drink_offer()
	check(not flow.progression_state.refresh_menu_offer(), "Recipe offers cannot be refreshed")
	# Actual gameplay input: J returns a plate to the rack and K arrives in
	# the same frame. The now-empty hands must not immediately lift the sink.
	flow.run_context.state = Context.LevelState.NIGHT_REST
	paused = false
	actor.global_position = sink.rack.global_position + Vector2(0, 100) - actor.interaction_origin_offset
	actor.aim_direction = Vector2.UP
	actor.movement_input_direction = Vector2.ZERO
	actor.window_input_focused = true
	actor.interaction_input_suppressed_frame = -1
	actor.input_gate.blocked_actions.clear()
	actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	actor._process(0.0)
	check(actor.interaction_controller.get_current_interaction_target() == sink.rack, "Actual input focuses clean plate rack")
	var rack_before: int = sink.clean_plates
	flow.input_release_guard_active = false
	actor.set_process(true)
	for action: StringName in [&"pickup_drop", &"interact"]:
		var event: InputEvent = InputMap.action_get_events(action)[0].duplicate()
		event.pressed = true
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
	await process_frame
	actor.set_process(false)
	check(sink.clean_plates == rack_before + 1 and not actor.is_holding_item(), "J still returns plate on simultaneous J/K")
	check(not actor.is_carrying_facility(), "Simultaneous J/K cannot drop item then lift sink in one frame")
	for action: StringName in [&"pickup_drop", &"interact"]:
		var event: InputEvent = InputMap.action_get_events(action)[0].duplicate()
		event.pressed = false
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	actor.facility_carry_controller.cancel_carry()
	var barrel: Node = get_nodes_in_group("drink_barrels")[0]
	barrel.current_drink_item_id = Items.DRINK_OASIS_WINE_ID
	barrel.serving_count = 1
	check(barrel.take_item_to_player(actor) and actor.get_held_item_id() == Items.DRINK_OASIS_WINE_ID, "Fixed barrel still supplies wine normally")
	check(not barrel.get_interaction_button_prompt(actor).contains("搬"), "Fixed barrel never advertises carry")
	paused = false
	main.queue_free()
	await process_frame
	print("PLAYTEST BUGFIXES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
