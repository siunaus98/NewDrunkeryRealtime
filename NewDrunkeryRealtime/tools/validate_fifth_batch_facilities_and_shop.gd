extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Cargo = preload("res://Scripts/Facilities/FacilityItems.gd")
const ToolEffect = preload("res://Scripts/Facilities/FacilityToolEffect.gd")

var failures: Array[String] = []
var main: Node
var flow: Node
var player: Node

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for _index in range(4):
		await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func create_facility(id: StringName, at: Vector2) -> Node2D:
	var facility: Node2D = preload("res://Scripts/Facilities/FacilityCatalog.gd").create(id)
	main.add_child(facility)
	facility.global_position = at
	return facility

func hold(item_id: StringName, payload: Dictionary = {}) -> void:
	player.clear_held_item()
	check(player.pick_up_item(item_id, Items.get_item_texture(item_id), &"", "", payload), "Hold %s" % item_id)

func _test_night_facilities() -> void:
	flow.run_context.state = 1 # NIGHT_REST
	flow.magic_current = 10

	var portal_a := create_facility(&"portal", Vector2(1472, 1728))
	var portal_b := create_facility(&"portal", Vector2(3008, 1728))
	portal_a.partner = portal_b
	portal_b.partner = portal_a
	player.global_position = portal_a.global_position - Vector2(128, 0)
	hold(Items.PLATE_ID, {"items": [Cargo.Carry.portion(Items.VEG_ROOT_ID, &"cut")]})
	check(portal_a.can_receive_item(player), "Portal accepts cargo during night rest")
	check(portal_a.receive_item_from_player(player), "Portal transports cargo during night rest")
	check(flow.magic_current == 9, "Night portal still consumes its normal magic cost")
	portal_a._process(10.0)
	check(portal_a.transit.is_empty() and not portal_b.is_busy(), "Night portal completes its transfer")

	var spring := create_facility(&"healing_spring", Vector2(1856, 1728))
	player.combat_controller.current_health = 1
	flow.magic_current = 10
	check(spring.can_take_item(player) and spring.take_item_to_player(player), "Healing spring works during night rest")
	check(player.combat_controller.current_health == player.get_current_max_health(), "Night healing spring restores health")

	var net_rack := create_facility(&"net_rack", Vector2(2112, 1728))
	flow.magic_current = 10
	check(net_rack.can_take_item(player) and net_rack.take_item_to_player(player), "Net rack works during night rest")
	check(player.get_held_item_id() == &"magic_net" and flow.magic_current == 7, "Night net keeps its normal three-magic cost")
	player.clear_held_item()

	var effect := ToolEffect.new()
	effect.kind = &"magic_net"
	main.add_child(effect)
	hold(&"magic_net")
	var loose_net := Cargo.drop(main, player.global_position + Vector2(260, 0), {"item_id": &"magic_net", "payload": {}})
	check(not get_nodes_in_group("facility_tool_effects").is_empty(), "Night net effect can exist before day transition")
	flow.run_context.state = 1
	flow.run_setup_controller.reset_for_night(flow.progression_state.day_index, 5)
	check(effect.is_queued_for_deletion(), "Magic net effect is cleared before the next day")
	check(player.get_held_item_id() != &"magic_net", "Held magic net is cleared at the day boundary")
	check(loose_net.is_queued_for_deletion(), "Loose magic net is cleared at the day boundary")

func _test_shop_facility_order() -> void:
	flow.progression_state.gold = 10000
	var shop: Node = flow.night_shop_controller
	shop._rebuild_merchant_shop_items()
	var indices: Array[int] = shop._get_shop_item_indices_for_category(2)
	var groups: Array[StringName] = []
	for index: int in indices:
		var item: Dictionary = shop.merchant_shop_items[index]
		groups.append(StringName(item.get("facility_group", &"")))
	check(groups.has(&"general") and groups.has(&"magic") and groups.has(&"outdoor"), "Facility shop exposes all three facility groups")
	var first_magic := groups.find(&"magic")
	var first_outdoor := groups.find(&"outdoor")
	check(first_magic >= 0 and first_outdoor >= 0 and first_magic < first_outdoor, "Magic facilities follow general facilities and precede outdoor tools")
	var previous_group_order := -1
	for index: int in indices:
		var facility_item: Dictionary = shop.merchant_shop_items[index]
		var group_order: int = [&"general", &"magic", &"outdoor"].find(facility_item.get("facility_group", &""))
		check(group_order >= previous_group_order, "Facility sections keep their display order")
		previous_group_order = group_order
		if facility_item.get("facility_type", &"") in [&"forklift", &"trap_rack", &"ballista"]:
			check(facility_item.get("facility_group", &"") == &"outdoor", "All three outdoor tools share their section")
		if facility_item.get("facility_type", &"") == &"flyer":
			check(facility_item.get("facility_group", &"") == &"magic", "Flyer belongs to magic facilities without changing its cost")
	for index: int in indices:
		var item: Dictionary = shop.merchant_shop_items[index]
		check(not String(item.get("description", "")).is_empty(), "Facility card keeps its functional description")

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	paused = false
	flow = main.get_node("LevelFlowController")
	player = main.get_node("Player")
	flow.input_release_guard_active = false
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.overlay_layer.hide()
	await _test_night_facilities()
	flow.run_context.state = 1
	_test_shop_facility_order()
	main.queue_free()
	await process_frame
	print("FIFTH BATCH: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
