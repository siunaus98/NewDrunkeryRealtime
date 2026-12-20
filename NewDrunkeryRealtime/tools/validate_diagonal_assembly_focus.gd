extends SceneTree

const Focus = preload("res://Scripts/Player/InteractionFocusQuery.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func update_focus(actor: Node) -> void:
	actor.interaction_controller.update_current_interaction_target(actor.get_interaction_origin_world(), actor.aim_direction, actor.interaction_radius, actor.interaction_angle_degrees, actor.floor_interaction_radius)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	var actor: Node = main.get_node("Player")
	var assembly: Node2D = get_first_node_in_group("assembly_stations")
	for node: Node in get_nodes_in_group("pickup_drop_targets"):
		if node != assembly: node.queue_free()
	await physics_frame
	Geometry.refresh_footprint(assembly)
	var rect := Geometry.interaction_rect(assembly)
	var origin_offset: Vector2 = actor.get_interaction_origin_world() - actor.global_position
	for outward: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var half := rect.size * .5
		var origin := rect.get_center() + outward * half + outward * 24
		actor.global_position = origin - origin_offset
		for diagonal: float in [-1.0, 0.0, 1.0]:
			actor.aim_direction = (-outward + outward.orthogonal() * diagonal).normalized()
			actor.clear_held_item()
			update_focus(actor)
			var label := "%s diagonal %s" % [outward, diagonal]
			check(actor.interaction_controller.get_current_interaction_target() == assembly, label + ": real selection finds assembly")
			check(assembly.is_highlighted, label + ": visual highlight appears")
			check(not actor.interaction_controller._get_interaction_button_prompt_text().is_empty(), label + ": interaction prompt appears")
			var plates: int = assembly.clean_plates
			actor._handle_pickup_drop()
			check(actor.get_held_item_id() == Items.PLATE_ID and assembly.clean_plates == plates - 1, label + ": J actually takes a plate")
			update_focus(actor)
			actor._handle_pickup_drop()
			check(not actor.is_holding_item() and assembly.clean_plates == plates, label + ": J returns it")
	# A diagonal ray must still stop within the unchanged 80 px reach.
	actor.global_position = rect.get_center() + Vector2(0, -rect.size.y * .5 - 82) - origin_offset
	actor.aim_direction = Vector2(1, 1).normalized()
	update_focus(actor)
	check(actor.interaction_controller.get_current_interaction_target() == null, "Distant diagonal does not gain focus")
	# The old 44 degree side tolerance is now 36 degrees. Use an actual
	# tiny loose-item surface so the edge angle, rather than its center, counts.
	var item: Node2D = load("res://Scenes/Restaurant/loose_item.tscn").instantiate()
	main.add_child(item)
	stop(item)
	item.interaction_area_size = Vector2(2, 2)
	item.setup_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	actor.global_position = Vector2(2304, 1408) - origin_offset
	actor.aim_direction = Vector2.RIGHT
	for degrees: float in [30.0, 40.0]:
		item.global_position = actor.get_interaction_origin_world() + Vector2.RIGHT.rotated(deg_to_rad(degrees)) * 60 - item.interaction_area_center
		var hit: Dictionary = Focus.select_target(actor, [item], false, actor.get_interaction_origin_world(), actor.aim_direction, actor.interaction_radius, deg_to_rad(actor.interaction_angle_degrees * .5))
		check((hit.get("target") == item) == (degrees == 30.0), "Lateral tolerance at %s degrees" % degrees)
	main.queue_free()
	await process_frame
	print("DIAGONAL ASSEMBLY FOCUS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
