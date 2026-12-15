extends SceneTree

var main: Node
var tutorial: Node
var actor: Node
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)
func settle() -> void:
	for frame in range(3):
		await process_frame
		await physics_frame

func check_current_props() -> void:
	var expected: Dictionary = {}
	for chapter in range(tutorial.step + 1):
		for name: String in tutorial.LAYOUTS[chapter]:
			if name != "NightMerchant" or tutorial.step == tutorial.SHOP: expected[name] = true
	check(tutorial.lesson_nodes.size() == expected.size() and tutorial.built_lesson_names.size() == expected.size(), "Chapter %d retains exactly its cumulative facilities" % (tutorial.step + 1))
	for name: String in tutorial.CONTINUOUS_LAYOUT:
		check(is_instance_valid(main.get_node_or_null(name)) == expected.has(name), "Chapter %d presence matches introduction: %s" % [tutorial.step + 1, name])
	for target: Node2D in tutorial.highlight_nodes:
		check(is_instance_valid(target) and target.is_inside_tree(), "Backward navigation does not retain a freed highlight")
	check(is_instance_valid(tutorial.enemy) == (tutorial.step in [tutorial.COMBAT, tutorial.BOSS]), "Only combat/boss lesson retains its practice enemy")
	check(is_instance_valid(tutorial.forage) == (tutorial.step == tutorial.FORAGE), "Only forage lesson retains its gathering point")
	check(main.get_node("LevelFlowController").night_event_controller.npcs.size() == (1 if tutorial.step == tutorial.NIGHT else 0), "Only night lesson retains its event NPC")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 11})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	var cabinet: Node2D = main.get_node("StorageCabinetCrispSprout")
	cabinet.position = Vector2(576, 704)
	cabinet.rotation = PI / 2
	cabinet.set_meta("facility_quarter_turn", 1)
	preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(cabinet)
	for destination in range(10, -1, -1):
		var before: Node2D = main.get_node("StorageCabinetCrispSprout")
		tutorial.previous_button.pressed.emit()
		await settle()
		stop_ticks(main)
		check(tutorial.step == destination, "Previous button moves back exactly one lesson")
		check(main.get_node("StorageCabinetCrispSprout") == before and cabinet.position == Vector2(576, 704) and int(cabinet.get_meta("facility_quarter_turn")) == 1, "Existing cabinet keeps identity, placement and rotation")
		check_current_props()
	check(tutorial.previous_button.disabled, "First lesson disables backward navigation")
	for destination in range(1, 12):
		tutorial.next_button.pressed.emit()
		await settle()
		stop_ticks(main)
		check(tutorial.step == destination, "Forward button reenters next lesson")
		check_current_props()
	# Return while carrying a fixture that belongs only to the later lesson.
	tutorial.step = 3
	tutorial._reset_practice()
	await settle()
	stop_ticks(main)
	var barrel: Node2D = main.get_node("FixedBarrelLeftA")
	check(actor.facility_carry_controller.pick_up(barrel), "Can carry the later lesson's barrel before returning")
	tutorial.previous_button.pressed.emit()
	await settle()
	stop_ticks(main)
	check(not actor.is_carrying_facility() and main.get_node_or_null("FixedBarrelLeftA") == null and main.get_node_or_null("RecipeBook") == null, "Backward navigation clears carried future facility and its book")
	check(not actor.facility_preview_controller.get_hand_preview_root().visible, "Removed facility has no stale carry preview")
	# Facilities purchased during shop practice are also later elements when
	# returning to customer lessons, rather than permanent early-room clutter.
	tutorial.step = tutorial.SHOP
	tutorial._reset_practice()
	await settle()
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	check(flow.purchase_support_facility({"facility_type": &"prep_table"}), "Shop practice can create a purchased facility")
	tutorial._register_purchased_facilities(0)
	check(tutorial.purchased_facilities.size() == 1, "Shop purchase has tracked introduction lesson")
	var purchased: Node = tutorial.purchased_facilities[0]
	tutorial.previous_button.pressed.emit()
	await settle()
	stop_ticks(main)
	check(not is_instance_valid(purchased) and tutorial.purchased_facilities.is_empty() and tutorial.purchased_homes.is_empty(), "Returning before shop removes its purchases and home reservations")
	check_current_props()
	tutorial.next_button.pressed.emit()
	await settle()
	stop_ticks(main)
	check_current_props()
	print("TUTORIAL BACK NAVIGATION: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
