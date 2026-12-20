@tool
extends StaticBody2D

const CarryItemRules = preload("res://Scripts/Kitchen/CarryItemRules.gd")

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const LevelRefs = preload("res://Scripts/Core/LevelRefs.gd")

const SCREEN_EDGE_PROMPT_GROUP := "serving_counter_screen_edge_prompts"
const SPECIAL_GUEST_PROMPT_COLOR := Color(1.0, 0.25, 0.28, 1.0)

@export var front_lower_z: int = 0
@export var front_top_z: int = 0
@export var back_lower_z: int = 2
@export var back_top_z: int = 3
@export var pickup_distance: float = 220.0
@export var slot_count: int = 5
@export var slot_number_offset: int = 0
@export var slot_span_width: float = 845.0
@export var slot_size: Vector2 = Vector2(150, 190)
@export var slot_center_y: float = 9.0
@export var layout_footprint_cells: Vector2i = Vector2i(0, 0)
@export var movable_by_player: bool = false
@export var highlight_fill_color: Color = Color(1.0, 0.9, 0.4, 0.28)
@export var highlight_outline_color: Color = Color(1.0, 0.94, 0.72, 0.95)
@export var marker_y: float = 68.0
@export var marker_radius: float = 48.0
@export var marker_fill_color: Color = Color(0.88, 0.68, 0.14, 0.98)
@export var marker_outline_color: Color = Color(1.0, 0.88, 0.42, 1.0)
@export var marker_text_color: Color = Color(0.25, 0.16, 0.02, 1.0)
@export var marker_font_size: int = 46
@export var order_prompt_offset: Vector2 = Vector2(0.0, -172.0)
@export var order_prompt_icon_size: Vector2 = Vector2(112.0, 112.0)
@export var order_prompt_bar_size: Vector2 = Vector2(164.0, 22.0)
@export var order_prompt_ready_color: Color = Color(1.0, 0.78, 0.22, 1.0)
@export var order_prompt_active_color: Color = Color(0.36, 0.92, 0.55, 1.0)
@export var screen_edge_prompt_margin: float = 96.0
@export var screen_edge_prompt_size: Vector2 = Vector2(188.0, 82.0)

@onready var lower_sprite: Sprite2D = $LowerSprite
@onready var top_sprite: Sprite2D = $TopSprite
@onready var sort_anchor: Marker2D = $SortAnchor
@onready var highlight_layer: Node2D = $HighlightLayer
@onready var marker_layer: Node2D = $MarkerLayer

var player: Node2D
var kitchen_center_global: Vector2 = Vector2(2304.0, 1280.0)
var is_highlighted: bool = false
var focused_slot_index: int = -1
var order_target_slot_index: int = -1
var delivered_slot_index: int = -1
var slot_marker_positions: Array[Vector2] = []
var level_refs: LevelRefs
var prompt_layer: Node2D
var screen_edge_prompt_layer: CanvasLayer
var waiting_order_by_slot: Dictionary = {}
var active_order_by_slot: Dictionary = {}
var prompt_fill_by_slot: Dictionary = {}
var prompt_root_by_slot: Dictionary = {}
# Active waiting slots stay separate from the bounded per-slot node cache.
var screen_edge_prompt_by_slot: Dictionary = {}
var cached_screen_edge_prompt_by_slot: Dictionary = {}
var last_counter_transform: Transform2D
var has_counter_transform: bool = false
var last_sort_front: bool = false
var has_sort_state: bool = false
var last_viewport_canvas_transform: Transform2D
var last_viewport_size: Vector2 = Vector2.ZERO
var has_viewport_state: bool = false
var dirty_plate_layer: Node2D

func _ready() -> void:
	preload("res://Scripts/Facilities/FacilityItemInput.gd").attach(self)
	add_to_group("serving_counters")
	add_to_group("pickup_drop_targets")
	add_to_group("facility_layout_blockers")
	if movable_by_player:
		add_to_group("movable_facilities")
	level_refs = LevelRefs.find_from(self)
	_update_player_reference()
	_cache_kitchen_center()
	_rebuild_slot_marker_positions()
	_ensure_highlight_nodes()
	_ensure_prompt_layer()
	_ensure_screen_edge_prompt_layer()
	_apply_readable_overlay_scale()
	_connect_order_manager_signals()
	_refresh_dirty_plates()
	_apply_front_sorting()
	_update_marker_layer()
	_update_prompt_layer()
	last_counter_transform = global_transform
	has_counter_transform = true
	queue_redraw()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_rebuild_slot_marker_positions()
		_update_marker_layer()
		queue_redraw()
		return

	if not is_instance_valid(player):
		_update_player_reference()
		if not is_instance_valid(player):
			return

	var current_transform: Transform2D = global_transform
	var transform_changed := not has_counter_transform or current_transform != last_counter_transform
	if transform_changed:
		last_counter_transform = current_transform
		has_counter_transform = true
		_update_prompt_positions()
		_apply_readable_overlay_scale()
		_update_screen_edge_prompt_layer()
		_refresh_dirty_plates()

	var sort_front := _get_player_sort_origin().y > sort_anchor.global_position.y
	if not has_sort_state or sort_front != last_sort_front:
		last_sort_front = sort_front
		has_sort_state = true
		_apply_front_sorting() if sort_front else _apply_back_sorting()

	if not screen_edge_prompt_by_slot.is_empty():
		var viewport := get_viewport()
		if viewport != null:
			var canvas_transform: Transform2D = viewport.get_canvas_transform()
			var viewport_size: Vector2 = viewport.get_visible_rect().size
			var viewport_changed := not has_viewport_state or canvas_transform != last_viewport_canvas_transform or viewport_size != last_viewport_size
			if viewport_changed:
				last_viewport_canvas_transform = canvas_transform
				last_viewport_size = viewport_size
				has_viewport_state = true
				_update_screen_edge_prompt_positions()

func _update_player_reference() -> void:
	player = get_tree().get_first_node_in_group("player") as Node2D

func _cache_kitchen_center() -> void:
	if Engine.is_editor_hint():
		return
	if level_refs != null:
		var prototype_map: Node = level_refs.get_prototype_map()
		if prototype_map != null and prototype_map.has_method("get_kitchen_zone_bounds"):
			kitchen_center_global = prototype_map.get_kitchen_zone_bounds().get_center()

func _get_player_sort_origin() -> Vector2:
	if player != null and player.has_method("get_sort_origin"):
		return player.get_sort_origin()
	return player.global_position if player != null else global_position

func _apply_front_sorting() -> void:
	lower_sprite.z_index = front_lower_z
	top_sprite.z_index = front_top_z
	highlight_layer.z_index = front_top_z + 1
	marker_layer.z_index = front_top_z + 2
	if prompt_layer != null:
		prompt_layer.z_index = front_top_z + 3
	_apply_readable_overlay_scale()

func _apply_back_sorting() -> void:
	lower_sprite.z_index = back_lower_z
	top_sprite.z_index = back_top_z
	highlight_layer.z_index = back_top_z + 1
	marker_layer.z_index = back_top_z + 2
	if prompt_layer != null:
		prompt_layer.z_index = back_top_z + 3
	_apply_readable_overlay_scale()

func is_pickup_drop_focusable(_other_player: Node) -> bool:
	return true

func interact_with_player(_other_player: Node) -> bool:
	if focused_slot_index < 0:
		return false
	var order_manager: Node = _get_order_manager()
	if order_manager == null:
		return false
	# Orders use a short held interaction so action-speed effects have a real,
	# visible target. The held path below performs the actual progress.
	return order_manager.has_method("process_take_order_at_slot")

func process_hold_interaction(other_player: Node, delta: float) -> bool:
	if focused_slot_index < 0:
		return false
	var order_manager: Node = _get_order_manager()
	if order_manager == null or not order_manager.has_method("process_take_order_at_slot"):
		return false
	return bool(order_manager.process_take_order_at_slot(_get_global_slot_number(focused_slot_index), delta, other_player))

func get_interaction_progress_data(_other_player: Node) -> Dictionary:
	if focused_slot_index < 0:
		return {}
	var order_manager: Node = _get_order_manager()
	if order_manager == null or not order_manager.has_method("get_take_order_action_progress"):
		return {}
	return order_manager.get_take_order_action_progress(_get_global_slot_number(focused_slot_index))

func can_receive_item(other_player: Node) -> bool:
	return _can_receive_at_slot(other_player, focused_slot_index)

func _can_receive_at_slot(other_player: Node, local_slot: int) -> bool:
	if other_player == null or not is_instance_valid(other_player):
		return false
	if not other_player.has_method("is_holding_item") or not other_player.is_holding_item():
		return false
	if not other_player.has_method("get_held_item_id"):
		return false
	var held_item_id: StringName = other_player.get_held_item_id()
	if held_item_id == &"ice_water":
		var manager: Node = _get_order_manager()
		return manager != null and local_slot >= 0 and manager.can_offer_water(_get_global_slot_number(local_slot))
	if not ItemDefinitions.is_dish(held_item_id):
		return false
	var order_manager: Node = _get_order_manager()
	if order_manager == null or (order_manager.has_method("has_active_order") and not order_manager.has_active_order()):
		return false
	if local_slot < 0 or not order_manager.has_method("get_active_order_for_delivery"):
		return false
	if not other_player.has_method("get_held_item_recipe_signature"):
		return false
	if ItemDefinitions.is_dessert(held_item_id):
		return order_manager.can_offer_dessert(_get_global_slot_number(local_slot), held_item_id, other_player.get_held_item_recipe_signature())
	return not _get_delivery_order(other_player, local_slot).is_empty()

func get_conveyor_input_rect_global() -> Rect2:
	var size := Vector2(get_layout_footprint()) * 128.0
	return Rect2(global_position - size * 0.5, size)

func receive_conveyor_item(carrier: Node2D, input_point: Vector2) -> bool:
	var manager := _get_order_manager()
	var refs := LevelRefs.find_from(self)
	var flow: Node = refs.get_level_flow_controller() if refs != null else null
	if manager == null or flow == null or flow.get_current_level_state() != preload("res://Scripts/Core/LevelContext.gd").LevelState.WAVE_ACTIVE or not is_visible_in_tree() or get_tree().paused:
		return false
	var bounds := get_conveyor_input_rect_global()
	if not bounds.has_point(input_point):
		return false
	# Each world-facing segment identifies its own table, independent of the
	# player's selected interaction slot. No cross-table search or auto-order.
	var along_table: Vector2 = global_transform.x.normalized()
	var projection := (input_point - global_position).dot(along_table)
	var span := slot_span_width * global_transform.x.length()
	var best_slot := clampi(int(floor((projection / maxf(span, 0.001) + 0.5) * slot_count)), 0, slot_count - 1)
	# A multi-slot legacy counter divides the long axis into table segments.
	# There is never a fallback to the player's focus or another matching guest.
	if best_slot < 0 or not _can_receive_at_slot(carrier, best_slot):
		return false
	var id: StringName = carrier.get_held_item_id()
	if CarryItemRules.needs_plate(id) and not bool(carrier.get_held_item_payload().get("uses_plate", false)):
		return false
	return _deliver_item(carrier, best_slot, true)

func can_take_item(actor: Node) -> bool:
	var manager := _get_order_manager()
	return is_instance_valid(actor) and actor.has_method("can_pick_up_item") and focused_slot_index >= 0 and manager != null and manager.get_table_dirty_plates(_get_global_slot_number(focused_slot_index)) > 0 and actor.can_pick_up_item(ItemDefinitions.DIRTY_PLATE_ID)

func take_item_to_player(actor: Node) -> bool:
	return can_take_item(actor) and _get_order_manager().collect_table_dirty_plates(_get_global_slot_number(focused_slot_index), actor)

func get_interaction_button_prompt(other_player: Node) -> String:
	if other_player != null and can_take_item(other_player):
		return "J 收盘"
	if other_player != null and can_receive_item(other_player):
		return "J SERVE"
	if focused_slot_index >= 0 and waiting_order_by_slot.has(focused_slot_index):
		return "K ORDER"
	return ""

func receive_item_from_player(other_player: Node) -> bool:
	if other_player.get_held_item_id() == &"ice_water" and focused_slot_index >= 0:
		var manager := _get_order_manager()
		var customer: Dictionary = manager.customers.get("slot:%d" % _get_global_slot_number(focused_slot_index), {}) if manager != null else {}
		if bool(customer.get("special_guest", false)):
			if other_player.has_method("show_hint"): other_player.show_hint("BOSS客人拒绝冰水")
			return false
	return _deliver_item(other_player, focused_slot_index, false)

func _deliver_item(other_player: Node, local_slot: int, automated: bool) -> bool:
	if not _can_receive_at_slot(other_player, local_slot):
		return false
	if other_player.get_held_item_id() == &"ice_water":
		if _get_order_manager().offer_water(_get_global_slot_number(local_slot), CarryItemRules.payload_from(other_player)):
			other_player.clear_held_item()
			return true
		return false
	var delivery_order: Dictionary = _get_delivery_order(other_player, local_slot)
	if delivery_order.is_empty() and not ItemDefinitions.is_dessert(other_player.get_held_item_id()):
		return false
	var delivery_payload: Dictionary = CarryItemRules.payload_from(other_player)
	delivery_payload["reward_world_position"] = other_player.global_position + Vector2(0, -48)
	delivery_payload["quality_mismatch"] = bool(delivery_order.get("quality_mismatch", false))
	delivery_payload["automated_delivery"] = automated
	var returns_plate: bool = bool(CarryItemRules.payload_from(other_player).get("uses_plate", false))
	var dessert := ItemDefinitions.is_dessert(other_player.get_held_item_id())
	var order_manager: Node = _get_order_manager()
	var serving_actor: Node = other_player
	if not automated:
		# The final server owns this delivery, even if someone else prepared it.
		delivery_payload["serving_player_id"] = other_player.get_instance_id()
	if automated:
		var actor_id := int(delivery_payload.get("serving_player_id", 0))
		serving_actor = instance_from_id(actor_id) if actor_id > 0 and is_instance_id_valid(actor_id) else null
		# Even anonymous cargo must not inherit the primary player's effects.
		delivery_payload["serving_player_id"] = actor_id
	if automated and returns_plate:
		# Reserve the dirty plate BEFORE completion signals can free the table
		# and admit another guest in the same tick.
		order_manager.add_table_dirty_plate(_get_global_slot_number(local_slot))
	if dessert and not order_manager.offer_dessert(_get_global_slot_number(local_slot), other_player.get_held_item_id(), other_player.get_held_item_recipe_signature(), delivery_payload):
		if automated and returns_plate:
			order_manager.table_dirty_plates[_get_global_slot_number(local_slot)] -= 1
			order_manager.dirty_plates_changed.emit()
		return false

	if other_player.has_method("clear_held_item"):
		other_player.clear_held_item()
	if returns_plate and not automated:
		other_player.pick_up_item(ItemDefinitions.DIRTY_PLATE_ID, ItemDefinitions.get_item_texture(ItemDefinitions.DIRTY_PLATE_ID))

	if order_manager != null and order_manager.has_method("complete_current_order"):
		preload("res://Scripts/Player/PlayerWorkEvents.gd").completed(serving_actor, &"serve")
		if not dessert:
			order_manager.complete_current_order(
				_get_global_slot_number(local_slot),
				true,
				String(delivery_order.get("order_id", "")),
				delivery_payload
			)
	_update_marker_layer()
	queue_redraw()
	return true

func _held_item_matches_order(other_player: Node) -> bool:
	return not _get_delivery_order(other_player).is_empty()

func _get_delivery_order(other_player: Node, local_slot: int = -1) -> Dictionary:
	if local_slot < 0:
		local_slot = focused_slot_index
	if other_player == null or local_slot < 0 or not other_player.has_method("get_held_item_id"):
		return {}
	var order_manager: Node = _get_order_manager()
	if order_manager == null or not order_manager.has_method("get_active_order_for_delivery"):
		return {}
	var signature: String = String(other_player.get_held_item_recipe_signature()) if other_player.has_method("get_held_item_recipe_signature") else ""
	return order_manager.get_active_order_for_delivery(_get_global_slot_number(local_slot), other_player.get_held_item_id(), signature)

func get_pickup_drop_radius() -> float:
	return pickup_distance

func get_player_interaction_radius() -> float:
	return pickup_distance

func set_pickup_drop_highlight(active: bool) -> void:
	is_highlighted = active
	if not active:
		focused_slot_index = -1
	_update_highlight_visual()
	queue_redraw()

func set_pickup_drop_focus_data(_other_player: Node, focus_data: Dictionary) -> void:
	focused_slot_index = int(focus_data.get("slot_index", -1))
	_update_highlight_visual()
	queue_redraw()

func can_be_moved_by_player(_other_player: Node) -> bool:
	return movable_by_player

func get_layout_footprint() -> Vector2i:
	if layout_footprint_cells.x > 0 and layout_footprint_cells.y > 0:
		return layout_footprint_cells
	return Vector2i(maxi(slot_count, 1), 1)

func get_layout_block_margin_cells() -> int:
	return 0

func evaluate_pickup_drop_focus(_other_player: Node, interaction_origin: Vector2, aim_direction: Vector2, interaction_radius: float, half_interaction_angle: float) -> Dictionary:
	var best_slot_index: int = -1
	var best_angle: float = INF
	var best_distance: float = INF
	var safe_aim: Vector2 = aim_direction.normalized() if aim_direction.length_squared() > 0.0001 else Vector2.RIGHT

	for i in range(slot_count):
		var slot_rect: Rect2 = _get_slot_rect_local(i)
		var slot_rect_global: Rect2 = _local_rect_to_global(slot_rect)
		var nearest_point := Vector2(
			clampf(interaction_origin.x, slot_rect_global.position.x, slot_rect_global.position.x + slot_rect_global.size.x),
			clampf(interaction_origin.y, slot_rect_global.position.y, slot_rect_global.position.y + slot_rect_global.size.y)
		)
		var to_slot: Vector2 = nearest_point - interaction_origin
		var slot_distance: float = to_slot.length()
		if slot_distance > interaction_radius:
			continue

		if slot_distance <= 0.001:
			return {
				"valid": true,
				"angle": 0.0,
				"distance": 0.0,
				"slot_index": i
			}

		var surface: Dictionary = preload("res://Scripts/Player/InteractionFocusQuery.gd").evaluate_surface(slot_rect_global, interaction_origin, safe_aim, interaction_radius, half_interaction_angle)
		if surface.is_empty():
			continue
		var slot_angle: float = float(surface.angle)

		if slot_angle < best_angle - 0.001 or (is_equal_approx(slot_angle, best_angle) and slot_distance < best_distance):
			best_angle = slot_angle
			best_distance = slot_distance
			best_slot_index = i

	if best_slot_index == -1:
		return {}

	return {
		"valid": true,
		"angle": best_angle,
		"distance": best_distance,
		"slot_index": best_slot_index
	}

func set_order_target_slot(slot_index: int) -> void:
	var local_slot_index: int = slot_index - slot_number_offset
	var next_target := local_slot_index if local_slot_index >= 0 and local_slot_index < slot_count else -1
	if next_target == order_target_slot_index:
		return
	order_target_slot_index = next_target
	_update_marker_layer()
	queue_redraw()

func get_order_target_slot() -> int:
	return order_target_slot_index

func _get_global_slot_number(local_slot_index: int) -> int:
	return max(local_slot_index + slot_number_offset + 1, 1)

func get_slot_world_position(local_slot_index: int) -> Vector2:
	return to_global(_get_slot_center_local(clampi(local_slot_index, 0, maxi(slot_count - 1, 0))))

func _get_order_manager() -> Node:
	if Engine.is_editor_hint():
		return null
	if level_refs == null or not is_instance_valid(level_refs):
		level_refs = LevelRefs.find_from(self)
	if level_refs != null:
		var manager: Node = level_refs.get_order_manager()
		if manager != null:
			return manager
	return null

func _connect_order_manager_signals() -> void:
	var order_manager: Node = _get_order_manager()
	if order_manager == null:
		return
	if not order_manager.dirty_plates_changed.is_connected(_refresh_dirty_plates):
		order_manager.dirty_plates_changed.connect(_refresh_dirty_plates)
	if order_manager.has_signal("waiting_orders_changed") and not order_manager.waiting_orders_changed.is_connected(_on_waiting_orders_changed):
		order_manager.waiting_orders_changed.connect(_on_waiting_orders_changed)
	if order_manager.has_signal("orders_changed") and not order_manager.orders_changed.is_connected(_on_active_orders_changed):
		order_manager.orders_changed.connect(_on_active_orders_changed)
	if order_manager.has_signal("customer_progress_changed") and not order_manager.customer_progress_changed.is_connected(_on_customer_progress_changed):
		order_manager.customer_progress_changed.connect(_on_customer_progress_changed)

func _refresh_dirty_plates() -> void:
	if Engine.is_editor_hint():
		return
	if not is_instance_valid(dirty_plate_layer):
		dirty_plate_layer = Node2D.new()
		dirty_plate_layer.name = "DirtyPlateLayer"
		dirty_plate_layer.z_index = 6
		add_child(dirty_plate_layer)
	for child: Node in dirty_plate_layer.get_children():
		child.free()
	var manager := _get_order_manager()
	if manager == null:
		return
	for slot: int in range(slot_count):
		var amount: int = manager.get_table_dirty_plates(_get_global_slot_number(slot))
		if amount <= 0:
			continue
		var stack := Node2D.new()
		stack.name = "DirtyPlates_%d" % _get_global_slot_number(slot)
		dirty_plate_layer.add_child(stack)
		# Reset world transform to keep stacks upright on rotated/scaled tables.
		stack.global_transform = Transform2D(0.0, to_global(_get_slot_center_local(slot)))
		for index: int in range(mini(amount, 3)):
			var icon := Sprite2D.new()
			icon.texture = ItemDefinitions.get_item_texture(ItemDefinitions.DIRTY_PLATE_ID)
			icon.scale = Vector2.ONE * 0.48
			icon.position.y = -index * 7.0
			stack.add_child(icon)
		var label := Label.new()
		label.name = "Count"
		label.text = str(amount)
		label.position = Vector2(28, -26)
		label.add_theme_font_size_override("font_size", 28)
		label.add_theme_color_override("font_outline_color", Color("302217"))
		label.add_theme_constant_override("outline_size", 7)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(label)

func _get_order_hud() -> Node:
	if Engine.is_editor_hint():
		return null
	level_refs = LevelRefs.find_from(self)
	if level_refs != null:
		return level_refs.get_order_hud()
	return null

func _get_slot_rect_local(slot_index: int) -> Rect2:
	var clamped_count: int = max(slot_count, 1)
	var step: float = slot_span_width / float(clamped_count)
	var left_x: float = -slot_span_width * 0.5
	var center_x: float = left_x + step * (float(slot_index) + 0.5)
	return Rect2(Vector2(center_x - slot_size.x * 0.5, slot_center_y - slot_size.y * 0.5), slot_size)

func _get_slot_center_local(slot_index: int) -> Vector2:
	var slot_rect: Rect2 = _get_slot_rect_local(slot_index)
	return slot_rect.position + slot_rect.size * 0.5

func _local_rect_to_global(local_rect: Rect2) -> Rect2:
	var top_left := to_global(local_rect.position)
	var top_right := to_global(local_rect.position + Vector2(local_rect.size.x, 0.0))
	var bottom_left := to_global(local_rect.position + Vector2(0.0, local_rect.size.y))
	var bottom_right := to_global(local_rect.position + local_rect.size)
	var min_x := minf(top_left.x, minf(top_right.x, minf(bottom_left.x, bottom_right.x)))
	var max_x := maxf(top_left.x, maxf(top_right.x, maxf(bottom_left.x, bottom_right.x)))
	var min_y := minf(top_left.y, minf(top_right.y, minf(bottom_left.y, bottom_right.y)))
	var max_y := maxf(top_left.y, maxf(top_right.y, maxf(bottom_left.y, bottom_right.y)))
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))

func _ensure_highlight_nodes() -> void:
	for child in highlight_layer.get_children():
		child.queue_free()
	_update_highlight_visual()

func _update_highlight_visual() -> void:
	set_guidance_highlight(is_highlighted, 1.22)

func set_guidance_highlight(active: bool, brightness: float = 1.22) -> void:
	# Only table art changes: interaction rectangles and order UI stay unlit.
	var tint := Color(brightness, brightness, 1.04) if active else Color.WHITE
	lower_sprite.modulate = tint
	top_sprite.modulate = tint

func _rebuild_slot_marker_positions() -> void:
	slot_marker_positions.clear()
	for i in range(slot_count):
		var center: Vector2 = _get_slot_center_local(i)
		var world_offset := to_global(Vector2(center.x, 0)) - global_position
		slot_marker_positions.append(world_offset + global_transform.y.normalized() * marker_y)

func _update_marker_layer() -> void:
	if marker_layer == null or not marker_layer.has_method("configure"):
		return
	marker_layer.configure(
		slot_marker_positions,
		order_target_slot_index,
		delivered_slot_index,
		marker_radius,
		marker_fill_color,
		marker_outline_color,
		marker_text_color,
		marker_font_size,
		slot_number_offset
	)

func _ensure_prompt_layer() -> void:
	if prompt_layer != null:
		return
	prompt_layer = Node2D.new()
	prompt_layer.name = "OrderPromptLayer"
	add_child(prompt_layer)
	_apply_readable_overlay_scale()

func _apply_readable_overlay_scale() -> void:
	if marker_layer != null:
		marker_layer.global_transform = Transform2D(0.0, global_position)
		_rebuild_slot_marker_positions()
		_update_marker_layer()
	if prompt_layer != null:
		prompt_layer.global_transform = Transform2D(0.0, global_position)
		_update_prompt_positions()

func _ensure_screen_edge_prompt_layer() -> void:
	if Engine.is_editor_hint() or is_instance_valid(screen_edge_prompt_layer):
		return
	screen_edge_prompt_layer = CanvasLayer.new()
	screen_edge_prompt_layer.name = "ServingCounterScreenEdgePrompts"
	screen_edge_prompt_layer.layer = 42
	screen_edge_prompt_layer.add_to_group(SCREEN_EDGE_PROMPT_GROUP)
	add_child(screen_edge_prompt_layer)

func _on_waiting_orders_changed(order_list: Array) -> void:
	waiting_order_by_slot.clear()
	for order_data in order_list:
		if not (order_data is Dictionary):
			continue
		var local_slot_index: int = int(order_data.get("target_slot", -1)) - slot_number_offset - 1
		if local_slot_index >= 0 and local_slot_index < slot_count:
			var current: Dictionary = waiting_order_by_slot.get(local_slot_index, {})
			var candidate_index := int(order_data.get("customer_order_index", order_data.get("special_guest_index", 0)))
			var current_index := int(current.get("customer_order_index", current.get("special_guest_index", 999999)))
			if current.is_empty() or candidate_index < current_index:
				waiting_order_by_slot[local_slot_index] = order_data.duplicate(true)
	_update_prompt_layer()
	queue_redraw()

func _on_active_orders_changed(order_list: Array) -> void:
	active_order_by_slot.clear()
	for order_data in order_list:
		if not (order_data is Dictionary):
			continue
		var local_slot_index: int = int(order_data.get("target_slot", -1)) - slot_number_offset - 1
		if local_slot_index >= 0 and local_slot_index < slot_count:
			active_order_by_slot[local_slot_index] = order_data.duplicate(true)
	_update_prompt_layer()
	queue_redraw()

func _update_prompt_layer() -> void:
	if prompt_layer == null:
		return
	prompt_fill_by_slot.clear()
	for prompt_root: Node2D in prompt_root_by_slot.values():
		prompt_root.hide()

	for i in range(slot_count):
		var prompt_data: Dictionary = {}
		var is_active: bool = active_order_by_slot.has(i)
		var is_waiting: bool = waiting_order_by_slot.has(i) and not is_active
		if is_active:
			prompt_data = active_order_by_slot[i]
		elif is_waiting:
			prompt_data = waiting_order_by_slot[i]
		else:
			continue
		if not prompt_root_by_slot.has(i):
			_add_order_prompt(i, prompt_data, is_waiting)
		var prompt_root: Node2D = prompt_root_by_slot[i]
		prompt_root.show()
		var halo: ColorRect = prompt_root.get_meta("halo")
		var request_icon: Label = prompt_root.get_meta("request_icon")
		var key_label: Label = prompt_root.get_meta("key_label")
		var table_label: Label = prompt_root.get_meta("table_number")
		var fill: ColorRect = prompt_root.get_meta("fill")
		var frame: ColorRect = fill.get_parent()
		halo.visible = is_waiting
		request_icon.visible = is_waiting
		key_label.visible = is_waiting
		table_label.visible = is_waiting
		table_label.text = str(_get_global_slot_number(i))
		table_label.modulate = _get_order_prompt_color(prompt_data, is_waiting)
		request_icon.modulate = SPECIAL_GUEST_PROMPT_COLOR if bool(prompt_data.get("special_guest", false)) else Color(1.0, 0.95, 0.18, 1.0)
		key_label.modulate = _get_order_prompt_color(prompt_data, is_waiting)
		frame.position = Vector2(-order_prompt_bar_size.x * 0.5, order_prompt_icon_size.y * 0.5 + 6.0) if is_waiting else Vector2(-order_prompt_bar_size.x * 0.5, -order_prompt_bar_size.y * 0.5)
		fill.size.x = order_prompt_bar_size.x * _get_prompt_patience_ratio(prompt_data, is_waiting)
		fill.color = _get_order_prompt_color(prompt_data, is_waiting)
		prompt_fill_by_slot[i] = fill
	_update_screen_edge_prompt_layer()

func _add_order_prompt(slot_index: int, order_data: Dictionary, is_waiting: bool) -> void:
	var root := Node2D.new()
	root.set_meta("slot_index", slot_index)
	root.position = _get_order_prompt_local_position(slot_index)
	prompt_layer.add_child(root)
	prompt_root_by_slot[slot_index] = root

	var halo := ColorRect.new()
	halo.position = Vector2(-order_prompt_icon_size.x * 0.5 - 12.0, -order_prompt_icon_size.y * 0.5 - 34.0)
	halo.size = order_prompt_icon_size + Vector2(24.0, 56.0)
	halo.color = Color(0.04, 0.035, 0.02, 0.88)
	root.add_child(halo)
	root.set_meta("halo", halo)

	var request_icon := Label.new()
	request_icon.position = Vector2(-order_prompt_icon_size.x * 0.5, -order_prompt_icon_size.y * 0.5 - 4.0)
	request_icon.size = order_prompt_icon_size
	request_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	request_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	request_icon.add_theme_font_size_override("font_size", 78)
	request_icon.text = "!"
	request_icon.modulate = SPECIAL_GUEST_PROMPT_COLOR if bool(order_data.get("special_guest", false)) else Color(1.0, 0.95, 0.18, 1.0)
	root.add_child(request_icon)
	root.set_meta("request_icon", request_icon)

	var key_label := Label.new()
	key_label.position = Vector2(-64.0, -order_prompt_icon_size.y * 0.5 - 34.0)
	key_label.size = Vector2(128.0, 26.0)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", 24)
	key_label.text = "K ORDER"
	key_label.modulate = _get_order_prompt_color(order_data, is_waiting)
	root.add_child(key_label)
	root.set_meta("key_label", key_label)

	var table_number := Label.new()
	table_number.name = "WaitingTableNumber"
	table_number.position = Vector2(-order_prompt_icon_size.x * 0.5 - 48.0, -20.0)
	table_number.size = Vector2(36, 40)
	table_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	table_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	table_number.add_theme_font_size_override("font_size", 30)
	table_number.add_theme_color_override("font_outline_color", Color("19151a"))
	table_number.add_theme_constant_override("outline_size", 6)
	table_number.text = str(_get_global_slot_number(slot_index))
	root.add_child(table_number)
	root.set_meta("table_number", table_number)

	root.set_meta("fill", _add_order_patience_bar(root, order_data, is_waiting))

func _add_order_patience_bar(root: Node, order_data: Dictionary, is_waiting: bool) -> ColorRect:
	var frame := ColorRect.new()
	frame.position = Vector2(-order_prompt_bar_size.x * 0.5, order_prompt_icon_size.y * 0.5 + 6.0) if is_waiting else Vector2(-order_prompt_bar_size.x * 0.5, -order_prompt_bar_size.y * 0.5)
	frame.size = order_prompt_bar_size
	frame.color = Color(0.08, 0.07, 0.05, 0.95)
	root.add_child(frame)

	var fill := ColorRect.new()
	fill.position = Vector2.ZERO
	fill.size = Vector2(order_prompt_bar_size.x * _get_prompt_patience_ratio(order_data, is_waiting), order_prompt_bar_size.y)
	fill.color = _get_order_prompt_color(order_data, is_waiting)
	frame.add_child(fill)
	preload("res://Scripts/UI/BarHudStyle.gd").add_outline(frame)
	return fill

func _get_order_prompt_color(order_data: Dictionary, is_waiting: bool) -> Color:
	if bool(order_data.get("special_guest", false)):
		return SPECIAL_GUEST_PROMPT_COLOR
	return order_prompt_ready_color if is_waiting else order_prompt_active_color

func _on_customer_progress_changed(customer_id: String, time_remaining: float, patience_duration: float, is_waiting: bool) -> void:
	var orders_by_slot: Dictionary = waiting_order_by_slot if is_waiting else active_order_by_slot
	for slot_index in orders_by_slot.keys():
		if is_waiting and active_order_by_slot.has(slot_index):
			continue
		var order_data: Dictionary = orders_by_slot[slot_index]
		if String(order_data.get("customer_id", "")) != customer_id:
			continue
		var remaining_key := "order_take_time_remaining" if is_waiting else "time_remaining"
		order_data[remaining_key] = time_remaining
		var fill: ColorRect = prompt_fill_by_slot.get(slot_index, null)
		if fill != null and is_instance_valid(fill):
			fill.size.x = order_prompt_bar_size.x * clampf(time_remaining / maxf(patience_duration, 0.001), 0.0, 1.0)
		return

func _update_prompt_positions() -> void:
	if prompt_layer == null:
		return
	for child in prompt_layer.get_children():
		var prompt_root: Node2D = child as Node2D
		if prompt_root != null:
			var slot_index := int(prompt_root.get_meta("slot_index", -1))
			if slot_index >= 0:
				prompt_root.position = _get_order_prompt_local_position(slot_index)

func _get_order_prompt_local_position(slot_index: int) -> Vector2:
	var slot_global_position: Vector2 = to_global(_get_slot_center_local(slot_index))
	var outward_direction: Vector2 = _get_counter_outward_direction(slot_global_position)
	var distance := maxf(order_prompt_icon_size.y * 0.74, 76.0)
	if absf(outward_direction.x) > 0.5:
		# Upright side-table bars are wide. Keep them clear of the table-number
		# badge rather than rotating the bar or drawing it through the number.
		distance = maxf(distance, order_prompt_bar_size.x * 0.5 + marker_radius + 28.0)
	var desired_global_position: Vector2 = slot_global_position + outward_direction * distance
	return prompt_layer.to_local(desired_global_position) if prompt_layer != null else to_local(desired_global_position)

func _get_counter_outward_direction(slot_global_position: Vector2) -> Vector2:
	var center: Vector2 = _get_kitchen_center_global()
	var direction: Vector2 = slot_global_position - center
	if direction.length_squared() <= 0.001:
		direction = global_position - center
	if direction.length_squared() <= 0.001:
		direction = Vector2.DOWN
	if absf(direction.x) > absf(direction.y):
		return Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
	return Vector2.DOWN if direction.y > 0.0 else Vector2.UP

func _get_kitchen_center_global() -> Vector2:
	return kitchen_center_global

func _update_screen_edge_prompt_layer() -> void:
	if Engine.is_editor_hint():
		return
	_ensure_screen_edge_prompt_layer()
	if not is_instance_valid(screen_edge_prompt_layer):
		return

	for prompt_root: Control in cached_screen_edge_prompt_by_slot.values():
		prompt_root.hide()
	screen_edge_prompt_by_slot.clear()

	var viewport := get_viewport()
	if viewport == null:
		return
	var visible_rect: Rect2 = viewport.get_visible_rect()
	var camera: Camera2D = viewport.get_camera_2d()
	var viewport_center: Vector2 = visible_rect.size * 0.5

	for slot_index in waiting_order_by_slot.keys():
		var local_slot_index := int(slot_index)
		if active_order_by_slot.has(local_slot_index):
			continue
		var order_data: Dictionary = waiting_order_by_slot[local_slot_index]
		var slot_world_position: Vector2 = to_global(_get_slot_center_local(local_slot_index))
		var slot_screen_position: Vector2 = _world_to_screen_position(slot_world_position, viewport, camera)
		if not cached_screen_edge_prompt_by_slot.has(local_slot_index):
			cached_screen_edge_prompt_by_slot[local_slot_index] = _add_screen_edge_prompt(slot_screen_position, viewport_center, visible_rect, order_data, _get_global_slot_number(local_slot_index))
		var prompt_root: Control = cached_screen_edge_prompt_by_slot[local_slot_index]
		var tint: Color = _get_order_prompt_color(order_data, true)
		var style: StyleBoxFlat = prompt_root.get_meta("panel_style")
		style.border_color = tint
		for label: Label in [prompt_root.get_meta("arrow"), prompt_root.get_meta("request_icon"), prompt_root.get_meta("gate_number")]:
			label.modulate = tint
		var number: Label = prompt_root.get_meta("gate_number")
		number.text = str(_get_global_slot_number(local_slot_index))
		screen_edge_prompt_by_slot[local_slot_index] = prompt_root
	_update_screen_edge_prompt_positions()
	if screen_edge_prompt_by_slot.is_empty():
		_layout_all_screen_edge_prompts(visible_rect)

func _world_to_screen_position(world_position: Vector2, viewport: Viewport, _camera: Camera2D) -> Vector2:
	return viewport.get_canvas_transform() * world_position

func _is_screen_position_visible(screen_position: Vector2, visible_rect: Rect2) -> bool:
	var padded_size := visible_rect.size - Vector2(screen_edge_prompt_margin * 2.0, screen_edge_prompt_margin * 2.0)
	if padded_size.x <= 0.0 or padded_size.y <= 0.0:
		return visible_rect.has_point(screen_position)
	var padded_rect := Rect2(Vector2(screen_edge_prompt_margin, screen_edge_prompt_margin), padded_size)
	return padded_rect.has_point(screen_position)

func _add_screen_edge_prompt(
	raw_screen_position: Vector2,
	viewport_center: Vector2,
	visible_rect: Rect2,
	order_data: Dictionary,
	gate_number: int
) -> Control:
	var direction: Vector2 = raw_screen_position - viewport_center
	if direction.length_squared() <= 0.001:
		direction = Vector2.UP
	direction = direction.normalized()

	var clamped_position := _clamp_screen_edge_prompt_position(raw_screen_position, visible_rect)
	var root := Control.new()
	root.position = clamped_position - screen_edge_prompt_size * 0.5
	root.size = screen_edge_prompt_size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_meta("desired_center", clamped_position)
	root.set_meta("screen_edge", _get_screen_edge(direction))
	screen_edge_prompt_layer.add_child(root)

	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.025, 0.9)
	style.border_color = _get_order_prompt_color(order_data, true)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.corner_radius_top_left = 22
	style.corner_radius_top_right = 22
	style.corner_radius_bottom_left = 22
	style.corner_radius_bottom_right = 22
	panel.add_theme_stylebox_override("panel", style)
	root.set_meta("panel_style", style)
	root.add_child(panel)

	var arrow := Label.new()
	arrow.position = Vector2(10.0, 14.0)
	arrow.size = Vector2(36.0, 34.0)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.add_theme_font_size_override("font_size", 28)
	arrow.text = _get_edge_arrow_text(direction)
	arrow.modulate = _get_order_prompt_color(order_data, true)
	root.add_child(arrow)
	root.set_meta("arrow", arrow)

	var request_icon := Label.new()
	request_icon.position = Vector2(48.0, 5.0)
	request_icon.size = Vector2(54.0, 58.0)
	request_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	request_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	request_icon.add_theme_font_size_override("font_size", 52)
	request_icon.text = "!"
	request_icon.modulate = _get_order_prompt_color(order_data, true)
	root.add_child(request_icon)
	root.set_meta("request_icon", request_icon)

	var label := Label.new()
	label.position = Vector2(108.0, 10.0)
	label.size = Vector2(64.0, 26.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	label.text = "Gate"
	label.modulate = Color(1.0, 0.94, 0.72, 0.9)
	root.add_child(label)

	var number := Label.new()
	number.position = Vector2(108.0, 36.0)
	number.size = Vector2(64.0, 32.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.add_theme_font_size_override("font_size", 28)
	number.text = str(gate_number)
	number.modulate = _get_order_prompt_color(order_data, true)
	root.add_child(number)
	root.set_meta("gate_number", number)

	var tail := Polygon2D.new()
	tail.name = "BubbleTail"
	tail.polygon = _get_edge_prompt_tail_points(direction)
	tail.color = Color(0.05, 0.04, 0.025, 0.96)
	tail.z_index = -1
	root.add_child(tail)
	return root

func _update_screen_edge_prompt_positions() -> void:
	if not is_instance_valid(screen_edge_prompt_layer) or screen_edge_prompt_by_slot.is_empty():
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var visible_rect: Rect2 = viewport.get_visible_rect()
	var camera: Camera2D = viewport.get_camera_2d()
	var viewport_center: Vector2 = visible_rect.size * 0.5
	for slot_index in screen_edge_prompt_by_slot.keys():
		var prompt_root: Control = screen_edge_prompt_by_slot.get(slot_index, null)
		if prompt_root == null or not is_instance_valid(prompt_root):
			continue
		var slot_world_position: Vector2 = to_global(_get_slot_center_local(int(slot_index)))
		var slot_screen_position: Vector2 = _world_to_screen_position(slot_world_position, viewport, camera)
		prompt_root.visible = not _is_screen_position_visible(slot_screen_position, visible_rect)
		if not prompt_root.visible:
			continue
		var clamped_position := _clamp_screen_edge_prompt_position(slot_screen_position, visible_rect)
		prompt_root.position = clamped_position - screen_edge_prompt_size * 0.5
		var direction: Vector2 = slot_screen_position - viewport_center
		if direction.length_squared() <= 0.001:
			direction = Vector2.UP
		direction = direction.normalized()
		prompt_root.set_meta("desired_center", clamped_position)
		prompt_root.set_meta("screen_edge", _get_screen_edge(direction))
		var arrow: Label = prompt_root.get_meta("arrow")
		if arrow != null:
			arrow.text = _get_edge_arrow_text(direction)
		var tail: Polygon2D = prompt_root.get_node_or_null("BubbleTail") as Polygon2D
		if tail != null:
			tail.polygon = _get_edge_prompt_tail_points(direction)
	_layout_all_screen_edge_prompts(visible_rect)

func _layout_all_screen_edge_prompts(visible_rect: Rect2) -> void:
	var prompts_by_edge: Dictionary = {
		&"left": [],
		&"right": [],
		&"top": [],
		&"bottom": []
	}
	for prompt_canvas in get_tree().get_nodes_in_group(SCREEN_EDGE_PROMPT_GROUP):
		if not is_instance_valid(prompt_canvas) or prompt_canvas.is_queued_for_deletion():
			continue
		for child in prompt_canvas.get_children():
			var prompt_root := child as Control
			if prompt_root == null or prompt_root.is_queued_for_deletion() or not prompt_root.visible:
				continue
			var edge := StringName(prompt_root.get_meta("screen_edge", &""))
			if not prompts_by_edge.has(edge):
				continue
			var edge_prompts: Array = prompts_by_edge[edge]
			edge_prompts.append(prompt_root)
			prompts_by_edge[edge] = edge_prompts

	for edge in prompts_by_edge.keys():
		_layout_screen_edge_prompt_group(prompts_by_edge[edge], StringName(edge), visible_rect)

func _layout_screen_edge_prompt_group(prompts: Array, edge: StringName, visible_rect: Rect2) -> void:
	if prompts.is_empty():
		return
	var is_vertical: bool = edge in [&"left", &"right"]
	prompts.sort_custom(func(first: Control, second: Control) -> bool:
		var first_center: Vector2 = first.get_meta("desired_center", first.position + first.size * 0.5)
		var second_center: Vector2 = second.get_meta("desired_center", second.position + second.size * 0.5)
		return (first_center.y if is_vertical else first_center.x) < (second_center.y if is_vertical else second_center.x)
	)

	var axis_length: float = visible_rect.size.y if is_vertical else visible_rect.size.x
	var next_start: float = screen_edge_prompt_margin
	var prompt_gap: float = 14.0
	for prompt_root in prompts:
		var control := prompt_root as Control
		var desired_center: Vector2 = control.get_meta("desired_center", control.position + control.size * 0.5)
		var prompt_extent: float = control.size.y if is_vertical else control.size.x
		var desired_axis: float = desired_center.y if is_vertical else desired_center.x
		var arranged_center: float = maxf(desired_axis, next_start + prompt_extent * 0.5)
		control.set_meta("arranged_axis", arranged_center)
		next_start = arranged_center + prompt_extent * 0.5 + prompt_gap

	var available_end: float = axis_length - screen_edge_prompt_margin
	var overflow: float = maxf(next_start - prompt_gap - available_end, 0.0)
	for prompt_root in prompts:
		var control := prompt_root as Control
		var arranged_axis: float = float(control.get_meta("arranged_axis", 0.0)) - overflow
		var desired_center: Vector2 = control.get_meta("desired_center", control.position + control.size * 0.5)
		if is_vertical:
			control.position = Vector2(desired_center.x - control.size.x * 0.5, arranged_axis - control.size.y * 0.5)
		else:
			control.position = Vector2(arranged_axis - control.size.x * 0.5, desired_center.y - control.size.y * 0.5)

func _get_screen_edge(direction: Vector2) -> StringName:
	if absf(direction.x) > absf(direction.y):
		return &"right" if direction.x > 0.0 else &"left"
	return &"bottom" if direction.y > 0.0 else &"top"

func _clamp_screen_edge_prompt_position(raw_screen_position: Vector2, visible_rect: Rect2) -> Vector2:
	var half_size := screen_edge_prompt_size * 0.5
	var minimum := Vector2(screen_edge_prompt_margin, screen_edge_prompt_margin) + half_size
	var maximum := visible_rect.size - Vector2(screen_edge_prompt_margin, screen_edge_prompt_margin) - half_size
	return Vector2(
		clampf(raw_screen_position.x, minimum.x, maxf(minimum.x, maximum.x)),
		clampf(raw_screen_position.y, minimum.y, maxf(minimum.y, maximum.y))
	)

func _get_edge_prompt_tail_points(direction: Vector2) -> PackedVector2Array:
	var center := screen_edge_prompt_size * 0.5
	if absf(direction.x) > absf(direction.y):
		if direction.x > 0.0:
			return PackedVector2Array([Vector2(screen_edge_prompt_size.x - 4.0, center.y - 13.0), Vector2(screen_edge_prompt_size.x + 22.0, center.y), Vector2(screen_edge_prompt_size.x - 4.0, center.y + 13.0)])
		return PackedVector2Array([Vector2(4.0, center.y - 13.0), Vector2(-22.0, center.y), Vector2(4.0, center.y + 13.0)])
	if direction.y > 0.0:
		return PackedVector2Array([Vector2(center.x - 13.0, screen_edge_prompt_size.y - 4.0), Vector2(center.x, screen_edge_prompt_size.y + 22.0), Vector2(center.x + 13.0, screen_edge_prompt_size.y - 4.0)])
	return PackedVector2Array([Vector2(center.x - 13.0, 4.0), Vector2(center.x, -22.0), Vector2(center.x + 13.0, 4.0)])

func _get_edge_arrow_text(direction: Vector2) -> String:
	if absf(direction.x) > absf(direction.y):
		return ">" if direction.x > 0.0 else "<"
	return "v" if direction.y > 0.0 else "^"

func _get_prompt_patience_ratio(order_data: Dictionary, is_waiting: bool) -> float:
	if is_waiting:
		var duration: float = maxf(float(order_data.get("order_take_patience_duration", 1.0)), 0.001)
		return clampf(float(order_data.get("order_take_time_remaining", duration)) / duration, 0.0, 1.0)
	var cook_duration: float = maxf(float(order_data.get("patience_duration", 1.0)), 0.001)
	return clampf(float(order_data.get("time_remaining", cook_duration)) / cook_duration, 0.0, 1.0)

func reset_state() -> void:
	is_highlighted = false
	focused_slot_index = -1
	order_target_slot_index = -1
	delivered_slot_index = -1
	waiting_order_by_slot.clear()
	active_order_by_slot.clear()
	set_pickup_drop_highlight(false)
	_update_marker_layer()
	_update_prompt_layer()
	queue_redraw()
