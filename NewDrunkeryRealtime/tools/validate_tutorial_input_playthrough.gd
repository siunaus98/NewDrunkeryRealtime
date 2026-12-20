extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
var main: Node
var actor: Node
var tutorial: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func frame() -> void:
	await process_frame
	await physics_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func tick() -> void:
	actor.window_input_focused = true
	actor._process(1.0 / 60.0)

func tap(action: StringName) -> void:
	await frame()
	actor.window_input_focused = true
	actor.set_process(true)
	await process_frame
	await process_frame
	Input.action_press(action)
	await process_frame
	await process_frame
	Input.action_release(action)
	await process_frame
	await process_frame
	actor.set_process(false)

func face(target: Node2D, side: Vector2 = Vector2.DOWN) -> void:
	var rect: Rect2 = Geometry.interaction_rect(target)
	var size: Vector2 = Vector2(Geometry.footprint(target)) * 128
	actor.global_position = target.global_position + side * (size * 0.5 + Vector2.ONE * 22) - actor.get_node("CollisionShape2D").position
	actor.aim_direction = (rect.get_center() - actor.get_interaction_origin_world()).normalized()
	actor.window_input_focused = true
	tick()

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frame()
	await frame()
	stop_ticks(main)
	paused = false
	actor = main.get_node("Player")
	tutorial = main.get_node("TutorialController")
	var cabinet: Node = main.get_node("StorageCabinetCrispSprout")
	var cooker: Node = main.get_node("CuttingStation")
	var assembly: Node = main.get_node("AssemblyStation")
	for portion in range(2):
		face(cabinet)
		check(actor.interaction_controller.get_current_interaction_target() == cabinet, "Actual player focus finds cabinet at its body edge")
		await tap(&"pickup_drop")
		check(actor.get_held_item_id() == Items.VEG_LEAF_ID, "J input takes real cabinet stock")
		if portion == 0:
			actor.global_position = Vector2(896, 448)
			actor.aim_direction = Vector2.RIGHT
			await tap(&"pickup_drop")
			tutorial._update_objectives()
			var raw: Node2D
			for item: Node in get_nodes_in_group("loose_items"):
				if not item.is_queued_for_deletion() and item.item_id == Items.VEG_LEAF_ID: raw = item
			check(not actor.is_holding_item() and is_instance_valid(raw), "J allows raw ingredient ground storage")
			check(is_instance_valid(raw) and tutorial.highlight_nodes.has(raw) and tutorial.lesson_body.text.contains("捡回"), "Guide highlights dropped raw food instead of asking for new stock")
			if is_instance_valid(raw):
				actor.global_position = raw.global_position - Vector2(80, 0) - actor.collision_shape.position
				actor.aim_direction = Vector2.RIGHT
				await tap(&"pickup_drop")
			check(actor.get_held_item_id() == Items.VEG_LEAF_ID, "J recovers raw ingredient for continued cutting")
		face(cooker, Vector2.UP if portion == 1 else Vector2.DOWN)
		await tap(&"pickup_drop")
		check(cooker.has_item and not actor.is_holding_item(), "J input inserts food from upper/lower edge")
		await tap(&"interact")
		await tap(&"pickup_drop")
		check(not actor.is_holding_item() and cooker.processing_active, "J cannot withdraw partially cut ingredient")
		for press in range(20):
			if not cooker.processing_active: break
			await tap(&"interact")
		check(cooker.item_process_state == Items.PROCESS_STATE_CUT and not actor.is_holding_item(), "K taps finish food without auto pickup")
		await tap(&"pickup_drop")
		check(actor.get_held_item_process_state() == Items.PROCESS_STATE_CUT, "J explicitly retrieves cut result")
		if portion == 0:
			actor.global_position = Vector2(896, 448)
			actor.aim_direction = Vector2.RIGHT
			await tap(&"pickup_drop")
			check(actor.get_held_item_id() == Items.VEG_LEAF_ID and actor.get_held_item_process_state() == Items.PROCESS_STATE_CUT and get_nodes_in_group("loose_items").is_empty(), "J rejects prepared ingredient ground storage without losing food")
		face(assembly)
		await tap(&"pickup_drop")
		check(not actor.is_holding_item(), "J inserts cut food into actual assembly")
	await tap(&"interact")
	check(tutorial._dish_ready(), "K input completes first recipe")
	if not tutorial._dish_ready():
		main.queue_free()
		await process_frame
		quit(1)
		return
	tutorial.advance()
	await frame()
	stop_ticks(main)
	tutorial._next_info_page()
	tutorial._next_info_page()
	var counter: Node = main.get_node("TestServingCounter")
	actor.global_position = counter.global_position + Vector2(112, 0)
	actor.aim_direction = Vector2.LEFT
	tick()
	check(actor.interaction_controller.get_current_interaction_target() == counter, "K focus reaches guest from inside map")
	actor.set_process(true)
	Input.action_press(&"interact")
	for hold_frame in range(80): await physics_frame
	Input.action_release(&"interact")
	await frame()
	actor.set_process(false)
	check(not main.get_node("OrderManager").get_active_orders().is_empty(), "Held K input accepts guest order")
	var sink: Node = main.get_node("PlateSink")
	face(assembly)
	await tap(&"pickup_drop")
	check(actor.get_held_item_id() == Items.DISH_CRISP_PLATE_ID and assembly.clean_plates == 2, "J input directly plates prepared food from stored stock")
	actor.global_position = counter.global_position + Vector2(112, 0)
	actor.aim_direction = Vector2.LEFT
	await tap(&"pickup_drop")
	check(actor.get_held_item_id() == Items.DIRTY_PLATE_ID, "J input serves dish and returns dirty plate")
	# Repeated pause/manual cycles must preserve prior pause state and hand payload.
	for repeat in range(5):
		main.help_settings_panel.open_manual()
		check(paused, "Manual pauses gameplay")
		main.help_settings_panel.close()
		check(not paused and actor.get_held_item_id() == Items.DIRTY_PLATE_ID, "Closing manual restores gameplay and held dish")
	# Holding an action across focus loss must not leave latched movement/attacks.
	Input.action_press(&"move_right")
	Input.action_press(&"primary_attack")
	tick()
	actor.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	actor.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check(not Input.is_action_pressed(&"move_right") and not actor.combat_controller.is_attack_button_held, "Focus loss releases movement and attack charge")
	for action: StringName in InputMap.get_actions(): Input.action_release(action)
	main.queue_free()
	await process_frame
	print("TUTORIAL INPUT PLAYTHROUGH: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
