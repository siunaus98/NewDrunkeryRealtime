extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial":true})
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(5): await process_frame
	paused = false
	stop_ticks(main)
	var tutorial: Node = main.get_node("TutorialController")
	var manager: Node = main.get_node("OrderManager")
	var hud: Node = main.get_node("OrderHud")
	for chapter: int in [1, 3, 4, 5, tutorial.BOSS]:
		tutorial.step = chapter
		tutorial._reset_practice()
		for frame in range(2): await process_frame
		stop_ticks(main)
		if chapter == tutorial.BOSS: tutorial._on_phantom_defeated(tutorial.enemy, Items.SANDWORM_CORE_ID, 1, Vector2(896,330))
		check(not manager.get_waiting_orders().is_empty(), "Tutorial guest waits for acceptance in chapter " + str(chapter))
		for expanded: bool in [true, false, true]:
			hud.set_visibility_mode(expanded, true)
			check(hud.order_cards.is_empty(), "No unaccepted dish or recipe shown, including TAB collapse")
		check(not manager.process_take_order_at_slot(1, 0.01, main.player) or manager.get_active_orders().is_empty(), "Starting acceptance cannot reveal order early")
		check(hud.order_cards.is_empty(), "Incomplete acceptance still hides order")
		check(manager.take_order_at_slot(1, main.player), "Guest can be accepted normally")
		check(hud.order_cards.size() == 1, "Acceptance reveals one customer card")
		var card: Panel = hud.order_cards.values()[0]
		check(card.get_node("Dishes").get_child_count() == 1 and not card.has_node("AcceptPrompt"), "Accepted current dish and recipe appear")
		check(not card.get_node("Dishes").get_child(0).get_node("RecipeIconsRow").get_children().is_empty(), "Accepted recipe has ingredient icons")
		if chapter in [5, tutorial.BOSS]:
			var first: Dictionary = manager.get_active_orders()[0]
			manager.complete_current_order(1, true, first.order_id)
			check(hud.order_cards.size() == 1 and hud.order_cards.values()[0].get_node("Dishes").get_child_count() == 1, "Accepted sequential guest reveals next course without another acceptance")
	main.queue_free()
	await process_frame
	print("TUTORIAL ORDER ACCEPTANCE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
