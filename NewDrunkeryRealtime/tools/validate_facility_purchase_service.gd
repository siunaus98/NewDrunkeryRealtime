extends SceneTree

const Purchase = preload("res://Scripts/Facilities/FacilityPurchase.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
var failures: Array[String] = []
var checks: int = 0
var validation_calls: int = 0
var reserved_center: Vector2 = Vector2.INF
var allow_first_home: bool = false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func home_clear(rect: Rect2) -> bool:
	validation_calls += 1
	if not allow_first_home:
		return false
	if reserved_center == Vector2.INF:
		reserved_center = rect.get_center()
	return rect.get_center().is_equal_approx(reserved_center)

func child_ids(node: Node) -> Array[int]:
	var result: Array[int] = []
	for child: Node in node.get_children():
		result.append(child.get_instance_id())
	return result

func new_children(node: Node, before: Array[int]) -> Array[Node]:
	var result: Array[Node] = []
	for child: Node in node.get_children():
		if not before.has(child.get_instance_id()):
			result.append(child)
	return result

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func _run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await physics_frame
	await physics_frame
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	var map: Node = main.get_node("PrototypeMap")
	var origin: Vector2 = flow.support_facility_spawn_origin
	var progression: Progression = flow.progression_state
	var before: Array[int] = child_ids(main)
	check(not Purchase.purchase({"facility_type": &"invalid"}, main, map, progression, origin, 8, 1.0, 1.0), "Unknown facility is rejected")
	check(child_ids(main) == before, "Invalid purchase creates no nodes")
	check(not Purchase.purchase({"facility_type": &"prep_table"}, null, map, progression, origin, 8, 1.0, 1.0), "Missing runtime root is rejected")
	check(not Purchase.purchase({"facility_type": &"portal"}, main, null, progression, origin, 8, 1.0, 1.0), "Missing map is rejected")
	check(not Purchase.purchase({"facility_type": &"prep_table"}, main, map, progression, origin, 1, 1.0, 1.0, home_clear), "Reserved homes can reject legacy equipment")
	await process_frame
	check(child_ids(main) == before, "Failed equipment is cleaned up after deferred frame")
	check(not Purchase.purchase({"facility_type": &"flyer"}, main, map, progression, origin, 1, 1.0, 1.0, home_clear), "Reserved homes can reject catalog facility")
	check(child_ids(main) == before, "Failed catalog purchase leaves no nodes")
	allow_first_home = true
	validation_calls = 0
	check(not Purchase.purchase({"facility_type": &"shuttle"}, main, map, progression, origin, 8, 1.0, 1.0, home_clear), "Pair fails when only its first endpoint can fit")
	check(validation_calls > 1 and reserved_center != Vector2.INF, "Pair rollback scenario checks multiple homes")
	check(child_ids(main) == before, "Pair failure removes both endpoints immediately")
	var old_gold: int = progression.gold
	var old_count: int = progression.get_stat_purchase_count(&"facility_shuttle")
	check(Purchase.purchase({"facility_type": &"shuttle"}, main, map, progression, origin, 8, 1.0, 1.0), "Pair succeeds when homes are available")
	var pair: Array[Node] = new_children(main, before)
	check(pair.size() == 2, "Pair purchase creates exactly two endpoints")
	if pair.size() == 2:
		check(pair[0].partner == pair[1] and pair[1].partner == pair[0], "Purchased pair has reciprocal partners")
		check(not pair[0].global_position.is_equal_approx(pair[1].global_position), "Immediate cell reservation separates endpoints")
		check(not pair[1].cart_here, "Only first shuttle endpoint starts with cart")
	check(progression.gold == old_gold and progression.get_stat_purchase_count(&"facility_shuttle") == old_count, "Service leaves gold and purchase counts to shop")
	for node: Node in pair:
		node.queue_free()
	await process_frame
	await physics_frame
	for type: StringName in [&"cut_station", &"roast_station", &"grind_station", &"prep_table", &"lamp", &"conveyor"]:
		before = child_ids(main)
		check(Purchase.purchase({"facility_type": type, "title": "购买验证"}, main, map, progression, origin, 8, 1.7, 1.4), "Direct service constructs %s without a flow callback" % type)
		var made: Array[Node] = new_children(main, before)
		check(made.size() == 1, "Legacy purchase creates one facility")
		if made.size() == 1:
			var facility: Node2D = made[0]
			if type in [&"cut_station", &"roast_station", &"grind_station"]:
				check(is_equal_approx(facility.processing_speed_multiplier, 1.7), "New station inherits processing upgrade")
			elif type in [&"lamp", &"conveyor"]:
				check(is_equal_approx(facility.aura_multiplier, 1.4), "New support inherits aura multiplier")
				check(facility.display_name == "购买验证", "Legacy support keeps supplied title")
			facility.queue_free()
		await process_frame
		await physics_frame
	var limited: Progression = Progression.new()
	limited.increment_stat_purchase_count(&"facility_flyer")
	before = child_ids(main)
	check(not Purchase.purchase({"facility_type": &"flyer"}, main, map, limited, origin, 8, 1.0, 1.0), "Service enforces current catalog purchase cap")
	check(child_ids(main) == before, "Capped purchase creates no nodes")
	flow.kitchen_processing_speed_multiplier = 1.9
	check(flow.purchase_support_facility({"facility_type": &"cut_station"}), "Existing flow entry delegates purchase")
	var delegated: Array[Node] = new_children(main, before)
	check(delegated.size() == 1 and is_equal_approx(delegated[0].processing_speed_multiplier, 1.9), "Flow passes live upgrade value to service")
	main.queue_free()
	await process_frame
	print("FACILITY PURCHASE SERVICE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
