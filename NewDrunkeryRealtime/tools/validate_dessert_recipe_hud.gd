extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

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
	for frame in range(4): await process_frame

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	var status: Node = main.get_node("RunStatusHud")
	var order_hud: Node = main.get_node("OrderHud")
	var progression: RefCounted = flow.progression_state
	var context: Context = flow.run_context
	context.state = Context.LevelState.WAVE_ACTIVE
	progression.menu_non_drink_ids.append(Items.DISH_QINGMEI_SWEET_BOWL_ID)
	progression._sync_legacy_menu_ids()
	flow._update_run_status_hud()
	await settle()
	check(status.dessert_recipe_card.visible and status.dessert_recipe_id == Items.DISH_QINGMEI_SWEET_BOWL_ID, "Selected dessert appears on the fixed HUD card")
	check(status.dessert_recipe_name.text == Items.get_item_display_name(Items.DISH_QINGMEI_SWEET_BOWL_ID), "Card labels the selected dessert")
	check(status.dessert_recipe_title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and status.dessert_recipe_name.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Dessert title and dish name are centered")
	var selected_card_size: Vector2 = status.dessert_recipe_card.size
	var expected_portions := 0
	for entry: Dictionary in Items.get_display_recipe_for_dish(Items.DISH_QINGMEI_SWEET_BOWL_ID):
		expected_portions += int(entry.get("count", 1))
	var recipe_view: Node = status.dessert_recipe_body.get_child(0)
	check(recipe_view.name == "DessertRecipeIcons" and recipe_view.get_child_count() == expected_portions, "Full ingredient and process recipe is shown (%d portions)" % expected_portions)
	check(status.get_order_strip_right_edge() < status.dessert_recipe_card.get_global_rect().position.x, "Order strip reserves the full dessert-card slot")

	var orders: Array[Dictionary] = []
	for slot in range(1, 6): orders.append(Groups._order("dessert_hud_%d" % slot, slot, Items.DISH_CRISP_PLATE_ID, 120.0))
	order_hud.set_orders(orders)
	await settle()
	check(order_hud.order_cards.size() == 5 and order_hud.order_max_scroll_start == 0, "Five ordinary orders fit at 1920x1080 beside the dessert card")
	for card: Control in order_hud.order_cards.values():
		if card.visible:
			check(card.get_global_rect().end.x <= status.dessert_recipe_card.get_global_rect().position.x, "Customer order never overlaps the dessert recipe card")

	progression.menu_non_drink_ids.erase(Items.DISH_QINGMEI_SWEET_BOWL_ID)
	progression._sync_legacy_menu_ids()
	flow._update_run_status_hud()
	await settle()
	check(status.dessert_recipe_card.visible and status.dessert_recipe_id == &"" and status.dessert_recipe_name.text == "无", "No-dessert menu only displays none below the title")
	check(not status.dessert_recipe_icon.visible and not status.dessert_recipe_body.visible and status.dessert_recipe_body.get_child_count() == 0, "Empty card hides dish icon and recipe without extra explanatory text")
	check(status.dessert_recipe_card.size.x < selected_card_size.x and status.dessert_recipe_card.size.y < selected_card_size.y, "Empty dessert card shrinks on both axes")

	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	await settle()
	var dessert_rect: Rect2 = status.dessert_recipe_card.get_global_rect()
	check(dessert_rect.position.x >= 0 and dessert_rect.end.x < status.magic_panel.get_global_rect().position.x, "Dessert card remains on-screen and left of magic at smaller resolution")
	for card: Control in order_hud.order_cards.values():
		if card.visible:
			check(card.get_global_rect().end.x <= dessert_rect.position.x, "Narrow layout also keeps visible orders left of dessert")
	print("DESSERT RECIPE HUD: %d checks, %d failures" % [checks, failures.size()])
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
