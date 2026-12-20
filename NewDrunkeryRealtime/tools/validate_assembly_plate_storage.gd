extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("FAIL: " + message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	paused = false
	stop_ticks(main)
	var station: Node = main.get_node("AssemblyStation")
	var actor: Node = main.get_node("Player")
	var sink: Node = main.get_node("PlateSink")
	check(station.get("clean_plates") == 3 and sink.clean_plates == 0, "Three starting plates live in assembly, not rack")
	if station.get("clean_plates") == null:
		main.queue_free()
		await process_frame
		quit(1)
		return
	actor.clear_held_item()
	station.stored_items.assign([{"item_id": Items.DISH_CRISP_PLATE_ID, "recipe_signature": "test", "payload": {}}])
	check(station.take_item_to_player(actor), "Empty hands collect a finished dish with stored plate")
	check(actor.get_held_item_payload().get("uses_plate", false) and station.clean_plates == 2, "Collecting consumes exactly one clean plate")
	check(actor.get_held_item_recipe_signature() == "test", "Auto plating preserves recipe")
	check(station.receive_item_from_player(actor) and station.take_item_to_player(actor) and station.clean_plates == 2, "Staging an already plated dish never consumes another plate")
	actor.clear_held_item()
	station.stored_items.clear()
	check(station.take_item_to_player(actor) and actor.get_held_item_id() == Items.PLATE_ID and station.clean_plates == 1, "Empty assembly can supply a plate")
	actor.interaction_controller._set_current_interaction_target(station)
	actor._handle_pickup_drop()
	check(not actor.is_holding_item() and station.clean_plates == 2, "J stores an empty clean plate")
	for index in range(4):
		actor.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID), Items.PROCESS_STATE_CUT)
		check(station.receive_item_from_player(actor), "Four side ingredients remain available")
	actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	actor._handle_pickup_drop()
	check(not actor.is_holding_item() and station.clean_plates == 3 and station.stored_items.size() == 4, "J can preload a plate with all four side bays occupied")
	actor.pick_up_item(Items.DIRTY_PLATE_ID, Items.get_item_texture(Items.DIRTY_PLATE_ID))
	check(not station.receive_item_from_player(actor) and station.clean_plates == 3, "Dirty plates are rejected")
	actor.clear_held_item()
	station.stored_items.assign([{"item_id": Items.DRINK_DOUBLE_FERMENT_ID}])
	check(station.take_item_to_player(actor) and station.clean_plates == 3 and not actor.get_held_item_payload().get("uses_plate", false), "Wine never consumes a stored plate")
	actor.clear_held_item()
	station.clean_plates = 0
	station.stored_items.assign([{"item_id": Items.DISH_CRISP_PLATE_ID}])
	check(not station.take_item_to_player(actor), "No plate means food stays safely on station")
	actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	check(station.take_item_to_player(actor) and station.clean_plates == 0, "Hand-held plate still collects dish without changing stock")
	actor.clear_held_item()
	station.stored_items.clear()
	for index in range(20):
		actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
		check(station.receive_item_from_player(actor) and station.take_item_to_player(actor) and station.clean_plates == 0, "Repeated deposit/retrieve conserves plate")
		actor.clear_held_item()
	station.reset_state()
	sink.reset_state()
	check(station.clean_plates == 3 and sink.clean_plates == 0, "Phase resets restore starting inventory once")
	actor.pick_up_item(Items.DIRTY_PLATE_ID, Items.get_item_texture(Items.DIRTY_PLATE_ID))
	check(sink.receive_item_from_player(actor), "Dirty plate still enters wash basin")
	actor.global_position = sink.to_global(sink.WASH_OFFSET)
	sink.process_hold_interaction(actor, 5.0)
	check(sink.clean_plates == 1 and sink.dirty_plates == 0, "Washing places clean plate on rack")
	check(sink.rack.take_item_to_player(actor) and station.receive_item_from_player(actor) and station.clean_plates == 4 and sink.clean_plates == 0, "Washed plate can be preloaded into assembly")
	station.destroy_surface_food()
	check(station.clean_plates == 4, "Food destruction preserves stored clean plates")
	station.reset_state()
	sink.reset_state()
	sink.set_event_plate_bonus(-1)
	main.get_node("LevelFlowController").progression_state.events.extra_plates = -1
	check(station.clean_plates == 2 and sink.clean_plates == 0, "Porcelain sale can remove a plate from assembly when rack is empty")
	sink.set_event_plate_bonus(-1)
	check(station.clean_plates == 2, "Refreshing event allocation cannot sell the same plate twice")
	station.reset_state()
	sink.reset_state()
	check(station.clean_plates + sink.clean_plates == 2, "Night reset preserves sold plate capacity")
	sink.set_event_plate_bonus(1)
	main.get_node("LevelFlowController").progression_state.events.extra_plates = 1
	check(station.clean_plates + sink.clean_plates == 4, "Buying back and adding a plate preserves correct total")
	sink.reset_state()
	station.reset_state()
	check(station.clean_plates == 4 and sink.clean_plates == 0, "Purchased extra plate survives reset once at assembly regardless of reset order")
	main.queue_free()
	await process_frame
	print("ASSEMBLY PLATE STORAGE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
