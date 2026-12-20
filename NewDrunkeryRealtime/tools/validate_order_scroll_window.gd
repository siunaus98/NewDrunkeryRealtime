extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for _index in range(6): await process_frame

func make_order(slot: int, dish: StringName) -> Dictionary:
	var order := Groups._order("scroll_%d" % slot, slot, dish, 120.0)
	order["customer_id"] = "slot:%d" % slot
	order["customer_name"] = "客人%d" % slot
	order["day_customer_index"] = slot - 1
	order["time_remaining"] = 100.0
	return order

func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	var hud: Node = main.get_node("OrderHud")
	var status: Node = main.get_node("RunStatusHud")
	status.set_status_visible(true)
	status.set_day_clock(100.0, 240.0, 60.0, "营业")
	var orders: Array[Dictionary] = []
	for slot in range(1, 9): orders.append(make_order(slot, Items.DISH_CRISP_PLATE_ID if slot % 2 else Items.DISH_SUNRISE_BANQUET_ID))
	hud.set_orders(orders)
	hud.set_visibility_mode(true, true)
	await settle()
	check(hud.order_max_scroll_start > 0, "Eight complex orders expose a scroll window")
	check(hud.order_scroll_start == 0, "Initial window starts at the first order")
	check(hud.order_left_arrow.visible == false and hud.order_right_arrow.visible, "Initial window shows only the right arrow")
	var before: int = hud.order_scroll_start
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_E
	check(hud.handle_scroll_input(event), "E is consumed by the order strip")
	await settle()
	check(hud.order_scroll_start == before + 1, "E advances exactly one order")
	check(hud.order_left_arrow.visible and hud.order_right_arrow.visible, "Middle window shows both arrows")
	event.keycode = KEY_Q
	check(hud.handle_scroll_input(event), "Q is consumed by the order strip")
	await settle()
	check(hud.order_scroll_start == before, "Q returns exactly one order")
	for _index in range(20): hud.handle_scroll_input(event)
	await settle()
	check(hud.order_scroll_start == 0, "Q clamps at the first order")
	event.keycode = KEY_E
	for _index in range(20): hud.handle_scroll_input(event)
	await settle()
	check(hud.order_scroll_start == hud.order_max_scroll_start, "E clamps at the final window")
	check(hud.order_right_arrow.visible == false and hud.order_left_arrow.visible, "Final window shows only the left arrow")
	hud.set_visibility_mode(false, true)
	await settle()
	check(hud.order_cards.values().all(func(card: Control) -> bool: return card.get_node("PatienceBarFrame").get_parent() == card), "Patience bars remain inside cards when collapsed")
	main.queue_free()
	await process_frame
	print("ORDER SCROLL WINDOW: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
