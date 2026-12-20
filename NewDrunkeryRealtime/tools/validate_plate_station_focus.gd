extends SceneTree

const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks: int = 0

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
	for child: Node in node.get_children():
		stop_ticks(child)

func update_focus(actor: Node) -> void:
	actor.interaction_controller.update_current_interaction_target(actor.get_interaction_origin_world(), actor.aim_direction, actor.interaction_radius, actor.interaction_angle_degrees, actor.floor_interaction_radius)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context = Context.new()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	for node: Node in get_nodes_in_group("pickup_drop_targets"):
		node.queue_free()
	await physics_frame
	var actor: Node2D = main.get_node("Player")
	var sink: Node2D = preload("res://Scripts/Kitchen/PlateSink.gd").new()
	sink.position = Vector2(2304, 1216)
	main.add_child(sink)
	stop_ticks(sink)
	var body: CollisionShape2D = actor.get_node("CollisionShape2D")
	for turns: int in range(4):
		if turns > 0:
			Geometry.rotate_facility(sink)
		Geometry.refresh_footprint(sink)
		await physics_frame
		await physics_frame
		for section: String in ["rack", "basin"]:
			var target: Node2D = sink.rack if section == "rack" else sink
			var local_center: Vector2 = -sink.WASH_OFFSET if section == "rack" else sink.WASH_OFFSET
			var outward: Vector2 = Vector2.LEFT if section == "rack" else Vector2.RIGHT
			for local_side: Vector2 in [Vector2.UP, Vector2.DOWN, outward]:
				var side := local_side.rotated(sink.rotation).round()
				var center: Vector2 = sink.to_global(local_center)
				actor.global_position = center + side * 86.0 - body.position
				actor.aim_direction = -side
				actor.clear_held_item()
				sink.reset_state()
				sink.clean_plates = 3 # Simulate previously washed plates on the rack.
				sink._refresh()
				if section == "basin":
					actor.pick_up_item(Items.DIRTY_PLATE_ID, Items.get_item_texture(Items.DIRTY_PLATE_ID))
				await physics_frame
				update_focus(actor)
				var label := "%s turn %d side %s" % [section, turns, side]
				check(actor.interaction_controller.get_current_interaction_target() == target, label + ": actual full candidate selection chooses intended half")
				if section == "rack":
					check(target.get_interaction_button_prompt(actor).contains("J 取净盘"), label + ": pickup prompt")
				actor._handle_pickup_drop()
				if section == "rack":
					check(actor.get_held_item_id() == Items.PLATE_ID and sink.clean_plates == 2, label + ": J takes one plate")
					update_focus(actor)
					actor._handle_pickup_drop()
					check(not actor.is_holding_item() and sink.clean_plates == 3, label + ": J returns plate without duplication")
				else:
					check(not actor.is_holding_item() and sink.dirty_plates == 1, label + ": J deposits dirty plate")
		# Move and cancel a rotated station, then repeat using full focus selection.
		actor.clear_held_item()
		actor._pick_up_facility(sink)
		check(actor.is_carrying_facility(), "Rotated station can still be carried")
		actor.facility_carry_controller.cancel_carry()
		check(not actor.is_carrying_facility() and sink.visible, "Cancellation restores the station")
		actor.global_position = Vector2(2816, 1216) - body.position
		actor.aim_direction = Vector2.RIGHT
		actor._pick_up_facility(sink)
		await physics_frame
		actor._try_place_carried_facility()
		check(not actor.is_carrying_facility(), "Actual placement of rotated station succeeds")
		var rack_center: Vector2 = sink.rack.global_position
		var rack_side: Vector2 = Vector2.LEFT.rotated(sink.rotation).round()
		actor.global_position = rack_center + rack_side * 86.0 - body.position
		actor.aim_direction = -rack_side
		sink.reset_state()
		sink.clean_plates = 3
		sink._refresh()
		await physics_frame
		await physics_frame
		update_focus(actor)
		check(actor.interaction_controller.get_current_interaction_target() == sink.rack, "Placed station selects rack over parent basin")
		actor._handle_pickup_drop()
		check(actor.get_held_item_id() == Items.PLATE_ID and sink.clean_plates == 2, "Placed rotated station still gives one clean plate")
		actor.clear_held_item()
		sink.position = Vector2(2304, 1216)
		Geometry.refresh_footprint(sink)
	main.queue_free()
	await process_frame
	print("PLATE STATION FOCUS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
