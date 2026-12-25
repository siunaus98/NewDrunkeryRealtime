extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var cards_added: int = 0

func _capture(image_name: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args():
		return
	# Isolate HUD layout from the serving counters' separate screen-edge arrows.
	var hidden_layers: Array[CanvasLayer] = []
	for counter: Node in get_nodes_in_group("serving_counters"):
		var edge: CanvasLayer = counter.screen_edge_prompt_layer
		if is_instance_valid(edge) and edge.visible:
			edge.hide()
			hidden_layers.append(edge)
	for frame in range(3):
		await process_frame
		RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("res://../_artifact_work/order_hud_20261126/%s.png" % image_name)
	for edge: CanvasLayer in hidden_layers:
		edge.show()

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func _stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		_stop_ticks(child)

func _fixture(id: String, slot: int) -> Dictionary:
	return {"order_id": id, "target_slot": slot, "customer_name": "HUD regression", "dish_item_id": Items.DISH_CRISP_PLATE_ID, "patience_duration": 120.0}

func _on_card_added(_node: Node) -> void:
	cards_added += 1

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	_stop_ticks(main)
	paused = false
	var manager: Node = main.get_node("OrderManager")
	var hud: Node = main.get_node("OrderHud")
	main.get_node("LevelFlowController").run_context.state = Context.LevelState.OUT_OF_LEVEL
	main.get_node("LevelFlowController").overlay_controller.set_transition_visible(false)
	main.get_node("LevelFlowController")._set_overlay_visible(false)
	manager.clear_orders()
	hud.cards_root.child_entered_tree.connect(_on_card_added)
	_check(hud.get_node_or_null("MarginContainer") == null, "HUD scene must not retain the unused hidden card template.")
	hud.set_visibility_mode(false)
	await create_timer(0.25).timeout
	_check(hud.can_toggle_visibility_mode(), "Toggling an empty HUD must never leave visibility locked.")
	hud.set_visibility_mode(true, true)

	manager.set_orders(Groups.get_boss_special_orders(&"scarab"))
	_check(hud.order_cards.size() == 1, "Unaccepted boss courses must produce exactly one reminder card.")
	if hud.order_cards.size() == 1:
		var reminder: Panel = hud.order_cards.values()[0]
		_check(reminder.has_node("AcceptPrompt") and reminder.get_node("Dishes").get_child_count() == 0, "Boss reminder must show acceptance prompt without exposing recipes.")
		manager._process(Groups.SPECIAL_GUEST_TAKE_DURATION * 0.25)
		var bar: ColorRect = reminder.get_node("PatienceBarFrame/PatienceBarFill")
		_check(is_equal_approx(bar.size.x / reminder.get_node("PatienceBarFrame").size.x, 0.75), "Boss reminder must display the live acceptance countdown.")
		_check(reminder.get_node("WaitingTable").text == "桌1", "Waiting Boss reminder shows its serving table")
	await _capture("boss_waiting")
	cards_added = 0
	manager.take_order_at_slot(1)
	_check(cards_added == 1, "Accepting a customer must create its card once, despite paired manager signals.")
	var boss_card: Panel = hud.order_cards.get("slot:1")
	if boss_card != null:
		_check(not boss_card.has_node("AcceptPrompt") and boss_card.get_node("Dishes").get_child_count() == 1, "Acceptance reveals only the boss's current course.")
		# Boss courses now start with a small plate. Probe an explicit drink
		# recipe rather than assuming that the first boss course is a drink.
		var drink_recipe := Control.new()
		drink_recipe.size = Vector2(200, 78)
		drink_recipe.set_meta("dish_id", Items.DRINK_GOLD_ALE_ID)
		hud._rebuild_recipe_icons(drink_recipe, Items.get_display_recipe_for_dish(Items.DRINK_GOLD_ALE_ID))
		var has_brew_source := false
		for panel: Node in drink_recipe.get_children():
			has_brew_source = has_brew_source or (not panel.has_node("DrinkIcon") and panel.has_node("IngredientIcon/BrewBadge") and int(panel.get_meta("slot_span", 1)) == 1)
		_check(has_brew_source, "A standalone drink shows its brewing source without duplicating the dish icon")
		drink_recipe.free()
		await _capture("boss_accepted")
		var boss_id := boss_card.get_instance_id()
		hud.set_visibility_mode(false)
		var animation: Tween = hud.relayout_tween
		cards_added = 0
		manager.add_orders([_fixture("ordinary", 2)])
		_check(cards_added == 0 and hud.order_cards["slot:1"].get_instance_id() == boss_id, "An unrelated waiting customer must not recreate the boss card.")
		_check(hud.relayout_tween == animation and hud.is_transitioning_visibility, "Unchanged order snapshots must not interrupt the visibility animation.")
		await create_timer(0.25).timeout
		_check(hud.can_toggle_visibility_mode(), "A nonempty HUD animation must unlock after completion.")
		animation = null
		cards_added = 0
		manager.take_order_at_slot(2)
		_check(cards_added == 1 and hud.order_cards["slot:1"].get_instance_id() == boss_id, "Accepting another customer creates only that customer's card.")
		var ordinary_id: int = hud.order_cards["slot:2"].get_instance_id()
		cards_added = 0
		manager.complete_current_order(1, true, "BOSS-01")
		_check(cards_added == 1 and hud.order_cards["slot:2"].get_instance_id() == ordinary_id, "Serving the boss replaces only its current-course card, once.")
		var next_card: Panel = hud.order_cards["slot:1"]
		_check(next_card.get_node("Dishes").get_child_count() == 1 and next_card.get_node("Window").text.contains("2/"), "Serving promotes one next course and updates its sequence label.")
		cards_added = 0
		manager.restore_all_active_order_patience_fraction(0.1)
		_check(cards_added == 0, "Timer-only snapshot updates must not recreate any card.")
		for index in range(60):
			manager._process(0.1)
		_check(cards_added == 0, "Countdown ticks must not create cards.")

	var elite_a := _fixture("elite-a", 3)
	var elite_b := _fixture("elite-b", 3)
	for order: Dictionary in [elite_a, elite_b]:
		order["elite_customer"] = true
		order["customer_order_total"] = 2
	elite_a["customer_order_index"] = 0
	elite_b["customer_order_index"] = 1
	manager.set_orders([elite_a, elite_b])
	_check(hud.order_cards.size() == 1, "Unaccepted elite courses must produce exactly one reminder.")
	if hud.order_cards.size() == 1:
		_check(hud.order_cards["slot:3"].has_node("AcceptPrompt"), "Elite reminder must include an acceptance prompt.")
		hud.set_visibility_mode(false, true)
		_check(not hud.order_cards["slot:3"].get_node("AcceptPrompt").visible, "Collapsed reminders must not draw acceptance text outside their compact card.")
		await _capture("elite_collapsed")
		hud.set_visibility_mode(true, true)
	manager.take_order_at_slot(3)
	_check(hud.order_cards.size() == 1 and hud.order_cards["slot:3"].get_node("Dishes").get_child_count() == 1, "An accepted elite displays one course and hides future courses.")
	manager.clear_orders()
	await process_frame
	_check(hud.order_cards.is_empty() and hud.cards_root.get_child_count() == 0, "Clear must release all live and retired cards.")
	main.queue_free()
	await process_frame
	print("Order HUD regression: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
