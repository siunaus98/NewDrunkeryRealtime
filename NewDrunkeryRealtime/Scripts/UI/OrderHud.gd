extends CanvasLayer

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const LevelRefs = preload("res://Scripts/Core/LevelRefs.gd")

@export var card_size: Vector2 = Vector2(224.0, 288.0)
@export var card_spacing: float = 8.0
@export var card_row_spacing: float = 12.0
@export var screen_margin: Vector2 = Vector2(24.0, 0.0)
@export var relayout_animation_duration: float = 0.18

const ORDER_CARD_HEIGHT := 154.0
const ORDER_CARD_COMPACT_HEIGHT := 94.0
const ORDER_ARROW_GUTTER := 30.0

@onready var cards_root: Control = $CustomerCards

var order_cards: Dictionary = {}
var order_customer_ids: Dictionary = {}
var order_card_content: Dictionary = {}
var order_manager: Node
var hide_unaccepted_orders := false
var is_expanded: bool = true
var is_transitioning_visibility: bool = false
var relayout_tween: Tween
var run_status_hud: Node
var layout_exclusions: Array[Rect2] = []
var layout_viewport_size := Vector2.ZERO
var exclusion_providers: Dictionary = {}
var layout_check_pending: bool = false
const DISPLAY_CAPACITY := 8
var order_display_ids: Array[String] = []
var order_scroll_start: int = 0
var order_scroll_end: int = -1
var order_max_scroll_start: int = 0
var order_left_arrow: Label
var order_right_arrow: Label
var order_effect_skill: RefCounted

func _ready() -> void:
	layer = 30
	var refs := LevelRefs.find_from(self)
	order_manager = refs.get_order_manager() if refs != null else null
	run_status_hud = refs.get_run_status_hud() if refs != null else null
	if not get_viewport().size_changed.is_connected(_queue_layout_check):
		get_viewport().size_changed.connect(_queue_layout_check)
	register_exclusion_provider(run_status_hud)
	_setup_scroll_controls()
	preload("res://Scripts/Input/GameKeys.gd").manager().bindings_changed.connect(_refresh_key_hints)
	if order_manager != null:
		if not order_manager.orders_changed.is_connected(_on_orders_changed):
			order_manager.orders_changed.connect(_on_orders_changed)
		if order_manager.has_signal("customer_progress_changed") and not order_manager.customer_progress_changed.is_connected(_on_customer_progress_changed):
			order_manager.customer_progress_changed.connect(_on_customer_progress_changed)
		_sync_orders(order_manager.get_active_orders())
	call_deferred("_bind_order_effects")

func _bind_order_effects() -> void:
	var refs := LevelRefs.find_from(self)
	var player: Node = refs.get_player() if refs != null else null
	var skills: RefCounted = player.get("skill_controller") if is_instance_valid(player) else null
	if skills == null or skills.divinity == null: return
	order_effect_skill = skills.small
	order_effect_skill.order_effects_changed.connect(_refresh_order_effect_tags)
	_refresh_order_effect_tags()

func _order_effect_tags(orders: Array) -> Array[String]:
	var tags: Array[String] = []
	if order_effect_skill == null: return tags
	for order: Dictionary in orders:
		if bool(order.get("awaiting_acceptance", false)) or bool(order.get("rewards_disabled", false)): continue
		if order_effect_skill.category != &"" and ItemDefinitions.get_item_category(StringName(order.get("dish_item_id", &""))) == order_effect_skill.category:
			if not tags.has("御定加成"): tags.append("御定加成")
		var target: Dictionary = order_effect_skill.reroll_target
		var seconds: int = order_effect_skill.reroll_reward_seconds()
		if seconds > 0 and String(order.get("customer_id", "")) == String(target.get("customer", "")) and int(order.get("day_customer_index", -2)) == int(target.get("visit", -1)):
			var text := "换菜奖励 · %d秒" % seconds
			if not tags.has(text): tags.append(text)
	return tags

func _set_card_effect_tags(card: Panel) -> bool:
	var tags := _order_effect_tags(card.get_meta("orders"))
	var previous: Array = card.get_meta("effect_tags", [])
	if previous == tags: return false
	card.set_meta("effect_tags", tags)
	var column: VBoxContainer = card.get_node("OrderEffectTags")
	for child: Node in column.get_children():
		column.remove_child(child)
		child.queue_free()
	for text: String in tags:
		var tag := Label.new()
		tag.text = text
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.custom_minimum_size.y = 24
		tag.add_theme_font_size_override("font_size", 15)
		tag.add_theme_color_override("font_color", Color("f5d88a"))
		var style := StyleBoxFlat.new()
		style.bg_color = Color("30273b")
		style.set_corner_radius_all(4)
		tag.add_theme_stylebox_override("normal", style)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(tag)
	column.visible = not tags.is_empty()
	# A ticking label does not change card height or interrupt scrolling.
	return previous.size() != tags.size()

func _refresh_order_effect_tags() -> void:
	var changed := false
	for card: Panel in order_cards.values():
		if _set_card_effect_tags(card): changed = true
	if changed: _relayout_cards(true)

func _layout_effect_tags(card: Panel, width: float, base_height: float) -> float:
	var column: VBoxContainer = card.get_node("OrderEffectTags")
	if not column.visible: return base_height
	var height := column.get_combined_minimum_size().y
	column.position = Vector2(10, base_height - 18)
	column.size = Vector2(width - 20, height)
	return base_height + height + 4

func _setup_scroll_controls() -> void:
	# The arrows sit in the two reserved corners of the single order strip.
	# Keeping them outside the cards prevents the first card's name from being
	# covered when a long order list needs one-card-at-a-time scrolling.
	order_left_arrow = Label.new()
	order_left_arrow.name = "OrderLeftArrow"
	order_left_arrow.text = "‹"
	order_left_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	order_left_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	order_left_arrow.add_theme_font_size_override("font_size", 30)
	order_left_arrow.add_theme_color_override("font_color", Color("f5d88a"))
	order_left_arrow.add_theme_color_override("font_outline_color", Color("19151a"))
	order_left_arrow.add_theme_constant_override("outline_size", 6)
	order_left_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order_left_arrow.hide()
	add_child(order_left_arrow)
	order_right_arrow = order_left_arrow.duplicate()
	order_right_arrow.name = "OrderRightArrow"
	order_right_arrow.text = "›"
	order_right_arrow.hide()
	add_child(order_right_arrow)

func _refresh_key_hints() -> void:
	for card: Control in order_cards.values():
		var prompt := card.get_node_or_null("AcceptPrompt") as Label
		if prompt != null:
			prompt.text = preload("res://Scripts/Input/GameKeys.gd").text("K 接单")

func handle_scroll_input(event: InputEvent) -> bool:
	if not visible or get_tree().paused or order_display_ids.is_empty() or order_max_scroll_start <= 0:
		return false
	if not event.is_pressed() or event.is_echo():
		return false
	if event.is_action_pressed("order_previous"):
		_set_order_scroll_start(order_scroll_start - 1)
		return true
	if event.is_action_pressed("order_next"):
		_set_order_scroll_start(order_scroll_start + 1)
		return true
	return false

func _set_order_scroll_start(value: int) -> void:
	var next := clampi(value, 0, maxi(order_display_ids.size() - 1, 0))
	if next == order_scroll_start:
		return
	order_scroll_start = next
	_relayout_cards(false)

func register_exclusion_provider(provider: Node) -> void:
	if not is_instance_valid(provider) or exclusion_providers.has(provider.get_instance_id()):
		return
	var provider_id: int = provider.get_instance_id()
	exclusion_providers[provider_id] = provider
	if not provider.is_connected("order_exclusions_changed", _queue_layout_check):
		provider.connect("order_exclusions_changed", _queue_layout_check)
	var on_exiting: Callable = _unregister_exclusion_provider.bind(provider_id)
	if not provider.tree_exiting.is_connected(on_exiting):
		provider.tree_exiting.connect(on_exiting, CONNECT_ONE_SHOT)
	_queue_layout_check()

func _exit_tree() -> void:
	if order_effect_skill != null and order_effect_skill.order_effects_changed.is_connected(_refresh_order_effect_tags):
		order_effect_skill.order_effects_changed.disconnect(_refresh_order_effect_tags)
	if get_viewport().size_changed.is_connected(_queue_layout_check):
		get_viewport().size_changed.disconnect(_queue_layout_check)
	for provider_id: int in exclusion_providers.keys():
		var provider: Node = exclusion_providers[provider_id]
		if not is_instance_valid(provider):
			continue
		if provider.is_connected("order_exclusions_changed", _queue_layout_check):
			provider.disconnect("order_exclusions_changed", _queue_layout_check)
		var on_exiting: Callable = _unregister_exclusion_provider.bind(provider_id)
		if provider.tree_exiting.is_connected(on_exiting):
			provider.tree_exiting.disconnect(on_exiting)
	exclusion_providers.clear()

func _unregister_exclusion_provider(provider_id: int) -> void:
	var provider: Node = exclusion_providers.get(provider_id)
	if is_instance_valid(provider) and provider.is_connected("order_exclusions_changed", _queue_layout_check):
		provider.disconnect("order_exclusions_changed", _queue_layout_check)
	exclusion_providers.erase(provider_id)
	_queue_layout_check()

func _queue_layout_check() -> void:
	if layout_check_pending:
		return
	layout_check_pending = true
	call_deferred("_flush_layout_check")

func _flush_layout_check() -> void:
	layout_check_pending = false
	if not is_inside_tree():
		return
	var exclusions := _get_layout_exclusions()
	if exclusions != layout_exclusions or layout_viewport_size != get_viewport().get_visible_rect().size:
		_relayout_cards(true)

func _get_layout_exclusions() -> Array[Rect2]:
	var exclusions: Array[Rect2] = []
	for provider: Node in exclusion_providers.values():
		if is_instance_valid(provider) and provider.is_inside_tree():
			exclusions.append_array(provider.get_order_exclusion_rects())
	return exclusions

func clear_current_order() -> void:
	clear_orders()

func clear_orders() -> void:
	_stop_relayout_tween()
	for card: Panel in order_cards.values():
		card.hide()
		card.queue_free()
	order_cards.clear()
	order_customer_ids.clear()
	order_card_content.clear()
	order_display_ids.clear()
	order_scroll_start = 0
	order_scroll_end = -1
	order_left_arrow.hide()
	order_right_arrow.hide()
	if is_instance_valid(run_status_hud) and run_status_hud.has_method("set_order_strip_height"):
		run_status_hud.set_order_strip_height(0.0)

func set_orders(order_list: Array, _wave_number: int = 0) -> void:
	_sync_orders(order_list)

func has_active_order() -> bool:
	return not order_cards.is_empty()

func can_toggle_visibility_mode() -> bool:
	return not is_transitioning_visibility

func toggle_visibility_mode() -> void:
	if can_toggle_visibility_mode():
		set_visibility_mode(not is_expanded)

func set_visibility_mode(expanded: bool, immediate: bool = false) -> void:
	is_expanded = expanded
	_relayout_cards(immediate)

func _on_orders_changed(order_list: Array) -> void:
	_sync_orders(order_list)

func _sync_orders(order_list: Array) -> void:
	# OrderManager publishes orders_changed after every waiting-list mutation too.
	# Handle the final state once, without a second refresh for the paired signal.
	var grouped: Dictionary = {}
	order_customer_ids.clear()
	var visible_orders: Array = order_list.duplicate()
	if order_manager != null and not hide_unaccepted_orders:
		for waiting: Dictionary in order_manager.get_waiting_orders():
			if bool(waiting.get("special_guest", false)) or bool(waiting.get("elite_customer", false)):
				var pending := waiting.duplicate(true)
				pending["awaiting_acceptance"] = true
				visible_orders.append(pending)
	var active_customers: Dictionary = {}
	for order: Variant in order_list:
		if order is Dictionary:
			active_customers[String(order.get("customer_id", ""))] = true
	var filtered: Array = []
	var waiting_customers: Dictionary = {}
	for order: Variant in visible_orders:
		if not order is Dictionary:
			continue
		var customer_id := String(order.get("customer_id", ""))
		var sequential := bool(order.get("special_guest", false)) or bool(order.get("elite_customer", false))
		if bool(order.get("awaiting_acceptance", false)) and sequential:
			if active_customers.has(customer_id) or waiting_customers.has(customer_id):
				continue
			waiting_customers[customer_id] = true
		filtered.append(order)
	visible_orders = filtered
	order_display_ids.clear()
	for order: Variant in visible_orders:
		if not order is Dictionary:
			continue
		var order_id := String(order.get("order_id", ""))
		if order_id.is_empty():
			continue
		var customer_id := String(order.get("customer_id", order_id))
		order_customer_ids[order_id] = customer_id
		if not grouped.has(customer_id):
			grouped[customer_id] = []
		grouped[customer_id].append(order)
		if not order_display_ids.has(customer_id):
			order_display_ids.append(customer_id)
	var layout_changed := false
	# The seating system caps occupied tables at eight. Keep the Boss visible
	# if an external fixture publishes more; this never caps the waiting queue.
	if grouped.size() > DISPLAY_CAPACITY:
		var ids := grouped.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return bool(grouped[a][0].get("special_guest", false)) and not bool(grouped[b][0].get("special_guest", false)))
		for id: String in ids.slice(DISPLAY_CAPACITY): grouped.erase(id)
	order_display_ids = order_display_ids.filter(func(id: String) -> bool: return grouped.has(id))
	order_scroll_start = clampi(order_scroll_start, 0, maxi(order_display_ids.size() - 1, 0))
	for customer_id: String in order_cards.keys():
		if not grouped.has(customer_id):
			_stop_relayout_tween()
			order_cards[customer_id].hide()
			order_cards[customer_id].queue_free()
			order_cards.erase(customer_id)
			order_card_content.erase(customer_id)
			layout_changed = true
	for customer_id: String in grouped:
		var content := _get_card_content(grouped[customer_id])
		if not order_cards.has(customer_id) or order_card_content.get(customer_id) != content:
			_stop_relayout_tween()
			if order_cards.has(customer_id):
				order_cards[customer_id].hide()
				order_cards[customer_id].queue_free()
			order_cards[customer_id] = _create_customer_card(grouped[customer_id])
			order_card_content[customer_id] = content
			layout_changed = true
		else:
			var first: Dictionary = grouped[customer_id][0]
			var waiting := bool(first.get("awaiting_acceptance", false))
			_on_customer_progress_changed(customer_id, float(first.get("order_take_time_remaining" if waiting else "time_remaining", 1.0)), float(first.get("order_take_patience_duration" if waiting else "patience_duration", 1.0)), waiting)
	if layout_changed:
		_relayout_cards(true)

func _get_card_content(orders: Array) -> Array:
	# Compare only fields rendered by the card, excluding clocks and rewards.
	var content: Array = []
	for order: Dictionary in orders:
		var fields: Dictionary = {}
		for key: String in ["order_id", "day_customer_index", "customer_name", "target_slot", "special_guest", "elite_customer", "awaiting_acceptance", "show_recipe_before_acceptance", "customer_order_index", "special_guest_index", "customer_order_total", "special_guest_total", "customer_orders_remaining", "dish_item_id", "dish_name", "recipe_items"]:
			if order.has(key):
				fields[key] = order[key]
		content.append(fields)
	return content.duplicate(true)

func _get_order_number(order: Dictionary) -> int:
	# The daily sequence is deliberately separate from the serving-table number.
	# It is shown as a compact numeral only ("12"), never as a verbose label.
	var sequence := int(order.get("day_customer_index", -1))
	if sequence < 0:
		sequence = int(order.get("special_guest_index", order.get("customer_order_index", 0)))
	return maxi(sequence, 0) + 1

func _create_customer_card(orders: Array) -> Panel:
	var first: Dictionary = orders[0]
	var special := bool(first.get("special_guest", false))
	var elite := bool(first.get("elite_customer", false))
	var waiting := bool(first.get("awaiting_acceptance", false))
	var show_waiting_recipe := bool(first.get("show_recipe_before_acceptance", false))
	var card := Panel.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_meta("special_guest", special)
	var sequential := special or elite
	card.set_meta("sequential", sequential)
	card.set_meta("orders", orders.duplicate(true))
	card.set_meta("expanded_height", 122.0 if waiting and not show_waiting_recipe else (card_size.y + 32 if sequential else card_size.y + float(orders.size() - 1) * 138.0))
	_style_panel(card, Color(0.24, 0.065, 0.07, 0.96) if special else Color(0.12, 0.14, 0.18, 0.94), Color(1.0, 0.25, 0.28) if special else Color(0.95, 0.75, 0.30) if elite else Color(0.65, 0.69, 0.75), 3)
	cards_root.add_child(card)
	var customer_badge := "BOSS" if special else ("精英" if elite else "")
	var customer_name := String(first.get("customer_name", "客人"))
	if customer_name.strip_edges().is_empty(): customer_name = "BOSS客人" if special else "客人"
	if elite and not customer_name.contains("精英"):
		customer_name = "精英·" + customer_name
	_add_label(card, "CustomerName", customer_name, Vector2(14, 8), Vector2(card_size.x - 28, 28), 21)
	card.get_node("CustomerName").tooltip_text = String(first.get("customer_name", "客人"))
	var order_index := maxi(int(first.get("customer_order_index", first.get("special_guest_index", 0))), 0)
	var order_total := maxi(int(first.get("customer_order_total", first.get("special_guest_total", orders.size()))), 1)
	var orders_remaining := maxi(int(first.get("customer_orders_remaining", order_total - order_index)), 0)
	_add_label(card, "Window", str(_get_order_number(first)), Vector2(14, 38), Vector2(card_size.x - 28, 28), 24)
	_add_label(card, "OrderNumber", str(_get_order_number(first)), Vector2(10, 3), Vector2(card_size.x - 20, 27), 22)
	card.get_node("OrderNumber").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.get_node("Window").tooltip_text = "第%d道，剩余%d道" % [order_index + 1, orders_remaining] if sequential else "第%d单" % _get_order_number(first)
	var compact := HBoxContainer.new()
	compact.name = "CompactDishes"
	compact.position = Vector2(14, 38)
	compact.size = Vector2(card_size.x - 28, 40)
	compact.add_theme_constant_override("separation", 6)
	compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(compact)
	_add_label(card, "CompactTable", str(int(first.get("target_slot", 1))), Vector2(10, 60), Vector2(42, 24), 18)
	_add_label(card, "CompactCourse", "", Vector2(card_size.x - 52, 60), Vector2(42, 24), 16)
	card.get_node("CompactTable").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.get_node("CompactCourse").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# A waiting customer has no dish row yet, but the table target is still
	# actionable information. Keep the number in the same left gutter used by
	# accepted dish rows, without adding another verbose label.
	_add_label(card, "WaitingTable", str(int(first.get("target_slot", 1))), Vector2(10, 60), Vector2(42, 28), 18)
	card.get_node("WaitingTable").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.get_node("WaitingTable").visible = waiting
	for order: Dictionary in orders:
		var icon := TextureRect.new()
		icon.texture = ItemDefinitions.get_item_texture(StringName(order.get("dish_item_id", &"")))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(38, 38)
		compact.add_child(icon)
	if special:
		card.get_node("CustomerName").add_theme_color_override("font_color", Color("ffe6ae"))
	if waiting:
		_add_label(card, "AcceptPrompt", preload("res://Scripts/Input/GameKeys.gd").text("K 接单"), Vector2(card_size.x - 96, 38), Vector2(82, 28), 20)
		card.get_node("AcceptPrompt").tooltip_text = preload("res://Scripts/Input/GameKeys.gd").text("按住 K 接单；BOSS 客人超时会损失声望" if special else "按住 K 接单")
	var dishes := Control.new()
	dishes.name = "Dishes"
	dishes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(dishes)
	for index in range(orders.size()):
		if waiting and not show_waiting_recipe: break
		var order: Dictionary = orders[index]
		var dish_id := StringName(order.get("dish_item_id", &""))
		var row := Control.new()
		row.name = "Dish_%s" % String(order.get("order_id", ""))
		row.position = Vector2(12, (74 if sequential else 42) + index * 138)
		row.size = Vector2(card_size.x - 24, 140)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dishes.add_child(row)
		_add_icon(row, "DishIcon", ItemDefinitions.get_item_texture(dish_id), Vector2.ZERO, Vector2(54, 54))
		_add_label(row, "DishName", String(order.get("dish_name", ItemDefinitions.get_item_display_name(dish_id))), Vector2(66, 6), Vector2(row.size.x - 66, 42), 23)
		_add_label(row, "TableLabel", str(int(order.get("target_slot", 1))), Vector2(0, 10), Vector2(42, 32), 20)
		_add_label(row, "CourseLabel", "%d/%d" % [int(order.get("customer_order_index", order.get("special_guest_index", 0))) + 1, maxi(int(order.get("customer_order_total", order.get("special_guest_total", 1))), 1)] if sequential else "", Vector2(row.size.x - 48, 10), Vector2(48, 32), 18)
		var recipe_row := Control.new()
		recipe_row.set_meta("dish_id", dish_id)
		recipe_row.name = "RecipeIconsRow"
		recipe_row.position = Vector2(0, 58)
		recipe_row.size = Vector2(row.size.x, 78)
		recipe_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(recipe_row)
		var ingredients: Array = order.get("recipe_items", [])
		if ingredients.is_empty(): ingredients = ItemDefinitions.get_display_recipe_for_dish(dish_id)
		_rebuild_recipe_icons(recipe_row, ingredients)
	var frame := ColorRect.new()
	frame.name = "PatienceBarFrame"
	frame.color = Color(0.04, 0.05, 0.07)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame)
	var fill := ColorRect.new()
	fill.name = "PatienceBarFill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(fill)
	preload("res://Scripts/UI/BarHudStyle.gd").add_outline(frame)
	card.set_meta("patience_frame", frame)
	card.set_meta("patience_fill", fill)
	var remaining: float = float(first.get("order_take_time_remaining" if waiting else "time_remaining", 1.0))
	var duration: float = float(first.get("order_take_patience_duration" if waiting else "patience_duration", 1.0))
	card.set_meta("patience_ratio", clampf(remaining / maxf(duration, 0.001), 0.0, 1.0))
	var effect_tags := VBoxContainer.new()
	effect_tags.name = "OrderEffectTags"
	effect_tags.add_theme_constant_override("separation", 3)
	effect_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effect_tags.hide()
	card.add_child(effect_tags)
	_set_card_effect_tags(card)
	return card

func _rebuild_recipe_icons(row: Control, recipe_items: Array) -> void:
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()
	# The main dish icon already identifies a basic drink. Its recipe shows
	# only the raw ingredient with a brewing badge, never a duplicate drink.
	var standalone_drink := ItemDefinitions.is_barrel_drink(StringName(row.get_meta("dish_id", &"")))
	var portions: Array[Dictionary] = []
	for entry: Variant in recipe_items:
		if entry is Dictionary:
			for _index in range(maxi(int(entry.get("count", 1)), 1)):
				var portion: Dictionary = entry.duplicate(true)
				var portion_id := StringName(portion.get("item_id", &""))
				if standalone_drink and ItemDefinitions.is_barrel_drink(portion_id):
					portion["item_id"] = ItemDefinitions.get_barrel_input_item_id(portion_id)
					portion["source"] = &"barrel"
				elif StringName(portion.get("source", &"")) == &"barrel" and not standalone_drink:
					var brewed_id := ItemDefinitions.get_barrel_drink_for_input(StringName(portion.get("item_id", &"")))
					if brewed_id != &"": portion["item_id"] = brewed_id
				portions.append(portion)
	row.set_meta("recipe_content_height", 0.0)
	if portions.is_empty():
		return
	var unit_count := 0
	for portion: Dictionary in portions:
		unit_count += 2 if ItemDefinitions.is_barrel_drink(StringName(portion.get("item_id", &""))) else 1
	var unit_width := 58.0
	var minimum_columns := 2 if portions.any(func(entry: Dictionary) -> bool: return ItemDefinitions.is_barrel_drink(StringName(entry.get("item_id", &"")))) else 1
	var columns := maxi(mini(unit_count, floori(row.size.x / unit_width)), minimum_columns)
	var width := row.size.x / float(columns)
	var panel_height := 68.0
	var row_height := 72.0
	var icon_size := minf(width - 10.0, 48.0)
	var unit_cursor := 0
	var row_index := 0
	for entry: Dictionary in portions:
		var drink := ItemDefinitions.is_barrel_drink(StringName(entry.get("item_id", &"")))
		var span := 2 if drink else 1
		if unit_cursor > 0 and unit_cursor + span > columns:
			unit_cursor = 0
			row_index += 1
		var panel := Panel.new()
		panel.position = Vector2(unit_cursor * width, row_index * row_height)
		panel.size = Vector2(width * span - 4, panel_height)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_style_panel(panel, Color(0.07, 0.08, 0.11, 0.9), Color(0.32, 0.36, 0.42), 1)
		row.add_child(panel)
		var item_id := StringName(entry.get("item_id", &""))
		panel.set_meta("item_id", item_id)
		panel.set_meta("slot_span", span)
		var needs_brewing := StringName(entry.get("source", &"")) == &"barrel" or drink
		if drink:
			# Brewing ingredients occupy a double-width recipe slot. The drink
			# remains visible beside its source, so a player can identify the
			# requested wine at a glance instead of reverse-engineering the droplet.
			var paired_size := minf(44.0, (panel.size.x - 28.0) * 0.5)
			var drink_icon := _add_icon(panel, "DrinkIcon", ItemDefinitions.get_item_texture(item_id), Vector2(4, (panel.size.y - paired_size) * 0.5), Vector2.ONE * paired_size)
			drink_icon.tooltip_text = ItemDefinitions.get_item_display_name(item_id)
			var raw_id := ItemDefinitions.get_barrel_input_item_id(item_id)
			var raw_icon := _add_icon(panel, "IngredientIcon", ItemDefinitions.get_item_texture(raw_id), Vector2(panel.size.x - paired_size - 14, (panel.size.y - paired_size) * 0.5), Vector2.ONE * paired_size)
			raw_icon.tooltip_text = ItemDefinitions.get_item_display_name(raw_id)
			_add_label(panel, "OpenBracket", "(", Vector2(raw_icon.position.x - 10, 0), Vector2(10, panel.size.y), 22)
			_add_label(panel, "CloseBracket", ")", Vector2(panel.size.x - 12, 0), Vector2(10, panel.size.y), 22)
			preload("res://Scripts/UI/RecipePresentation.gd").add_brew_badge(raw_icon, minf(16.0, paired_size * .42))
			unit_cursor += span
			continue
		# Keep the ingredient artwork visually centred in the card instead of
		# pinning it to the top edge.  The process badge remains at the bottom.
		var icon := _add_icon(panel, "IngredientIcon", ItemDefinitions.get_item_texture(item_id), Vector2((panel.size.x - icon_size) * 0.5, 3), Vector2.ONE * icon_size)
		icon.tooltip_text = ItemDefinitions.get_item_display_name(item_id)
		if needs_brewing:
			preload("res://Scripts/UI/RecipePresentation.gd").add_brew_badge(icon)
		var state := StringName(entry.get("process_state", &""))
		var texture := ItemDefinitions.get_process_icon_texture(state)
		if texture != null:
			var process_size := 22.0
			var process_y := panel.size.y - process_size - 3.0
			var process_icon := _add_icon(panel, "ProcessIcon", texture, Vector2((panel.size.x - process_size) * 0.5, process_y), Vector2.ONE * process_size)
			process_icon.tooltip_text = ItemDefinitions.get_process_display_name(state)
			process_icon.set_meta("process_state", state)
		unit_cursor += span
	row.set_meta("recipe_content_height", (row_index + 1) * row_height)

func _add_icon(parent: Node, node_name: String, texture: Texture2D, position: Vector2, size: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.name = node_name
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	icon.position = position
	icon.size = size
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(icon)
	return icon

func _add_label(parent: Node, node_name: String, text: String, position: Vector2, size: Vector2, font_size: int) -> void:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = position
	label.size = size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)

func _on_customer_progress_changed(customer_id: String, remaining: float, duration: float, _is_waiting: bool) -> void:
	var card: Panel = order_cards.get(customer_id)
	if card != null:
		card.set_meta("patience_ratio", clampf(remaining / maxf(duration, 0.001), 0.0, 1.0))
		_update_card_progress(card)

func _update_card_progress(card: Panel) -> void:
	var ratio: float = float(card.get_meta("patience_ratio", 1.0))
	var frame: ColorRect = card.get_meta("patience_frame")
	var fill: ColorRect = card.get_meta("patience_fill")
	fill.size = Vector2(frame.size.x * ratio, frame.size.y)
	fill.color = Color(1.0, 0.25, 0.28) if bool(card.get_meta("special_guest", false)) else Color(0.48, 0.86, 0.42) if ratio > 0.75 else Color(0.96, 0.76, 0.28) if ratio > 0.25 else Color(0.92, 0.34, 0.3)

func _portion_count(order: Dictionary) -> int:
	var entries: Array = order.get("recipe_items", [])
	if entries.is_empty(): entries = ItemDefinitions.get_display_recipe_for_dish(StringName(order.get("dish_item_id", &"")))
	var count := 0
	for entry: Dictionary in entries:
		var portions := maxi(int(entry.get("count", 1)), 1)
		count += portions * (2 if ItemDefinitions.is_barrel_drink(StringName(entry.get("item_id", &""))) or StringName(entry.get("source", &"")) == &"barrel" else 1)
	return count

func _preferred_width(card: Panel) -> float:
	var count := 1
	for order: Dictionary in card.get_meta("orders"): count = maxi(count, _portion_count(order))
	return maxf(168.0 if bool(card.get_meta("sequential", false)) else 144.0, 144.0 + minf(count - 1, 4) * 24.0)

func _style_table_badge(label: Label, slot: int) -> void:
	label.text = "桌%d" % slot
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("302115"))
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color("f1cb70")
	badge.border_color = Color("4b3522")
	badge.set_border_width_all(2)
	badge.set_corner_radius_all(5)
	label.add_theme_stylebox_override("normal", badge)

func _layout_card_contents(card: Panel, width: float) -> float:
	var orders: Array = card.get_meta("orders")
	var name_label: Label = card.get_node("CustomerName")
	name_label.position = Vector2(10, 28)
	name_label.size = Vector2(width - 20, 24)
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text = String(orders[0].get("customer_name", "客人"))
	if name_label.text.strip_edges().is_empty(): name_label.text = "BOSS客人" if bool(card.get_meta("special_guest", false)) else "客人"
	if bool(card.get_meta("sequential", false)) and not bool(card.get_meta("special_guest", false)) and not name_label.text.contains("精英"):
		name_label.text = "精英·" + name_label.text
	if bool(card.get_meta("sequential", false)) and not bool(card.get_meta("special_guest", false)) and not name_label.text.contains("精英"):
		name_label.text = "精英·" + name_label.text
	var window: Label = card.get_node("Window")
	window.position = Vector2(10, 3)
	window.size = Vector2(width - 20, 27)
	window.add_theme_font_size_override("font_size", 22)
	window.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var first: Dictionary = orders[0]
	var sequential: bool = card.get_meta("sequential", false)
	var order_number: Label = card.get_node("OrderNumber")
	order_number.position = Vector2(10, 3)
	order_number.size = Vector2(width - 20, 27)
	order_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	order_number.add_theme_font_size_override("font_size", 15)
	order_number.add_theme_color_override("font_color", Color("a5aab4"))
	window.text = "%d/%d" % [int(first.get("customer_order_index", first.get("special_guest_index", 0))) + 1, maxi(int(first.get("customer_order_total", first.get("special_guest_total", 1))), 1)] if sequential else str(_get_order_number(first))
	# The compact daily number is the visual header. Window remains as a
	# compatibility node for existing gameplay diagnostics, but is hidden so it
	# can never duplicate or crowd the number/name rows.
	window.visible = false
	order_number.text = str(_get_order_number(first))
	order_number.visible = true
	var compact: HBoxContainer = card.get_node("CompactDishes")
	compact.position = Vector2(10, 57)
	compact.size = Vector2(width - 20, 40)
	compact.alignment = BoxContainer.ALIGNMENT_CENTER
	var compact_table: Label = card.get_node("CompactTable")
	var compact_course: Label = card.get_node("CompactCourse")
	_style_table_badge(compact_table, int(first.get("target_slot", 1)))
	compact_course.text = "%d/%d" % [int(first.get("customer_order_index", first.get("special_guest_index", 0))) + 1, maxi(int(first.get("customer_order_total", first.get("special_guest_total", 1))), 1)] if sequential else ""
	compact_table.position = Vector2(10, 62)
	compact_table.size = Vector2(44, 28)
	compact_course.position = Vector2(width - 54, 62)
	compact_course.size = Vector2(44, 28)
	compact.position.x = 58
	compact.size.x = width - 112
	compact_table.visible = not is_expanded
	compact_course.visible = not is_expanded and sequential
	for child: Control in compact.get_children():
		if child is TextureRect: child.custom_minimum_size = Vector2(34, 34)
	var accept: Label = card.get_node_or_null("AcceptPrompt")
	if accept != null:
		var waiting_table: Label = card.get_node("WaitingTable")
		_style_table_badge(waiting_table, int(first.get("target_slot", 1)))
		waiting_table.size = Vector2(44, 28)
		waiting_table.visible = bool(orders[0].get("awaiting_acceptance", false)) and is_expanded
		accept.position = Vector2(62 if waiting_table.visible else 10, 60)
		accept.size = Vector2(width - (72 if waiting_table.visible else 20), 28)
		accept.visible = is_expanded
	var dishes: Control = card.get_node("Dishes")
	dishes.visible = is_expanded
	compact.visible = not is_expanded
	if not is_expanded: return _layout_effect_tags(card, width, 116.0)
	var cursor := 56.0
	for row: Control in dishes.get_children():
		row.position = Vector2(10, cursor)
		row.size.x = width - 20
		var icon: Control = row.get_node("DishIcon")
		icon.position = Vector2(maxf((row.size.x - 52) * .5, 48), 0)
		icon.size = Vector2(52, 52)
		var dish_name: Label = row.get_node("DishName")
		dish_name.hide()
		icon.tooltip_text = dish_name.text
		var table_label: Label = row.get_node("TableLabel")
		table_label.position = Vector2(0, 10)
		table_label.size = Vector2(44, 32)
		_style_table_badge(table_label, int(orders[dishes.get_children().find(row)].get("target_slot", 1)))
		var course_label: Label = row.get_node("CourseLabel")
		course_label.position = Vector2(row.size.x - 44, 10)
		course_label.size = Vector2(44, 32)
		course_label.text = "%d/%d" % [int(orders[dishes.get_children().find(row)].get("customer_order_index", orders[dishes.get_children().find(row)].get("special_guest_index", 0))) + 1, maxi(int(orders[dishes.get_children().find(row)].get("customer_order_total", orders[dishes.get_children().find(row)].get("special_guest_total", 1))), 1)] if sequential else ""
		course_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var recipes: Control = row.get_node("RecipeIconsRow")
		recipes.position = Vector2(0, 56)
		recipes.size.x = row.size.x
		var order: Dictionary = orders[dishes.get_children().find(row)]
		var entries: Array = order.get("recipe_items", [])
		if entries.is_empty(): entries = ItemDefinitions.get_display_recipe_for_dish(StringName(order.get("dish_item_id", &"")))
		_rebuild_recipe_icons(recipes, entries)
		var recipe_height: float = recipes.get_meta("recipe_content_height", 0.0)
		recipes.size.y = recipe_height
		row.size.y = 56 + recipe_height
		cursor += row.size.y + 8
	return _layout_effect_tags(card, width, maxf(cursor + 16, 100.0))

func _relayout_cards(immediate: bool = true) -> void:
	_stop_relayout_tween()
	var animate := not immediate and relayout_animation_duration > 0.0 and not order_cards.is_empty()
	if animate:
		is_transitioning_visibility = true
		relayout_tween = create_tween().set_parallel(true)
	# Eight cards share the top edge to the left of the fixed resource meters.
	# Other overlays (tutorial actions) can move this single row down.
	cards_root.position = Vector2(screen_margin.x, 0.0)
	layout_viewport_size = get_viewport().get_visible_rect().size
	var right_edge := layout_viewport_size.x - screen_margin.x
	if is_instance_valid(run_status_hud) and run_status_hud.visible:
		right_edge = minf(right_edge, run_status_hud.get_order_strip_right_edge())
	var available := maxf(right_edge - screen_margin.x, 1)
	var all_cards: Array[Panel] = []
	for customer_id: String in order_display_ids:
		if order_cards.has(customer_id): all_cards.append(order_cards[customer_id])
	var widths: Array[float] = []
	for card: Panel in all_cards: widths.append(_preferred_width(card))
	var total_preferred := 0.0
	for width: float in widths: total_preferred += width
	var needs_scroll := total_preferred + card_spacing * maxi(widths.size() - 1, 0) > available
	var content_available := maxf(available - (ORDER_ARROW_GUTTER * 2.0 if needs_scroll else 0.0), 1.0)
	var visible_indices: Array[int] = []
	if not needs_scroll:
		order_scroll_start = 0
		order_max_scroll_start = 0
		for index in range(all_cards.size()): visible_indices.append(index)
	else:
		# Determine a stable one-card-at-a-time window from the first card set.
		var first_end := 0
		var used := 0.0
		for index in range(widths.size()):
			var next_used := used + widths[index] + (card_spacing if first_end > 0 else 0.0)
			if first_end > 0 and next_used > content_available: break
			if first_end == 0 and widths[index] > content_available: break
			used = next_used
			first_end += 1
		var capacity := maxi(first_end, 1)
		order_max_scroll_start = maxi(all_cards.size() - capacity, 0)
		order_scroll_start = clampi(order_scroll_start, 0, order_max_scroll_start)
		var end_index := order_scroll_start
		used = 0.0
		while end_index < all_cards.size():
			var next_used := used + widths[end_index] + (card_spacing if end_index > order_scroll_start else 0.0)
			if end_index > order_scroll_start and next_used > content_available: break
			used = next_used
			visible_indices.append(end_index)
			end_index += 1
		order_scroll_end = end_index - 1
	var x: float = ORDER_ARROW_GUTTER if needs_scroll else 0.0
	var y: float = 0.0
	var visible_total := 0.0
	for index: int in visible_indices: visible_total += widths[index]
	visible_total += card_spacing * maxi(visible_indices.size() - 1, 0)
	var ratio := minf(content_available / maxf(visible_total, 1.0), 1.0)
	var strip_height := 0.0
	for index in range(all_cards.size()):
		var card: Panel = all_cards[index]
		if not visible_indices.has(index):
			# Keep the card's internal geometry valid for TAB/resize checks while
			# removing its hit/render rect from the active strip.
			var hidden_width := widths[index] * ratio
			var hidden_height := _layout_card_contents(card, hidden_width)
			card.size = Vector2(hidden_width, hidden_height)
			card.position = Vector2(-10000.0 - float(index) * 4.0, -10000.0)
			card.hide()
			continue
		var width := widths[index] * ratio
		var height := _layout_card_contents(card, width)
		card.size = Vector2(width, height)
		card.show()
		strip_height = maxf(strip_height, height)
	order_left_arrow.visible = needs_scroll and order_scroll_start > 0
	order_right_arrow.visible = needs_scroll and order_scroll_end < all_cards.size() - 1
	order_left_arrow.position = Vector2(cards_root.position.x, 4)
	# The right arrow follows the actual order strip edge, which already stops
	# before the fixed mana/time/reputation meters.
	order_right_arrow.position = Vector2(right_edge - ORDER_ARROW_GUTTER, 4)
	order_left_arrow.size = Vector2(ORDER_ARROW_GUTTER, 38)
	order_right_arrow.size = Vector2(ORDER_ARROW_GUTTER, 38)
	var fixed_exclusions: Array[Rect2] = []
	for provider: Node in exclusion_providers.values():
		if is_instance_valid(provider) and provider != run_status_hud and provider.is_inside_tree():
			fixed_exclusions.append_array(provider.get_order_exclusion_rects())
	for _pass in range(fixed_exclusions.size() + 1):
		var previous_y := y
		x = ORDER_ARROW_GUTTER if needs_scroll else 0.0
		for index: int in visible_indices:
			var card: Panel = all_cards[index]
			var candidate := Rect2(cards_root.position + Vector2(x, y), card.size)
			for exclusion: Rect2 in fixed_exclusions:
				if candidate.intersects(exclusion): y = maxf(y, exclusion.end.y + 8)
			x += card.size.x + card_spacing
		if is_equal_approx(y, previous_y): break
	if is_instance_valid(run_status_hud) and run_status_hud.has_method("set_order_strip_height"):
		run_status_hud.set_order_strip_height(strip_height + y)
	layout_exclusions = _get_layout_exclusions()
	x = ORDER_ARROW_GUTTER if needs_scroll else 0.0
	for index: int in visible_indices:
		var card: Panel = all_cards[index]
		var frame: ColorRect = card.get_node("PatienceBarFrame")
		frame.position = Vector2(10, card.size.y - 16)
		frame.size = Vector2(card.size.x - 20, 10)
		_update_card_progress(card)
		var target := Vector2(x, y)
		if animate:
			relayout_tween.tween_property(card, "position", target, relayout_animation_duration)
		else:
			card.position = target
		x += card.size.x + card_spacing
	if animate:
		relayout_tween.finished.connect(_on_relayout_finished, CONNECT_ONE_SHOT)

func _on_relayout_finished() -> void:
	relayout_tween = null
	is_transitioning_visibility = false

func _stop_relayout_tween() -> void:
	if relayout_tween != null:
		relayout_tween.kill()
		relayout_tween = null
	is_transitioning_visibility = false


func _style_panel(panel: Panel, background: Color, border: Color, border_width: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(5)
	preload("res://Scripts/UI/AtelierStyle.gd").finish(style)
	# Red Boss orders and gold elite orders retain their semantic identity.
	if background.r > background.g * 2.0:
		style.bg_color = Color("572c32f5")
		style.border_color = border
	elif border.r > 0.9 and border.b < 0.5:
		style.border_color = Color("f1cf85")
	if border_width == 1:
		style.bg_color = Color("20322ff0")
		style.border_color = Color("66756b")
		style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
