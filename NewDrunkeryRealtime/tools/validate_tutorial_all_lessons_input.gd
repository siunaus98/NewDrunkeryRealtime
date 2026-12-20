extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
var main: Node
var tutorial: Node
var actor: Node
var flow: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error(text)

func settle(frames: int = 4) -> void:
	for _i in range(frames):
		await process_frame
		await physics_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func tap(action: StringName, frames: int = 3) -> void:
	for action_name: StringName in InputMap.get_actions(): Input.action_release(action_name)
	actor.input_gate.blocked_actions.clear()
	actor.interaction_input_suppressed_frame = -999
	actor.window_input_focused = true
	actor.set_process(true)
	var ui_event := InputEventAction.new()
	ui_event.action = action
	ui_event.pressed = true
	Input.parse_input_event(ui_event)
	Input.flush_buffered_events()
	Input.action_press(action)
	await settle(frames)
	Input.action_release(action)
	ui_event = InputEventAction.new()
	ui_event.action = action
	Input.parse_input_event(ui_event)
	Input.flush_buffered_events()
	await settle(3)
	actor.set_process(false)
	tutorial.set_process(false)
	tutorial._update_objectives()

func hold(action: StringName, frames: int) -> void:
	for action_name: StringName in InputMap.get_actions(): Input.action_release(action_name)
	actor.input_gate.blocked_actions.clear()
	actor.interaction_input_suppressed_frame = -999
	actor.window_input_focused = true
	actor.set_process(true)
	Input.action_press(action)
	await settle(frames)
	Input.action_release(action)
	await settle(3)
	actor.set_process(false)
	tutorial.set_process(false)
	tutorial._update_objectives()

func face(node: Node2D, side := Vector2.DOWN) -> void:
	var size := Vector2(Geometry.footprint(node)) * 128.0
	actor.global_position = node.global_position + side * (size * .5 + Vector2.ONE * 24.0) - actor.get_node("CollisionShape2D").position
	actor.aim_direction = (node.global_position - actor.get_interaction_origin_world()).normalized()
	actor.window_input_focused = true
	actor.set_process(true)
	await settle(3)
	actor.set_process(false)

func reset_lesson(index: int) -> void:
	tutorial.step = index
	tutorial._reset_practice()
	await settle(8)
	stop_ticks(main)
	actor.window_input_focused = true
	actor.input_gate.blocked_actions.clear()
	actor.interaction_input_suppressed_frame = -999

func take_from(node: Node2D, side := Vector2.DOWN) -> bool:
	await face(node, side)
	await tap(&"pickup_drop")
	return actor.is_holding_item()

func put_into(node: Node2D, side := Vector2.DOWN) -> bool:
	await face(node, side)
	await tap(&"pickup_drop")
	return not actor.is_holding_item()

func cut_one(cabinet: Node, cooker: Node, id: StringName) -> bool:
	if not await take_from(cabinet): return false
	if not await put_into(cooker): return false
	for _i in range(24):
		if not cooker.processing_active: break
		await face(cooker)
		await tap(&"interact", 1)
	return await take_from(cooker)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 0})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle(8)
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	# Lesson 1: real ingredient pickup, cutting, and two-ingredient assembly.
	var cabinet: Node = main.get_node("StorageCabinetCrispSprout")
	var cooker: Node = main.get_node("CuttingStation")
	var assembly: Node = main.get_node("AssemblyStation")
	for _i in range(2):
		check(await cut_one(cabinet, cooker, Items.VEG_LEAF_ID), "L1 J/K cuts a sprout")
		check(await put_into(assembly), "L1 J places cut sprout in assembly")
	await face(assembly); await tap(&"interact")
	tutorial._update_objectives()
	check(tutorial._dish_ready(), "L1 K assembles the dish")
	check(tutorial.ready_to_advance, "L1 can finish")
	# Lesson 2: actual order, plating, serving, and washing.
	await reset_lesson(1)
	var counter: Node = main.get_node("TestServingCounter")
	var sink: Node = main.get_node("PlateSink")
	assembly = main.get_node("AssemblyStation")
	tutorial._next_info_page(); tutorial._next_info_page()
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await hold(&"interact", 90)
	check(not flow.order_manager.get_active_orders().is_empty(), "L2 K accepts order")
	check(await take_from(assembly), "L2 J takes prepared dish and plate")
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await tap(&"pickup_drop")
	check(actor.get_held_item_id() == Items.DIRTY_PLATE_ID, "L2 J serves and returns dirty plate")
	actor.global_position = sink.to_global(sink.WASH_OFFSET) + Vector2(0, 90); actor.aim_direction = Vector2.UP
	await tap(&"pickup_drop")
	check(sink.dirty_plates > 0 and not actor.is_holding_item(), "L2 J puts dirty plate in basin")
	actor.global_position = sink.to_global(sink.WASH_OFFSET) + Vector2(0, 40)
	actor.aim_direction = Vector2.UP
	actor.interaction_controller._set_current_interaction_target(sink)
	# J placing a dirty plate arms a release guard in the real controller;
	# release it through one neutral player frame before holding J to wash.
	sink.set("last_wash_frame", -1)
	actor.interaction_controller.pickup_hold_requires_release = false
	actor.set_process(true)
	await settle(2)
	actor.set_process(false)
	check(sink._can_wash(actor), "L2 player is in valid wash range")
	await hold(&"pickup_drop", 360)
	check(sink.clean_plates > 0, "L2 holds J to wash plate")
	check(not tutorial.ready_to_advance, "L2 washing alone is not enough")
	check(await take_from(sink.rack), "L2 J collects the clean plate")
	# Deliberately put the clean plate on a spare table. This must not pass.
	var spare: Node = load("res://Scenes/Restaurant/prep_table.tscn").instantiate()
	spare.position = Vector2(960, 832)
	main.add_child(spare)
	Geometry.refresh_footprint(spare)
	check(await put_into(spare), "L2 J can temporarily set clean plate on a table")
	check(not tutorial.ready_to_advance and tutorial.highlight_nodes.has(spare), "L2 plate on a table cannot complete the lesson and guide follows it")
	check(await take_from(spare), "L2 J retrieves the misplaced clean plate")
	check(await put_into(assembly), "L2 J stores clean plate in assembly")
	check(tutorial.ready_to_advance, "L2 can finish")
	spare.free()
	# Lesson 3: real roast and grind work.
	await reset_lesson(2)
	var bake: Node = main.get_node("BakeCooker")
	var grind: Node = main.get_node("GrindCooker")
	var wheat: Node = main.get_node("StorageCabinetGoldenWheat")
	var berry: Node = main.get_node("StorageCabinetSunnyBerry")
	var prep: Node = main.get_node("TutorialPrepTableA")
	actor.clear_held_item()
	await face(prep); await tap(&"interact")
	check(actor.is_carrying_facility(), "L3 K lifts the preparation table")
	await tap(&"interact")
	check(await take_from(wheat) and await put_into(bake), "L3 J moves food to roast station")
	for _i in range(300):
		if bake.item_process_state == Items.PROCESS_STATE_ROAST_WELL: break
		bake._advance_processing(.1, actor)
	check(await take_from(bake), "L3 J retrieves roast at a maturity stage")
	check(await put_into(prep), "L3 J stores roast on the preparation table")
	check(await take_from(berry) and await put_into(grind), "L3 J moves food to grind station")
	await face(grind); await hold(&"interact", 300)
	check(await take_from(grind), "L3 J retrieves seasoning result")
	check(await put_into(main.get_node("TutorialPrepTableB")), "L3 J stores seasoning on other table")
	check(tutorial.ready_to_advance, "L3 can finish")
	# Lesson 4: actual barrel controls and recipe book interaction.
	await reset_lesson(3)
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	cabinet = main.get_node("StorageCabinetCrispSprout")
	counter = main.get_node("TestServingCounter")
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await hold(&"interact", 90)
	check(await take_from(cabinet) and await put_into(barrel), "L4 J feeds the barrel")
	barrel._advance_fill(barrel.fill_duration + .1)
	check(await take_from(barrel), "L4 J retrieves the drink")
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await tap(&"pickup_drop")
	check(not actor.is_holding_item(), "L4 J serves the drink without a plate")
	var book: Node = main.get_node("AssemblyStation")
	await face(book); await tap(&"interact")
	check(paused and main.codex_controller.current_category == &"dishes", "L4 opens dish book with K")
	tutorial._process(0)
	main.codex_controller._close()
	tutorial._process(0)
	tutorial.set_process(false)
	check(tutorial.ready_to_advance, "L4 can finish")
	# Lesson 5: dessert is served with J and leaves the original order.
	await reset_lesson(4)
	counter = main.get_node("TestServingCounter")
	var dessert_table: Node = main.get_node("PrepTable")
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await hold(&"interact", 90)
	check(not flow.order_manager.get_active_orders().is_empty(), "L5 K accepts original order")
	check(await take_from(dessert_table), "L5 J takes dessert")
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await tap(&"pickup_drop")
	check(flow.order_manager.customers.has("slot:1") and not flow.order_manager.active_orders.is_empty(), "L5 dessert does not erase original order")
	# Lesson 6: all three elite courses by actual J/K actions.
	await reset_lesson(5)
	counter = main.get_node("TestServingCounter")
	actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
	await hold(&"interact", 90)
	for table_name: String in ["PrepTable", "TutorialDishTable", "TutorialMainTable"]:
		var table: Node = main.get_node(table_name)
		check(await take_from(table), "L6 J takes sequential course from " + table_name)
		actor.global_position = counter.global_position + Vector2(0, -100); actor.aim_direction = Vector2.DOWN
		await tap(&"pickup_drop")
		if actor.get_held_item_id() == Items.DIRTY_PLATE_ID:
			actor.global_position = sink.to_global(sink.WASH_OFFSET) + Vector2(0, 90); actor.aim_direction = Vector2.UP
			await tap(&"pickup_drop"); await hold(&"pickup_drop", 80)
	check(flow.order_manager.customers.is_empty(), "L6 completes all elite courses")
	tutorial._update_objectives()
	check(tutorial.ready_to_advance, "L6 finishes on serving the final course without a walking checkpoint")
	# Lesson 7: merchant is opened by K and browsed with Q/E.
	await reset_lesson(6)
	flow.run_context.state = 1
	var merchant: Node = main.get_node("NightMerchant")
	await face(merchant); await tap(&"interact")
	check(flow.run_context.state == 2, "L7 K opens shop")
	await tap(&"ui_navigate_right"); await tap(&"ui_navigate_left"); await tap(&"ui_cancel")
	check(flow.run_context.state == 1, "L7 Esc closes shop")
	# Lesson 8: gather with held K and select with W.
	await reset_lesson(7)
	var forage: Node = tutorial.forage
	tutorial._next_info_page()
	actor.global_position = forage.global_position + Vector2(0, 80); actor.aim_direction = Vector2.UP
	forage.set_process(true)
	await hold(&"interact", 280)
	var option_key: int = KEY_W
	for option: Dictionary in forage.active_options:
		if option.item_id == Items.VEG_LEAF_ID: option_key = int(option.key_code)
	var choose := InputEventKey.new()
	choose.keycode = option_key
	choose.physical_keycode = option_key
	choose.pressed = true
	Input.parse_input_event(choose)
	Input.flush_buffered_events()
	await settle(3)
	choose = choose.duplicate()
	choose.pressed = false
	Input.parse_input_event(choose)
	Input.flush_buffered_events()
	await settle(3)
	check(flow.storage_manager.get_stock(Items.VEG_LEAF_ID) > 20, "L8 K/W gathers a result")
	# Lesson 9: dash, L attack, and touch pickup.
	await reset_lesson(8)
	var enemy: Node = tutorial.enemy
	tutorial._next_info_page()
	actor.global_position = enemy.global_position - Vector2(110, 0); actor.aim_direction = Vector2.RIGHT
	await tap(&"dash")
	for hit in range(8):
		if not is_instance_valid(enemy) or enemy.is_dead: break
		await tap(&"primary_attack")
		actor.set_process(true)
		await settle(25)
		actor.set_process(false)
	check(tutorial.events.has(&"kill"), "L9 L defeats enemy")
	if is_instance_valid(enemy): actor.global_position = enemy.global_position
	for drop: Node in get_nodes_in_group("battle_drops"): drop.set_process(true); drop.set_physics_process(true)
	await settle(4)
	check(flow.storage_manager.get_stock(Items.MEAT_WHITE_ID) > tutorial.drop_stock_before, "L9 touch pickup collects drop")
	# Lesson 10: U and I are actual player inputs.
	await reset_lesson(9)
	flow.magic_current = flow.magic_max
	await tap(&"skill_small")
	check(tutorial.events.has(&"small"), "L10 U activates small skill")
	actor.skill_controller.ultimate_energy = 400.0
	await tap(&"skill_big")
	check(actor.skill_controller.is_big_skill_buff_active(), "L10 I activates big skill")
	# Lesson 11: J statue interaction and K/Esc menus.
	await reset_lesson(10)
	flow.run_context.state = 1
	var statue: Node = main.get_node("BlessingStatue")
	tutorial._next_info_page()
	await face(statue); await tap(&"pickup_drop")
	await tap(&"ui_confirm")
	check(not flow.get_owned_blessing_ids().is_empty(), "L11 confirms a real blessing choice")
	# Lesson 12: real L attack on the low-health illusion, then confirm it drops.
	await reset_lesson(11)
	enemy = tutorial.enemy
	tutorial._next_info_page()
	await face(main.get_node("BlessingStatue")); await tap(&"pickup_drop")
	actor.global_position = enemy.get_hit_position() + Vector2(0, 190); actor.aim_direction = Vector2.UP
	for hit in range(8):
		if not is_instance_valid(enemy) or enemy.is_dead: break
		await tap(&"primary_attack")
		actor.set_process(true)
		await settle(25)
		actor.set_process(false)
	check(tutorial.events.has(&"phantom_kill"), "L12 L defeats boss illusion")
	print("ALL TUTORIAL LESSONS INPUT: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	quit(0 if failures.is_empty() else 1)
