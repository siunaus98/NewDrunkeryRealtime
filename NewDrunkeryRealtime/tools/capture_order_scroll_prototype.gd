extends SceneTree

## Visual-only prototype. Production OrderHud is not changed by this script.
## The real cards stay in one horizontal row; the viewport reveals a sliding window.
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")

const VIEW := Vector2i(1429, 803)
const CARD_GAP := 8.0
const STRIP_LEFT := 18.0
const STRIP_TOP := 0.0
const STRIP_WIDTH := 1060.0
const ARROW_HEIGHT := 26.0
const VISIBLE_CAPACITY := 6

var main: Node
var hud: Node
var status: Node
var canvas: Control
var arrows: Control
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func settle() -> void:
	for _frame: int in range(8): await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func make_arrow(right: bool) -> void:
	var panel := Panel.new()
	panel.size = Vector2(44, ARROW_HEIGHT)
	panel.position = Vector2(STRIP_WIDTH - 52 if right else 8, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("162a28e8")
	style.border_color = Color("d2b66c")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	arrows.add_child(panel)
	var label := Label.new()
	label.text = "›" if right else "‹"
	label.position = Vector2(0, -7)
	label.size = panel.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color("f4dda2"))
	panel.add_child(label)

func clear_arrows() -> void:
	for child: Node in arrows.get_children(): child.queue_free()

func build_orders(count: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if count == 1:
		var one := Groups._order("prototype_one", 1, Items.DRINK_GOLD_ALE_ID, 140)
		one["customer_id"] = "slot:1"
		one["customer_name"] = "索贝"
		one["time_remaining"] = 110.0
		result.append(one)
		return result
	# Order one is Boss to match the current UI reference: Boss, then tables 1–7.
	var boss := Groups.get_boss_special_orders(&"quicksand")[0].duplicate(true)
	boss["target_slot"] = 8
	boss["customer_id"] = "slot:8"
	boss["customer_name"] = "沙海王庭使者"
	boss["special_guest"] = true
	boss["time_remaining"] = 380.0
	result.append(boss)
	var dishes: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_RED_ID, Items.DISH_ROYAL_ROAST_PLATE_ID, Items.DISH_OASIS_HOTPOT_ID, Items.DISH_SUNRISE_BANQUET_ID]
	var names: Array[String] = ["索贝", "哈山", "米娜", "卡里", "索贝", "赛特", "米娜"]
	for index: int in range(7):
		var order := Groups._order("prototype_%d" % (index + 1), index + 1, dishes[index], 140)
		order["customer_id"] = "slot:%d" % (index + 1)
		order["customer_name"] = names[index]
		order["time_remaining"] = 112.0 - float(index * 5)
		result.append(order)
	return result

func preferred_width(card: Control) -> float:
	var count := 1
	for order: Dictionary in card.get_meta("orders"):
		var entries: Array = order.get("recipe_items", [])
		if entries.is_empty(): entries = Items.get_display_recipe_for_dish(StringName(order.get("dish_item_id", &"")))
		var portions := 0
		for entry: Dictionary in entries: portions += maxi(int(entry.get("count", 1)), 1)
		count = maxi(count, portions)
	return 152.0 + minf(float(count - 1), 4.0) * 18.0

func prepare_cards(orders: Array[Dictionary], start: int) -> void:
	hud.set_orders(orders)
	await settle()
	var cards: Array[Control] = []
	for customer_id: String in hud.order_cards:
		var card: Control = hud.order_cards[customer_id]
		cards.append(card)
		card.hide()
	# The production HUD has already grouped and created the exact card artwork.
	# Reflow only the visible slice into one row; no card is moved to a second row.
	var end := mini(start + VISIBLE_CAPACITY, cards.size())
	var visible_cards: Array[Control] = []
	var total_preferred := 0.0
	for index: int in range(start, end):
		var width := preferred_width(cards[index])
		cards[index].set_meta("prototype_preferred_width", width)
		total_preferred += width
		visible_cards.append(cards[index])
	var available := STRIP_WIDTH - CARD_GAP * float(maxi(visible_cards.size() - 1, 0))
	var width_scale := minf(1.0, available / maxf(total_preferred, 1.0))
	var x := 0.0
	var row_height := 0.0
	for card: Control in visible_cards:
		var width := float(card.get_meta("prototype_preferred_width")) * width_scale
		var height: float = hud._layout_card_contents(card, width)
		card.position = Vector2(x, STRIP_TOP)
		card.size = Vector2(width, height)
		card.show()
		x += width + CARD_GAP
		row_height = maxf(row_height, height)
	hud.cards_root.position = Vector2(STRIP_LEFT, 0)
	hud.cards_root.size = Vector2(STRIP_WIDTH, row_height + ARROW_HEIGHT + 8.0)
	hud.cards_root.clip_contents = true
	clear_arrows()
	if orders.size() > VISIBLE_CAPACITY:
		if start > 0: make_arrow(false)
		if end < cards.size(): make_arrow(true)
	check(visible_cards.size() == mini(VISIBLE_CAPACITY, orders.size() - start), "Only the current horizontal order window is visible")

func capture(filename: String) -> void:
	await settle()
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://_artifact_work/%s.png" % filename) == OK, "Saved " + filename)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work"))
	root.size = VIEW
	root.content_scale_size = VIEW
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	hud = main.get_node("OrderHud")
	status = main.get_node("RunStatusHud")
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.toast_layer.hide()
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	status.set_status_visible(true)
	status.set_gold(268)
	status.set_magic(8, 14)
	status.set_reputation(82, 100, false)
	status._layout_ui()
	# Keep production meters visible and fixed; hide only the old strip's own card layout.
	hud.cards_root.clip_contents = true
	arrows = Control.new()
	arrows.position = Vector2(STRIP_LEFT, 0)
	arrows.size = Vector2(STRIP_WIDTH, 28)
	arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arrow_layer := CanvasLayer.new()
	arrow_layer.layer = 32
	root.add_child(arrow_layer)
	arrow_layer.add_child(arrows)
	var one := build_orders(1)
	await prepare_cards(one, 0)
	await capture("order_scroll_prototype_one")
	var all := build_orders(8)
	for start: int in [0, 1, 2]:
		await prepare_cards(all, start)
		await capture("order_scroll_prototype_%d_to_%d" % [start + 1, mini(start + VISIBLE_CAPACITY, all.size())])
	main.queue_free()
	await process_frame
	print("ORDER SCROLL PROTOTYPE: %d failures" % errors.size())
	quit(0 if errors.is_empty() else 1)
