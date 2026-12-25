@tool
extends StaticBody2D

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

const InteractionGeometry = preload("res://Scripts/Core/InteractionGeometry.gd")

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const CarryItemRules = preload("res://Scripts/Kitchen/CarryItemRules.gd")
const UltimateBoost = preload("res://Scripts/Player/UltimateFacilityBoost.gd")

@export var footprint: Vector2i = Vector2i.ONE
@export var body_size: Vector2 = Vector2(112.0, 112.0)
# Only reserve the barrel's own single-cell footprint. Adjacent cells remain
# available for storage or support facilities so players can build a compact
# supply-box -> standing-space -> barrel brewing loop.
@export var interaction_block_margin_cells: int = 0
@export var outline_color: Color = Color(0.10, 0.055, 0.025, 1.0)
@export var fill_duration: float = 3.6
@export var servings_per_fill: int = 2
@export var max_servings: int = 3
@export var pickup_distance: float = 160.0
@export var interaction_area_center: Vector2 = Vector2.ZERO
@export var interaction_area_size: Vector2 = Vector2(112.0, 112.0)
@export var interaction_area_columns: int = 3
@export var interaction_area_rows: int = 2
@export var normal_modulate: Color = Color.WHITE
@export var highlight_modulate: Color = Color(1.2, 1.16, 0.92, 1.0)

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var item_blocker_shape: CollisionShape2D = $ItemBlocker/CollisionShape2D

var fill_progress: float = 0.0
var serving_count: int = 0
var is_highlighted: bool = false
var extra_servings_per_fill: int = 0
var queued_fill_count: int = 0
var queued_yield_multipliers: Array[int] = []
var queued_divine_payloads: Array[Dictionary] = []
var serving_divine_payloads: Array[Dictionary] = []
var current_drink_item_id: StringName = &""
var is_carried := false
var drink_sprite: Sprite2D

func _ready() -> void:
	preload("res://Scripts/Facilities/FacilityItemInput.gd").attach(self)
	add_to_group("facility_layout_blockers")
	add_to_group("pickup_drop_targets")
	add_to_group("drink_barrels")
	add_to_group("movable_facilities")
	add_to_group("table_facilities")
	_apply_shape()
	drink_sprite = Sprite2D.new()
	drink_sprite.name = "FinishedDrink"
	drink_sprite.position = Vector2(0, 9)
	drink_sprite.scale = Vector2.ONE * 0.34
	add_child(drink_sprite)
	queue_redraw()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_apply_shape()
		queue_redraw()
	else:
		_advance_fill(_delta)
	if drink_sprite != null:
		drink_sprite.texture = ItemDefinitions.get_item_texture(current_drink_item_id)
		drink_sprite.visible = serving_count > 0
		preload("res://Scripts/Kitchen/DishPresentation.gd").apply(drink_sprite, current_drink_item_id)

func get_layout_footprint() -> Vector2i:
	return footprint

func get_layout_block_margin_cells() -> int:
	return interaction_block_margin_cells

func validate_placement(at: Vector2) -> bool:
	var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(self)
	var map: Node = refs.get_prototype_map() if refs != null else null
	if map == null or not map.is_point_in_kitchen_zone(at):
		return false
	var half_size: Vector2 = Vector2(get_layout_footprint()) * map.get_tile_size() * 0.5
	if not map.get_kitchen_zone_bounds().encloses(Rect2(at - half_size, half_size * 2.0)):
		return false
	return map.is_point_in_playable_area(at, half_size - Vector2.ONE * 2.0)

func is_pickup_drop_focusable(other_player: Node) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return true
	return not is_carried and visible and (can_take_item(other_player) or can_receive_item(other_player) or not other_player.is_holding_item())

func can_be_moved_by_player(_player: Node) -> bool:
	return not is_carried and is_visible_in_tree() and not preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self)

func get_facility_carry_rect_global() -> Rect2:
	return Rect2(global_position - body_size * 0.5, body_size)

func get_facility_preview_data() -> Dictionary:
	return {"body_size": body_size, "base_color": Color("8c5b38"), "accent_color": Color("cf9c54"), "outline_color": Color("452c20")}

func set_facility_carried(carried: bool) -> void:
	is_carried = carried

func can_take_item(other_player: Node) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return false
	if not visible or serving_count <= 0 or current_drink_item_id == &"":
		return false
	if other_player == null or not other_player.has_method("can_pick_up_item"):
		return false
	return other_player.can_pick_up_item(current_drink_item_id, ItemDefinitions.PROCESS_STATE_NONE)

func take_item_to_player(other_player: Node) -> bool:
	if not can_take_item(other_player):
		return false
	if not other_player.has_method("pick_up_item"):
		return false
	var picked_up: Variant = other_player.pick_up_item(
		current_drink_item_id,
		ItemDefinitions.get_item_texture(current_drink_item_id),
		ItemDefinitions.PROCESS_STATE_NONE, "", serving_divine_payloads.front() if not serving_divine_payloads.is_empty() else {}
	)
	if picked_up is bool and picked_up:
		if not serving_divine_payloads.is_empty(): serving_divine_payloads.pop_front()
		serving_count = maxi(serving_count - 1, 0)
		_clear_batch_if_empty()
		queue_redraw()
		return true
	return false

func can_receive_item(_other_player: Node) -> bool:
	return _can_insert_input(_other_player)

func receive_item_from_player(other_player: Node) -> bool:
	if not _can_insert_input(other_player):
		return false
	var plate_index: int = _plate_input_index(other_player)
	var input_id: StringName = StringName(Array(CarryItemRules.payload_from(other_player).get("items", []))[plate_index].get("item_id", &"")) if plate_index >= 0 else other_player.get_held_item_id()
	var target_drink_id := ItemDefinitions.get_barrel_drink_for_input(input_id)
	if not other_player.has_method("clear_held_item"):
		return false
	if current_drink_item_id == &"":
		current_drink_item_id = target_drink_id
	var payload := CarryItemRules.payload_from(other_player)
	var divine_source: Dictionary = Array(payload.get("items", []))[plate_index] if plate_index >= 0 else payload
	queued_divine_payloads.append({"divine_ingredient_tokens": preload("res://Scripts/Player/VanillaServiceRules.gd").collect_tokens(divine_source)})
	var owner_id := int(payload.get("serving_player_id", 0))
	var actor: Node = other_player if other_player.has_method("get_blessing_controller") else (instance_from_id(owner_id) if owner_id > 0 and is_instance_id_valid(owner_id) else null)
	var runtime: RefCounted = actor.get_blessing_controller() if actor != null else null
	var double_yield: bool = runtime != null and runtime.has_title("节约用水") and runtime.roll(0.25)
	queued_yield_multipliers.append(2 if double_yield else 1)
	if double_yield: runtime.notify_effect("节约用水", "本批酒水产量 ×2")
	queued_fill_count += 1
	preload("res://Scripts/Player/UltimateEnergyRules.gd").award(other_player, &"barrel")
	if plate_index >= 0:
		CarryItemRules.remove_plate_portion(other_player, plate_index)
	else:
		other_player.clear_held_item()
	queue_redraw()
	return true

func interact_with_player(other_player: Node) -> bool:
	if _can_insert_input(other_player):
		return receive_item_from_player(other_player)
	return _can_fill(other_player)

func process_hold_interaction(other_player: Node, delta: float) -> bool:
	if not _can_fill(other_player):
		return false
	return true

func get_interaction_progress_data(_other_player: Node) -> Dictionary:
	# Brewing runs independently; its progress stays on the barrel itself.
	return {}

func get_interaction_button_prompt(other_player: Node) -> String:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return ""
	if CarryItemRules.is_collecting(other_player) and can_take_item(other_player):
		return "J 装盘"
	if _can_insert_input(other_player):
		return "J PLACE"
	if can_take_item(other_player):
		return "J TAKE"
	return ""

func get_pickup_drop_positions() -> Array[Vector2]:
	return InteractionGeometry.grid_points(global_transform, interaction_area_center, interaction_area_size, interaction_area_columns, interaction_area_rows)

func get_interaction_rect_global() -> Rect2:
	var local_rect := Rect2(interaction_area_center - interaction_area_size * 0.5, interaction_area_size)
	var top_left := to_global(local_rect.position)
	var bottom_right := to_global(local_rect.position + local_rect.size)
	return Rect2(top_left, bottom_right - top_left).abs()

func get_pickup_drop_radius() -> float:
	return pickup_distance

func set_pickup_drop_highlight(active: bool) -> void:
	is_highlighted = active
	modulate = highlight_modulate if active else normal_modulate
	queue_redraw()

func reset_state() -> void:
	fill_progress = 0.0
	serving_count = 0
	queued_fill_count = 0
	queued_divine_payloads.clear()
	serving_divine_payloads.clear()
	queued_yield_multipliers.clear()
	current_drink_item_id = &""
	is_highlighted = false
	modulate = normal_modulate
	queue_redraw()

func set_extra_servings_per_fill(amount: int) -> void:
	extra_servings_per_fill = maxi(amount, 0)

func destroy_surface_food() -> void:
	reset_state()

func _can_fill(other_player: Node) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return false
	if not visible or serving_count >= max_servings or queued_fill_count <= 0:
		return false
	if other_player != null and other_player.has_method("is_holding_item") and other_player.is_holding_item():
		return false
	return ItemDefinitions.is_barrel_drink(current_drink_item_id)

func _advance_fill(delta: float) -> void:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return
	if not _can_fill(null):
		return
	# Brewing bubbles continue throughout the fill instead of only sounding on
	# the completion frame. AudioCue.work applies a cadence so this remains a
	# small number of pooled voices even during long brews.
	AudioCue.work(self, &"brew")
	var speed := maxf(preload("res://Scripts/Core/AttributeMath.gd").add([_get_nearby_support_fill_multiplier(), UltimateBoost.get_multiplier(self)]), 0.01)
	speed *= preload("res://Scripts/Progression/RunPenaltyRuntime.gd").factor(self, &"facility")
	fill_progress = minf(fill_progress + maxf(delta, 0.0) * speed, maxf(fill_duration, 0.01))
	queue_redraw()
	if fill_progress < fill_duration:
		return
	fill_progress = 0.0
	AudioCue.at(self, &"complete", -2.0)
	var total_servings_per_fill: int = maxi(servings_per_fill + extra_servings_per_fill, 1)
	var factor: int = queued_yield_multipliers.pop_front() if not queued_yield_multipliers.is_empty() else 1
	# Enhanced yields belong to this batch and must not be truncated by the ordinary capacity.
	serving_count += total_servings_per_fill * factor
	var divine_payload: Dictionary = queued_divine_payloads.pop_front() if not queued_divine_payloads.is_empty() else {}
	divine_payload = preload("res://Scripts/Player/VanillaServiceRules.gd").assembled(divine_payload)
	for serving_index in range(total_servings_per_fill * factor):
		serving_divine_payloads.append(divine_payload if serving_index == 0 else {})
	if drink_sprite != null:
		drink_sprite.texture = ItemDefinitions.get_item_texture(current_drink_item_id)
		drink_sprite.visible = true
		preload("res://Scripts/Kitchen/DishPresentation.gd").apply(drink_sprite, current_drink_item_id)
		preload("res://Scripts/Kitchen/DishPresentation.gd").celebrate(drink_sprite, current_drink_item_id)
	queued_fill_count = maxi(queued_fill_count - 1, 0)
	_clear_batch_if_empty()
	queue_redraw()

func _plate_input_index(other_player: Node) -> int:
	if not CarryItemRules.is_collecting(other_player):
		return -1
	var entries: Array = CarryItemRules.payload_from(other_player).get("items", [])
	for i in range(entries.size()):
		var drink_id: StringName = ItemDefinitions.get_barrel_drink_for_input(StringName(entries[i].get("item_id", &"")))
		if drink_id != &"" and (current_drink_item_id == &"" or current_drink_item_id == drink_id) and ItemDefinitions.is_raw_state(StringName(entries[i].get("process_state", &""))):
			return i
	return -1

func _can_insert_input(other_player: Node) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return false
	if CarryItemRules.is_collecting(other_player):
		return visible and queued_fill_count < 3 and _plate_input_index(other_player) >= 0
	if not visible or other_player == null:
		return false
	if not other_player.has_method("is_holding_item") or not other_player.is_holding_item():
		return false
	if not other_player.has_method("get_held_item_id") or not other_player.has_method("get_held_item_process_state"):
		return false
	var input_id: StringName = other_player.get_held_item_id()
	var target_drink_id := ItemDefinitions.get_barrel_drink_for_input(input_id)
	return (
		target_drink_id != &""
		and (current_drink_item_id == &"" or current_drink_item_id == target_drink_id)
		and ItemDefinitions.is_raw_state(other_player.get_held_item_process_state())
		and queued_fill_count < 3
	)

func _clear_batch_if_empty() -> void:
	if serving_count <= 0 and queued_fill_count <= 0 and fill_progress <= 0.0:
		current_drink_item_id = &""

func _get_nearby_support_fill_multiplier() -> float:
	return preload("res://Scripts/Core/SupportFacilityAuraQuery.gd").get_work_multiplier(get_tree(), global_position, &"get_barrel_fill_speed_multiplier")

func _apply_shape() -> void:
	var shape := RectangleShape2D.new()
	shape.size = body_size
	if collision_shape != null:
		collision_shape.shape = shape
	if item_blocker_shape != null:
		item_blocker_shape.shape = shape

func _draw() -> void:
	if serving_count > 0:
		draw_circle(Vector2(42.0, 40.0), 14.0, outline_color)
		draw_circle(Vector2(42.0, 40.0), 11.5, Color("f3dfb0"))
		var font: Font = ThemeDB.fallback_font
		var count_text: String = str(serving_count)
		var text_width: float = font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font, Vector2(42.0 - text_width * 0.5, 47.0), count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, outline_color)
	if queued_fill_count > 0 and _can_fill(null):
		var brew_ratio: float = clampf(fill_progress / maxf(fill_duration, 0.01), 0.0, 1.0)
		var brew_rect := Rect2(Vector2(-body_size.x * 0.38, body_size.y * 0.5 + 10.0), Vector2(body_size.x * 0.76, 10.0))
		preload("res://Scripts/UI/BarHudStyle.gd").draw_bar(self, brew_rect, brew_ratio, Color("edc97e"), outline_color)
