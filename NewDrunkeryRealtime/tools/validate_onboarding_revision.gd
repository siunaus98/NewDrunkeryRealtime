extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
var failures: Array[String] = []
var main: Node
var actor: Node2D
var flow: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5): await process_frame
	await physics_frame

func prepared(id: StringName) -> String:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in Items.get_recipe_for_dish(id):
		for count in int(entry.get("count", 1)):
			entries.append({"item_id": entry.item_id, "process_state": entry.process_state})
	return Items.get_recipe_signature(entries)

func hold(id: StringName, signature: String = "") -> void:
	actor.clear_held_item()
	check(actor.pick_up_item(id, Items.get_item_texture(id), &"", signature, {"uses_plate": not Items.is_drink(id)}), "Fixture picks up item")

func capture(name_text: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://_artifact_work/" + name_text + ".png")

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await settle()
	await capture("revision_title")
	title._open_settings()
	await settle()
	check(title.help_settings_panel.visible and title.help_settings_panel.sliders.size() == 2 and paused, "Title settings opens two sliders and pauses underlying menu")
	var audio: Node = root.get_node("AudioManager")
	var old_music: float = audio.volume_controls[&"Music"]
	var old_sfx: float = audio.volume_controls[&"SFX"]
	title.help_settings_panel.sliders[0].value = .37
	title.help_settings_panel.sliders[1].value = .61
	check(is_equal_approx(audio.volume_controls[&"Music"], .37) and is_equal_approx(audio.volume_controls[&"SFX"], .61), "Each slider updates its own correct bus")
	await capture("revision_settings")
	title.help_settings_panel.close()
	check(not paused, "Closing title settings restores pause state")
	audio.set_volume(&"Music", old_music)
	audio.set_volume(&"SFX", old_sfx)
	title._open_manual()
	check(title.help_settings_panel.visible and title.help_settings_panel.PAGES.size() >= 9, "Title manual covers gameplay topics")
	await capture("revision_manual")
	title.help_settings_panel.close()
	title.free()
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	actor = main.get_node("Player")
	actor.set_physics_process(false)
	flow = main.get_node("LevelFlowController")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow._set_overlay_visible(false)
	flow.set_process(false)
	paused = false
	main._process(0)
	main._sync_start_day_button()
	check(not main.start_day_button.visible, "Night kitchen hides start business until assembly menu opens")
	await capture("revision_night")
	main._show_pause_menu()
	check(main.pause_menu.buttons.any(func(button: Button) -> bool: return button.text == "说明书"), "ESC menu has keyboard-accessible manual")
	main._open_manual_from_pause()
	check(main.help_settings_panel.visible and paused and not main.pause_menu.visible, "Pause manual appears above world")
	main.help_settings_panel.close()
	check(not paused, "Closing pause manual returns to gameplay")
	var manager: Node = main.get_node("OrderManager")
	manager.set_process(false)
	var counter: Node = main.get_node("TestServingCounter")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	manager.set_orders([Groups._order("wrong-food", 1, Items.DISH_WHITE_PLATE_ID, 0)])
	manager.take_order_at_slot(1, actor)
	counter.focused_slot_index = 0
	for id: StringName in [Items.DISH_CRISP_PLATE_ID, Items.DRINK_OASIS_WINE_ID, Items.DISH_WHITE_PLATE_ID, Items.MEAT_RED_ID]:
		hold(id, "invalid:signature" if id == Items.DISH_WHITE_PLATE_ID else prepared(id))
		check(not counter.can_receive_item(actor) and not counter.receive_item_from_player(actor), "Wrong food, drink, maturity and raw ingredients reject safely")
		check(actor.get_held_item_id() == id and manager.active_orders.size() == 1 and manager.customers.size() == 1, "Rejected delivery preserves food, plate and customer")
	hold(Items.DISH_WHITE_PLATE_ID, prepared(Items.DISH_WHITE_PLATE_ID))
	check(counter.receive_item_from_player(actor) and actor.get_held_item_id() == Items.DIRTY_PLATE_ID, "Correct recipe still serves and returns dirty plate")
	actor.clear_held_item()
	var assembly: Node = main.get_node("AssemblyStation")
	assembly.stored_items.assign([{"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_CUT}])
	check(assembly.get_interaction_button_prompt(actor).contains("K 组合"), "Combinable ingredients advertise K even when J can take them")
	assembly.stored_items.clear()
	var cabinet: Node2D = main.get_node("StorageCabinetCrispSprout")
	cabinet.clear_menu_filter()
	cabinet.show()
	var map: Node = main.get_node("PrototypeMap")
	var original := cabinet.global_position
	var controller: RefCounted = actor.facility_carry_controller
	check(controller.pick_up(cabinet), "Cabinet can be carried")
	cabinet._refresh_content()
	check(cabinet.collision_shape.disabled and cabinet.get_node("ItemBlocker/CollisionShape2D").disabled, "Stock refresh cannot reactivate carried cabinet colliders")
	var old_cell: Vector2i = map.get_cell_for_point(original)
	check(not map.is_cell_reserved_for_fixed_layout(old_cell, cabinet), "Carry removes cabinet's old layout reservation")
	controller._finish_carry(original + Vector2(0, 128))
	cabinet._refresh_content()
	check(cabinet.visible and not cabinet.collision_shape.disabled, "Placement restores cabinet at actual new position")
	await settle()
	var walk: StaticBody2D = cabinet.get_node("WalkFootprint")
	check(walk.global_scale.is_equal_approx(Vector2.ONE) and walk.get_node("Shape").shape.size == Vector2(124, 108), "Facility walk footprint keeps the inset back edge independent of art scale")
	var cooker: Node2D = main.get_node("CuttingStation")
	var cooker_walk: StaticBody2D = cooker.get_node("WalkFootprint")
	check(cooker_walk.global_scale.is_equal_approx(Vector2.ONE) and cooker_walk.get_node("Shape").shape.size == Vector2(124, 108), "Small-scale cooker uses the same inset movement footprint")
	cabinet.hide()
	cabinet._refresh_content()
	check(cabinet.collision_shape.disabled and cabinet.get_node("ItemBlocker/CollisionShape2D").disabled, "Hidden locked boxes do not reactivate ghost collision on stock changes")
	cabinet.show()
	cabinet.global_position = original
	cabinet._refresh_content()
	var sink: Node2D = main.get_node("PlateSink")
	sink.clean_plates = 3 # Simulate clean plates returned by washing.
	sink._refresh()
	var rack: Node = sink.rack
	actor.global_position = rack.global_position + Vector2(-140, 0)
	actor.aim_direction = Vector2.RIGHT
	var rack_focus: Dictionary = preload("res://Scripts/Player/InteractionFocusQuery.gd").select_target(actor, [rack], false, actor.global_position, actor.aim_direction, 190, PI / 4)
	check(rack_focus.get("target") == rack and rack.take_item_to_player(actor), "Tutorial plate rack remains reachable through its facility footprint")
	check(sink.clean_plates == 2 and actor.get_held_item_id() == Items.PLATE_ID, "Plate rack gives the player a clean plate")
	actor.clear_held_item()
	var size_before := Geometry.footprint(sink)
	for turns in range(4):
		check(Geometry.rotate_facility(sink), "Sink rotates")
		check(Geometry.footprint(sink) == (Vector2i(size_before.y, size_before.x) if turns % 2 == 0 else size_before), "Non-square rotated facilities swap placement footprint")
	check(not Geometry.rotate_facility(assembly), "Assembly remains fixed")
	var barrel: Node2D = main.get_node("FixedBarrelLeftA")
	check(barrel.can_be_moved_by_player(actor) and Geometry.rotate_facility(barrel), "Barrels can be carried and rotated like other facilities")
	check(Geometry.footprint(barrel) == Vector2i(1, 2), "Rotated barrel swaps occupied cells")
	for turn in range(3): Geometry.rotate_facility(barrel)
	var belt: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	main.add_child(belt)
	for turns in range(4):
		check(Geometry.rotate_facility(belt), "Conveyor rotates four directions")
		check(belt.footprint == (Vector2i(1, 2) if turns % 2 == 0 else Vector2i(2, 1)), "Conveyor art, occupied cells and movement use current direction")
	belt.free()
	var forage: Node2D = load("res://Scenes/Forage/forage_point.tscn").instantiate()
	main.add_child(forage)
	forage.global_position = actor.global_position
	check(forage.interact_with_player(actor), "Forage interaction begins")
	forage.process_hold_interaction(actor, 4)
	forage._process(100)
	check(forage.state == forage.ForageState.SELECTING and not forage.active_options.is_empty(), "Harvest selection has no timeout")
	var selected: Dictionary = forage.active_options[0].duplicate()
	var stock_before: int = flow.storage_manager.get_stock(selected.item_id)
	forage._select_option(selected)
	check(flow.storage_manager.get_stock(selected.item_id) > stock_before, "Harvest adds inventory after unlimited deliberation")
	forage.free()
	var menu := preload("res://Scripts/UI/MenuDishSelectController.gd").new()
	main.add_child(menu)
	var offers: Array[StringName] = [Items.DISH_CRISP_PLATE_ID]
	var existing: Array[StringName] = [Items.DISH_WHITE_PLATE_ID]
	menu.prepare_for_open(offers, existing, 4, -1, false)
	check(menu.confirm_pending_selection().is_empty(), "An empty selection cannot commit")
	check(not menu.handle_primary_action().get("commit", false), "Staging does not commit")
	check(menu.confirm_pending_selection().get("commit", false), "Staged recipe can be confirmed")
	menu.cancel_pending_selection()
	check(not menu.has_pending_selection(), "K cancels add selection")
	var existing_same: Array[StringName] = [Items.DISH_CRISP_PLATE_ID]
	menu.prepare_for_open(offers, existing_same, 1, -1, true)
	menu.handle_primary_action()
	check(menu.confirm_pending_selection().is_empty(), "Replacement needs an explicit target")
	menu.handle_primary_action()
	check(menu.confirm_pending_selection().get("commit", false), "Replacement target is final only at Space")
	menu.cancel_pending_selection()
	check(menu.has_pending_selection() and menu.confirm_pending_selection().is_empty(), "K first returns to replacement target")
	menu.cancel_pending_selection()
	check(not menu.has_pending_selection(), "K second returns to recipe offers")
	menu.free()
	var battle: Node = main.get_node("BattleManager")
	battle.set_process(false)
	actor.global_position = Vector2(99999, 99999)
	battle.recent_defeats.clear()
	for region: StringName in [&"near", &"left", &"right"]:
		var bounds: Rect2 = battle._get_bounds_for_region(region)
		for index in range(20):
			var point: Vector2 = battle._pick_spawn_point_for_region(region)
			check(point != Vector2.INF and bounds.has_point(point), "Enemies spawn inside their region edge")
			var edge_distance := minf(minf(point.x - bounds.position.x, bounds.end.x - point.x), minf(point.y - bounds.position.y, bounds.end.y - point.y))
			check(edge_distance <= 85, "Spawn stays at surrounding dunes")
	var safe_point: Vector2 = battle._pick_spawn_point_for_region(&"near")
	battle.recent_defeats.append({"position": safe_point, "remaining": 12.0})
	check(not battle._spawn_is_safe(safe_point), "Recent kill location cannot immediately respawn enemies")
	actor.global_position = safe_point
	battle.recent_defeats.clear()
	check(not battle._spawn_is_safe(safe_point), "Enemy cannot appear on player")
	main.free()
	await process_frame
	paused = false
	print("ONBOARDING REVISION: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
