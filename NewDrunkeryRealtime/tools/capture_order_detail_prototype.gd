extends SceneTree

## Visual-only prototype for the proposed independent order detail area.
## This script does not change production HUD scenes or scripts.
const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")

const VIEW := Vector2i(1920, 1080)
const PANEL_X := 18.0
const PANEL_WIDTH := 1552.0
const SUMMARY_Y := 10.0
const SUMMARY_HEIGHT := 70.0
const DETAIL_Y := 90.0
const DETAIL_HEIGHT := 438.0
const CARD_GAP := 10.0
const PAGE_SIZE := 6

var main: Node
var flow: Node
var overlay: CanvasLayer
var canvas: Control
var order_manager: Node
var status: Node
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func settle() -> void:
	for _frame: int in range(7):
		await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func style_panel(panel: Panel, background: Color, border: Color, width: int = 2) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 6
	panel.add_theme_stylebox_override("panel", style)

func label(parent: Node, text_value: String, position: Vector2, size: Vector2, font_size: int, color: Color = Color.WHITE) -> Label:
	var result := Label.new()
	result.text = text_value
	result.position = position
	result.size = size
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	result.clip_text = true
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result

func icon(parent: Node, texture: Texture2D, position: Vector2, size: Vector2) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.position = position
	result.size = size
	result.custom_minimum_size = Vector2.ZERO
	result.clip_contents = true
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result

func make_summary_card(order: Dictionary, position: Vector2, size: Vector2) -> void:
	var special := bool(order.get("special_guest", false))
	var card := Panel.new()
	card.position = position
	card.size = size
	style_panel(card, Color("5a2931e8") if special else Color("20352fe8"), Color("ff5660") if special else Color("d1ad65"), 2)
	canvas.add_child(card)
	label(card, "#%d" % int(order.get("target_slot", 1)), Vector2(10, 5), Vector2(52, 24), 18)
	label(card, String(order.get("customer_name", "客人")), Vector2(54, 5), Vector2(size.x - 112, 24), 16, Color("ffe6ae") if special else Color("f0f2ed"))
	icon(card, Items.get_item_texture(StringName(order.get("dish_item_id", &""))), Vector2(size.x - 55, 8), Vector2(38, 38))
	var bar := ColorRect.new()
	bar.position = Vector2(10, size.y - 14)
	bar.size = Vector2(size.x - 20, 7)
	bar.color = Color("f04752") if special else Color("65c875")
	card.add_child(bar)

func make_recipe_icon(parent: Control, item_id: StringName, position: Vector2, size: Vector2) -> void:
	var cell := Panel.new()
	cell.position = position
	cell.size = size
	style_panel(cell, Color("0c1719d9"), Color("536b65"), 1)
	parent.add_child(cell)
	icon(cell, Items.get_item_texture(item_id), Vector2(8, 6), Vector2(size.y - 16, size.y - 16))

func make_detail_card(order: Dictionary, position: Vector2, size: Vector2) -> void:
	var special := bool(order.get("special_guest", false))
	var card := Panel.new()
	card.position = position
	card.size = size
	style_panel(card, Color("572c32f4") if special else Color("20322ff2"), Color("ff5660") if special else Color("778d83"), 2)
	card.clip_contents = true
	canvas.add_child(card)
	label(card, "#%d" % int(order.get("target_slot", 1)), Vector2(14, 10), Vector2(58, 28), 22)
	label(card, String(order.get("customer_name", "客人")), Vector2(70, 10), Vector2(size.x - 150, 28), 19, Color("ffe6ae") if special else Color("f2f4ee"))
	var dish_id := StringName(order.get("dish_item_id", &""))
	icon(card, Items.get_item_texture(dish_id), Vector2(16, 46), Vector2(54, 54))
	label(card, Items.get_item_display_name(dish_id), Vector2(82, 49), Vector2(size.x - 100, 28), 18, Color("f9df99"))
	label(card, "当前订单", Vector2(82, 78), Vector2(130, 20), 13, Color("a9b8b0"))
	var recipe_row := Control.new()
	recipe_row.position = Vector2(14, 108)
	recipe_row.size = Vector2(size.x - 28, 52)
	recipe_row.clip_contents = true
	card.add_child(recipe_row)
	var entries: Array = order.get("recipe_items", [])
	if entries.is_empty(): entries = Items.get_display_recipe_for_dish(dish_id)
	var cursor := 0.0
	if Items.is_barrel_drink(dish_id):
		icon(recipe_row, Items.get_item_texture(dish_id), Vector2(cursor, 4), Vector2(44, 44))
		cursor += 48.0
		label(recipe_row, "(", Vector2(cursor, 6), Vector2(14, 32), 21, Color("a9b8b0"))
		cursor += 16.0
		make_recipe_icon(recipe_row, Items.get_barrel_input_item_id(dish_id), Vector2(cursor, 0), Vector2(48, 48))
		cursor += 52.0
		label(recipe_row, ")", Vector2(cursor, 6), Vector2(14, 32), 21, Color("a9b8b0"))
	else:
		for entry: Dictionary in entries:
			var count := maxi(int(entry.get("count", 1)), 1)
			for _copy: int in range(count):
				if cursor + 58.0 > recipe_row.size.x: break
				make_recipe_icon(recipe_row, StringName(entry.get("item_id", &"")), Vector2(cursor, 0), Vector2(48, 48))
				cursor += 52.0
	var patience := ColorRect.new()
	patience.position = Vector2(14, size.y - 18)
	patience.size = Vector2(size.x - 28, 9)
	patience.color = Color("f04752") if special else Color("69cf78")
	card.add_child(patience)

func make_arrow(position: Vector2, right: bool) -> void:
	var arrow := Panel.new()
	arrow.position = position
	arrow.size = Vector2(48, 32)
	style_panel(arrow, Color("1b2b2af2"), Color("d6b467"), 1)
	canvas.add_child(arrow)
	label(arrow, "›" if right else "‹", Vector2(0, -5), Vector2(48, 42), 32, Color("f5df9b"))

func add_header(title: String, subtitle: String) -> void:
	var header := Panel.new()
	header.position = Vector2(PANEL_X, DETAIL_Y)
	header.size = Vector2(PANEL_WIDTH, 38)
	style_panel(header, Color("132423ee"), Color("647d72"), 1)
	canvas.add_child(header)
	label(header, title, Vector2(14, 2), Vector2(170, 32), 18, Color("f2d58a"))
	label(header, subtitle, Vector2(192, 3), Vector2(PANEL_WIDTH - 280, 30), 14, Color("aab8b0"))

func clear_canvas() -> void:
	for child: Node in canvas.get_children():
		child.queue_free()

func render_page(orders: Array[Dictionary], page: int, filename: String) -> void:
	clear_canvas()
	await process_frame
	var count := orders.size()
	var summary_gap := 8.0
	var summary_width := minf(220.0, (PANEL_WIDTH - summary_gap * float(maxi(count - 1, 0))) / float(maxi(count, 1)))
	for index: int in range(count):
		make_summary_card(orders[index], Vector2(PANEL_X + float(index) * (summary_width + summary_gap), SUMMARY_Y), Vector2(summary_width, SUMMARY_HEIGHT))
	var first := page * PAGE_SIZE
	var last := mini(first + PAGE_SIZE, orders.size())
	var page_orders: Array[Dictionary] = []
	for index: int in range(first, last): page_orders.append(orders[index])
	add_header("订单详情", "酒水显示为 成品（酿酒原料） · Q / E 仅在内容超出时翻页")
	var columns := 3 if page_orders.size() > 1 else 1
	var rows := ceili(float(page_orders.size()) / float(columns))
	var grid_y := DETAIL_Y + 48.0
	var grid_height := DETAIL_HEIGHT - 72.0
	var card_width := (PANEL_WIDTH - CARD_GAP * float(columns - 1) - 24.0) / float(columns)
	if page_orders.size() == 1:
		card_width = minf(card_width, 620.0)
	var card_height := minf(186.0, (grid_height - CARD_GAP * float(rows - 1)) / float(maxi(rows, 1)))
	for index: int in range(page_orders.size()):
		var row := index / columns
		var column := index % columns
		make_detail_card(page_orders[index], Vector2(PANEL_X + 12.0 + float(column) * (card_width + CARD_GAP), grid_y + float(row) * (card_height + CARD_GAP)), Vector2(card_width, card_height))
	if orders.size() > PAGE_SIZE:
		var arrow_y := DETAIL_Y + DETAIL_HEIGHT - 28.0
		if page > 0: make_arrow(Vector2(PANEL_X + 12.0, arrow_y), false)
		if last < orders.size(): make_arrow(Vector2(PANEL_X + PANEL_WIDTH - 60.0, arrow_y), true)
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
	flow = main.get_node("LevelFlowController")
	status = main.get_node("RunStatusHud")
	order_manager = main.get_node("OrderManager")
	flow.overlay_controller.overlay_layer.hide()
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.toast_layer.hide()
	flow.run_context.state = preload("res://Scripts/Core/LevelContext.gd").LevelState.WAVE_ACTIVE
	status.set_status_visible(true)
	status._layout_ui()
	main.get_node("OrderHud").hide()
	overlay = CanvasLayer.new()
	overlay.layer = 30
	root.add_child(overlay)
	canvas = Control.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(canvas)
	status.set_gold(268)
	status.set_magic(8, 14)
	status.set_reputation(82, 100, false)
	var one: Array[Dictionary] = [Groups._order("prototype_1", 1, Items.DRINK_GOLD_ALE_ID, 140)]
	one[0]["customer_name"] = "索贝"
	one[0]["customer_id"] = "slot:1"
	one[0]["time_remaining"] = 105.0
	await render_page(one, 0, "order_detail_prototype_one")
	var dishes: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DISH_CRISP_PLATE_ID, Items.DISH_WHITE_PLATE_ID, Items.DISH_RED_ID, Items.DISH_ROYAL_ROAST_PLATE_ID, Items.DISH_OASIS_HOTPOT_ID, Items.DISH_SUNRISE_BANQUET_ID]
	var all_orders: Array[Dictionary] = []
	for slot: int in range(1, 8):
		var order := Groups._order("prototype_%d" % slot, slot, dishes[slot - 1], 140)
		order["customer_name"] = ["索贝", "哈山", "米娜", "卡里", "索贝", "赛特", "米娜"][slot - 1]
		order["customer_id"] = "slot:%d" % slot
		order["time_remaining"] = 110.0 - float(slot) * 4.0
		all_orders.append(order)
	for source: Dictionary in Groups.get_boss_special_orders(&"quicksand"):
		var boss := source.duplicate(true)
		boss["target_slot"] = 8
		boss["customer_id"] = "slot:8"
		all_orders.append(boss)
		break
	await render_page(all_orders, 0, "order_detail_prototype_eight_top")
	await render_page(all_orders, 1, "order_detail_prototype_eight_end")
	clear_canvas()
	await process_frame
	main.queue_free()
	await process_frame
	print("ORDER DETAIL PROTOTYPE: %d failures" % errors.size())
	quit(0 if errors.is_empty() else 1)
