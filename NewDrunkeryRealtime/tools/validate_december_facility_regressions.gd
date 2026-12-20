extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const Cargo = preload("res://Scripts/Facilities/FacilityItems.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Transport = preload("res://Scripts/Facilities/ConveyorTransport.gd")
var main: Node
var player: Node2D
var flow: Node
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)
func settle() -> void:
	for frame in range(3):
		await physics_frame
		await process_frame
func focus() -> void:
	player.interaction_controller.update_current_interaction_target(player.get_interaction_origin_world(), player.aim_direction, player.interaction_radius, player.interaction_angle_degrees, player.floor_interaction_radius)
func hold(id: StringName, state: StringName = &"", payload: Dictionary = {}) -> void:
	player.clear_held_item()
	check(player.pick_up_item(id, Items.get_item_texture(id), state, "", payload), "Hold " + String(id))
func fixture(id: StringName, at: Vector2) -> Node2D:
	var result := Catalog.create(id)
	main.add_child(result)
	result.position = at
	stop(result)
	return result
func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	flow.input_release_guard_active = false
	for node: Node in get_nodes_in_group("movable_facilities") + get_nodes_in_group("assembly_stations") + get_nodes_in_group("loose_items"):
		if is_instance_valid(node): node.free()
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	await settle()
	await portal_lifecycle()
	await belt_drop()
	await night_plates()
	await recipe_and_prompt()
	await culture_and_economy()
	await counter_diagonals()
	main.queue_free()
	await process_frame
	print("DECEMBER FACILITY REGRESSIONS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func portal_lifecycle() -> void:
	var a := fixture(&"portal", Vector2(1984, 1216))
	var b := fixture(&"portal", Vector2(2496, 1216))
	a.partner = b
	b.partner = a
	player.position = a.position - Vector2(140, 0)
	hold(Items.VEG_LEAF_ID)
	check(a.receive_item_from_player(player), "Night portal accepts transfer")
	var blocker := fixture(&"stack_table", b.output_at(b.position))
	await settle()
	a._process(10)
	check(a.is_busy() and a.remaining <= 0, "Blocked night transfer retains cargo")
	flow.run_setup_controller._clear_transient_magic_nets()
	a.reset_state()
	b.reset_state()
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	check(a.can_take_item(player), "Blocked night cargo remains recoverable during daytime")
	check(b.take_item_to_player(player), "Destination can recover a blocked transfer")
	check(player.get_held_item_id() == Items.VEG_LEAF_ID and not a.is_busy(), "Recovery preserves cargo and releases both gates")
	player.clear_held_item()
	blocker.free()
	await settle()
	hold(Items.PLATE_ID, &"", {"items": []})
	check(a.receive_item_from_player(player), "Next daytime transfer starts normally")
	a._process(10)
	check(not a.is_busy() and not b.is_busy(), "Next daytime transfer completes")
	var outputs := get_nodes_in_group("loose_items")
	check(outputs.any(func(item: Node) -> bool: return item.item_id == Items.PLATE_ID), "Transferred plate remains in world")
	for item: Node in outputs: item.free()
	player.position = a.position - Vector2(140, 0)
	check(player.facility_carry_controller.pick_up(a), "Lift portal for preview")
	for turn in range(4):
		check(player.facility_carry_controller.get_sprite_previews().any(func(data: Dictionary) -> bool: return data.texture == a.output_arrow.texture and data.transform.origin.is_equal_approx(a.direction * 64)), "Portal preview includes rotated output arrow %d" % turn)
		player.facility_carry_controller.rotate_carried_facility()
		await process_frame
	player.facility_carry_controller.cancel_carry()
	a.free()
	b.free()

func belt_drop() -> void:
	for turn in range(4):
		var belt: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
		belt.position = Vector2(2304, 1280)
		belt.direction_quarter_turn = turn
		main.add_child(belt)
		stop(belt)
		await settle()
		for side in [-1, 1]:
			player.position = belt.position - player.collision_shape.position
			player.aim_direction = Transport.direction(belt).orthogonal() * side
			hold(Items.VEG_LEAF_ID, &"cut")
			focus()
			check(player.interaction_controller.get_current_interaction_target() == belt, "Perpendicular facing selects underlying belt")
			player._handle_pickup_drop()
			check(not player.is_holding_item(), "J puts processed food down across belt %d/%d" % [turn, side])
			var loose := get_nodes_in_group("loose_items")
			check(loose.size() == 1 and Transport.rect(belt).has_point(loose[0].position), "Dropped item lies on belt route")
			for item: Node in loose: item.free()
		belt.free()

func night_plates() -> void:
	flow.run_context.state = Context.LevelState.NIGHT_REST
	var map: Node = main.get_node("PrototypeMap")
	var bounds: Rect2 = map.get_kitchen_zone_bounds()
	for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(-1,1), Vector2(1,1)]:
		player.position = bounds.get_center() + corner * (bounds.size * .5 - Vector2.ONE * 140) - player.collision_shape.position
		player.push_controller.last_playable_position = player.position
		player.aim_direction = corner.normalized()
		hold(Items.PLATE_ID, &"", {"items": []})
		focus()
		player._handle_pickup_drop()
		var loose := get_nodes_in_group("loose_items")
		check(not player.is_holding_item() and loose.size() == 1, "Night J drops plate at kitchen corner %s" % corner)
		if loose.size() != 1: continue
		var plate: Node2D = loose[0]
		player.combat_controller.reset_temporary_state()
		check(player.combat_controller.try_dash(corner.normalized(), corner.normalized()), "Night dash activates toward plate")
		for frame in range(100):
			player.combat_controller.tick_cooldowns(1.0 / 60)
			player.push_controller.update_ignored_pushable_items(1.0 / 60)
			player._physics_process(1.0 / 60)
			plate._physics_process(1.0 / 60)
		check(is_instance_valid(plate) and not plate.is_queued_for_deletion() and plate.item_id == Items.PLATE_ID and plate.sprite.texture != null and plate.is_visible_in_tree(), "Night dash cannot delete or hide plate %s" % corner)
		check(map.is_point_in_playable_area(plate.get_push_center(), Vector2.ONE * plate.collision_radius), "Night plate remains in bounds %s" % corner)
		check(plate.can_take_item(player) and plate.take_item_to_player(player), "Pushed plate remains recoverable %s" % corner)
		await process_frame
		player.clear_held_item()

func recipe_and_prompt() -> void:
	var hud: Node = main.get_node("OrderHud")
	var row := Control.new()
	row.size = Vector2(200, 150)
	root.add_child(row)
	row.set_meta("dish_id", Items.DRINK_GOLD_ALE_ID)
	hud._rebuild_recipe_icons(row, [{"item_id": Items.DRINK_GOLD_ALE_ID}])
	check(row.get_child_count() == 1 and not row.get_child(0).has_node("DrinkIcon") and row.get_child(0).has_node("IngredientIcon/BrewBadge"), "Standalone drink recipe avoids duplicate drink icon")
	row.set_meta("dish_id", Items.DISH_CRISP_PLATE_ID)
	hud._rebuild_recipe_icons(row, [{"item_id": Items.DRINK_GOLD_ALE_ID}])
	check(row.get_child(0).has_node("DrinkIcon") and row.get_child(0).has_node("IngredientIcon"), "Drink ingredient retains paired drink and brewing source")
	row.free()
	var view := preload("res://Scripts/UI/InteractionPromptView.gd").new()
	var host := Node2D.new()
	root.add_child(host)
	view.setup(host)
	for amount in [1, 3, 10]:
		view.update_prompt("J 传送 / K 搬起", -154, {"J": amount})
		await process_frame
		var prompt: Control = view.interaction_button_prompt
		var icon: Control = prompt.get_node("ManaIcon_J")
		var number: Control = prompt.get_node("ManaAmount_J")
		var label: Control = prompt.get_node("ActionLabel_J")
		check(icon.position.x + icon.size.x <= number.position.x and number.position.x + number.size.x <= label.position.x and label.position.x + label.size.x <= prompt.size.x + .1, "Magic prompt avoids overlap and overflow (%d): icon %s/%s number %s/%s label %s/%s root %s" % [amount,icon.position,icon.size,number.position,number.size,label.position,label.size,prompt.size])
	host.free()

func culture_and_economy() -> void:
	var culture := fixture(&"culture", Vector2(2304, 1280))
	flow.run_context.state = Context.LevelState.NIGHT_REST
	hold(Items.VEG_LEAF_ID)
	check(culture.receive_item_from_player(player), "Culture accepts planting at night")
	culture._process(30)
	check(culture.stock == 0 and culture.growth == 0, "Culture cannot grow overnight")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	culture._process(26)
	check(culture.stock == 1, "Night planting starts growing the next daytime")
	check(Catalog.magic_cost(&"flyer") == 1, "Flyer costs one magic")
	check(is_equal_approx(flow.magic_regen_interval, 8), "Base passive magic interval is eight seconds")
	flow.magic_current = 0
	flow.magic_regen_remaining = 8
	flow._update_magic(7.9)
	check(flow.magic_current == 0, "Passive magic does not refill early")
	flow._update_magic(.11)
	check(flow.magic_current == 1, "Passive magic grants one point after eight seconds")
	culture.free()

func counter_diagonals() -> void:
	var counter: Node2D = main.get_node("TestServingCounter")
	var origin_offset: Vector2 = player.get_interaction_origin_world() - player.position
	player.clear_held_item()
	for turn in range(4):
		counter.position = Vector2(2304, 1280)
		counter.rotation = turn * PI * .5
		var rect: Rect2 = counter._local_rect_to_global(counter._get_slot_rect_local(0))
		for outward in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			player.position = rect.get_center() + outward * (rect.size * .5) + outward * 24 - origin_offset
			for side in [-1, 1]:
				player.aim_direction = (-outward + outward.orthogonal() * side).normalized()
				focus()
				check(player.interaction_controller.get_current_interaction_target() == counter and counter.focused_slot_index == 0, "Rotated customer table diagonal focus %d/%s/%d" % [turn,outward,side])
