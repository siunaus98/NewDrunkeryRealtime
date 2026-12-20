extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Small = preload("res://Scripts/Player/SmallSkillDefs.gd")
const Big = preload("res://Scripts/Player/BigSkillDefs.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var flow: Node
var hud: Node
var status: Node

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5): await process_frame

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func capture(filename: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://_artifact_work/batch2_%s.png" % filename)

func make_order(slot: int, dish: StringName, boss: bool = false) -> Dictionary:
	var order := Groups._order("batch2_%d" % slot, slot, dish, 120)
	order["customer_id"] = "slot:%d" % slot
	order["time_remaining"] = 80.0
	if boss:
		order.merge({"special_guest": true, "customer_order_index": 2, "customer_order_total": 3, "customer_orders_remaining": 1, "customer_name": "沙海宴会评审"}, true)
	return order

func inspect_cards(expanded: bool) -> void:
	var row_y := -1.0
	var previous := Rect2()
	check(hud.order_cards.size() == 8, "Eight orders remain visible including the Boss")
	for card: Control in hud.order_cards.values():
		var rect := card.get_global_rect()
		if row_y < 0: row_y = rect.position.y
		check(is_equal_approx(rect.position.y, row_y) and is_zero_approx(row_y), "Full eight-card row stays flush against screen top")
		check(root.get_visible_rect().encloses(rect), "Order card fits viewport")
		check(not previous.intersects(rect), "Adjacent orders never overlap")
		previous = rect
		for exclusion: Rect2 in status.get_order_exclusion_rects():
			check(not exclusion.intersects(rect), "Clock, Boss bar and resource meters clear every order")
		var slot: int = card.get_meta("orders")[0].target_slot
		check(card.get_node("Window").visible and card.get_node("Window").text.contains("#%d" % slot), "Table number remains visible in both modes")
		check(card.get_node("CustomerName").visible and not card.get_node("CustomerName").text.is_empty(), "Customer retains a readable name")
		check(card.get_node("CompactDishes").visible == not expanded, "Collapsed card shows actual dish icons")
		check(card.get_node("PatienceBarFrame").size.x > 40 and rect.encloses(card.get_node("PatienceBarFrame").get_global_rect()), "Patience stays inside its own card")
		if not expanded: continue
		for row: Control in card.get_node("Dishes").get_children():
			check(rect.encloses(row.get_node("DishIcon").get_global_rect()), "Dish artwork fits card")
			var recipes: Control = row.get_node("RecipeIconsRow")
			var count := 0
			for entry: Dictionary in card.get_meta("orders")[0].recipe_items: count += maxi(int(entry.get("count", 1)), 1)
			check(recipes.get_child_count() == count, "No ingredient portion disappears in a full row")
			for panel: Control in recipes.get_children():
				check(rect.encloses(panel.get_global_rect()), "All recipe cells fit vertically and horizontally")
				check(not panel.get_global_rect().intersects(card.get_node("PatienceBarFrame").get_global_rect()), "Recipe cannot collide with patience bar")
				check(panel.get_global_rect().encloses(panel.get_node("IngredientIcon").get_global_rect()), "Ingredient artwork stays centered within recipe cell")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	paused = false
	flow = main.get_node("LevelFlowController")
	hud = main.get_node("OrderHud")
	status = main.get_node("RunStatusHud")
	flow.input_release_guard_active = false
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.hide_toast()
	flow.order_manager.clear_orders()
	status.set_status_visible(true)
	status.set_day_clock(134, 240, 60, "营业")
	var dishes: Array[StringName] = [Items.DRINK_OASIS_WINE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_RED_ID, Items.DISH_CRISP_PLATE_ID, Items.DRINK_GOLD_ALE_ID, Items.DISH_RED_ID, Items.DISH_CRISP_PLATE_ID]
	var most_complex: StringName = dishes[0]
	var most := 0
	for dish: StringName in Items.get_all_dish_ids():
		var count := 0
		for entry: Dictionary in Items.get_display_recipe_for_dish(dish): count += maxi(int(entry.get("count", 1)), 1)
		if count > most:
			most_complex = dish
			most = count
	for viewport: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = viewport
		root.content_scale_size = viewport
		await settle()
		var meter_rects: Array[Rect2] = []
		for meter: Control in [status.magic_panel, status.day_clock, status.reputation_panel]:
			meter_rects.append(meter.get_global_rect())
			check(is_equal_approx(meter.global_position.y, 12.0), "Right meters stay twelve pixels from the top")
		for worst in [false, true]:
			var orders: Array[Dictionary] = []
			for slot in range(1, 9): orders.append(make_order(slot, most_complex if worst else dishes[slot - 1], slot == 8))
			hud.set_orders(orders)
			status.boss_panel.show()
			status.boss_name_label.text = "沙冠巨虫"
			status.boss_health_bar.set_health(8000, 24000)
			for expanded in [true, false]:
				hud.set_visibility_mode(expanded, true)
				await settle()
				inspect_cards(expanded)
				var index := 0
				for meter: Control in [status.magic_panel, status.day_clock, status.reputation_panel]:
					check(meter.get_global_rect() == meter_rects[index], "Order contents and TAB never move or resize right meters")
					index += 1
				if not worst:
					check(hud.order_cards["slot:1"].size.x < hud.order_cards["slot:4"].size.x, "Simple drinks use less width than complex dishes")
				await capture("orders_%d_%s_%s" % [viewport.x, "worst" if worst else "mixed", "expanded" if expanded else "collapsed"])
			var node_id: int = hud.order_cards["slot:1"].get_instance_id()
			hud._on_customer_progress_changed("slot:1", 20, 100, false)
			check(hud.order_cards["slot:1"].get_instance_id() == node_id and is_equal_approx(float(hud.order_cards["slot:1"].get_meta("patience_ratio")), .2), "Countdown updates preserve card identity")
	# Every authored recipe, including all Boss mains, fits the eight-card layout.
	for dish: StringName in Items.get_all_dish_ids():
		var orders: Array[Dictionary] = []
		for slot in range(1, 9): orders.append(make_order(slot, dish, slot == 8))
		hud.set_orders(orders)
		hud.set_visibility_mode(true, true)
		var card: Control = hud.order_cards["slot:8"]
		for panel: Control in card.get_node("Dishes").get_child(0).get_node("RecipeIconsRow").get_children():
			check(card.get_global_rect().encloses(panel.get_global_rect()), "Eight copies of %s retain full recipe" % dish)
	await test_table_capacity()
	await test_forage()
	await test_upgrade_costs()
	main.queue_free()
	await process_frame
	print("SECOND BATCH HUD: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func test_table_capacity() -> void:
	flow.progression_state.day_index = 6
	flow._sync_serving_counters_to_day()
	var counters: Dictionary = {}
	for counter: Node in get_nodes_in_group("serving_counters"):
		counters[int(counter.slot_number_offset) + 1] = counter
	check(counters.size() == 8, "Eight unlocked seats map to eight real serving counters")
	var manager: Node = flow.order_manager
	var player: Node2D = main.get_node("Player")
	for slot in [7, 8]:
		manager.set_orders([make_order(slot, Items.DRINK_OASIS_WINE_ID)])
		var counter: Node2D = counters[slot]
		player.global_position = counter.global_position + Vector2(-144, 0)
		player.aim_direction = Vector2.RIGHT
		await physics_frame
		await physics_frame
		var focus: Dictionary = counter.evaluate_pickup_drop_focus(player, player.get_sort_origin(), Vector2.RIGHT, counter.get_player_interaction_radius(), deg_to_rad(32))
		check(not focus.is_empty(), "Table %d is reachable from the kitchen side" % slot)
		check(counters[slot].visible and manager.take_order_at_slot(slot), "Table %d is visible and accepts orders" % slot)
		manager.complete_current_order(slot, true, "batch2_%d" % slot)
		check(manager.get_active_orders().is_empty(), "Table %d order can be served normally" % slot)
	player.teleport_to_safe_position(main.get_node("PrototypeMap").get_region_bounds(&"kitchen").get_center())
	manager.clear_orders()
	hud.clear_orders()
	status.boss_panel.hide()

func test_forage() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var point: Node = load("res://Scenes/Forage/forage_point.tscn").instantiate()
	main.add_child(point)
	stop(point)
	var player: Node2D = main.get_node("Player")
	point.global_position = player.global_position
	point.storage_manager = flow.storage_manager
	point.active_player = player
	var forage_ids: Array[StringName] = [Items.VEG_LEAF_ID, Items.RICE_ID, Items.EGG_ID, Items.TOFU_ID]
	point.forage_item_ids = forage_ids
	point._build_options()
	for option: Dictionary in point.active_options:
		var id: StringName = option.item_id
		check(point.stock_labels[id].text == str(flow.storage_manager.get_stock(id)), "Forage option shows matching current inventory")
		flow.storage_manager.add_stock(id, 7)
		check(point.stock_labels[id].text == str(flow.storage_manager.get_stock(id)), "Open forage options respond immediately to inventory changes")
		flow.storage_manager.consume_stock(id, 1)
		check(point.stock_labels[id].text == str(flow.storage_manager.get_stock(id)), "Forage stock also updates after consumption")
	await capture("forage_stock")
	point._clear_options()
	check(point.stock_labels.is_empty() and not flow.storage_manager.inventory_changed.is_connected(point._on_option_stock_changed), "Closing forage releases stock labels and subscriptions")
	point.queue_free()

func test_upgrade_costs() -> void:
	flow.overlay_controller.set_layout_mode(true)
	flow.overlay_controller.set_overlay_visible(true)
	var controller: Node = flow.skill_upgrade_select_controller
	for kind: StringName in [&"small", &"big"]:
		controller.kind = kind
		controller.options = Small.get_options() if kind == &"small" else Big.get_options()
		for option: Dictionary in controller.options.duplicate():
			var single_option: Array[Dictionary] = [option]
			controller.options = single_option
			controller.refresh_cards()
			await settle()
			var cost_row: Control = controller.card_panels[0].find_child("UpgradeCost", true, false)
			check(cost_row != null and cost_row.get_child(0).texture != null, "Every upgrade has a cost resource icon")
			var expected := str(int(option.cost)) if kind == &"small" else "100%"
			check(cost_row.get_node("Amount").text == expected, "Upgrade cost matches actual runtime variant: %s" % option.id)
		controller.options = (Small.get_options() if kind == &"small" else Big.get_options()).slice(1, 4)
		controller.refresh_cards()
		await capture("upgrade_" + String(kind))
