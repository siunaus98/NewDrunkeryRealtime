extends RefCounted

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

## Owns carry state and commits placement. Geometry is read-only; the player
## supplies permissions and input; preview_changed notifies the visual controller.
const PlacementQuery = preload("res://Scripts/Player/FacilityPlacementQuery.gd")
signal preview_changed

var player: Node2D
var carried_facility: Node2D
var original_position: Vector2 = Vector2.ZERO
var original_visible: bool = true
var original_rotation: float = 0.0
var original_quarter_turn: int = 0
var original_direction_state: Dictionary = {}
var collision_states: Array[Dictionary] = []
var placement_rect: Rect2 = Rect2()
var placement_position: Vector2 = Vector2.ZERO
var can_place: bool = false
var sprite_previews: Array[Dictionary] = []
var original_sprite_previews: Array[Dictionary] = []
var original_footprint: Vector2i = Vector2i.ONE
var original_fallback_data: Dictionary = {}

func setup(new_player: Node2D) -> void:
	player = new_player

func tick(rearrange_allowed: bool) -> void:
	if not is_instance_valid(player):
		return
	if not is_carrying():
		if not collision_states.is_empty() or can_place:
			_restore_collision_states()
			_clear_carry()
		return
	if not rearrange_allowed:
		cancel_carry()
		return
	refresh_placement()

func is_carrying() -> bool:
	return is_instance_valid(carried_facility)

func get_carried_facility() -> Node2D:
	return carried_facility

func get_original_position() -> Vector2:
	return original_position

func get_placement_rect() -> Rect2:
	return placement_rect

func get_placement_position() -> Vector2:
	return placement_position

func can_place_facility() -> bool:
	return can_place

func calculate_placement() -> Dictionary:
	if not is_carrying():
		return {"valid": false}
	return PlacementQuery.calculate(player, carried_facility)

func refresh_placement() -> void:
	var result := calculate_placement()
	placement_rect = result.get("rect", Rect2())
	placement_position = result.get("position", Vector2.ZERO)
	can_place = bool(result.get("valid", false))

func pick_up(facility: Node2D) -> bool:
	if not is_instance_valid(player) or player.is_holding_item() or is_carrying() or not is_instance_valid(facility):
		return false
	if facility.has_method("can_be_moved_by_player") and not facility.can_be_moved_by_player(player):
		return false
	preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(facility)
	carried_facility = facility
	facility.set_meta("facility_carrier", weakref(player))
	original_position = facility.global_position
	original_visible = facility.visible
	original_rotation = facility.rotation
	original_quarter_turn = int(facility.get_meta("facility_quarter_turn", 0))
	original_direction_state.clear()
	for property_name: String in ["direction", "direction_quarter_turn", "conveyor_direction"]:
		if facility.get(property_name) != null:
			original_direction_state[property_name] = facility.get(property_name)
	collision_states = _disable_facility_collision(facility)
	capture_preview(facility)
	original_sprite_previews = sprite_previews.duplicate(true)
	original_footprint = preload("res://Scripts/Facilities/FacilityGeometry.gd").footprint(facility)
	original_fallback_data = facility.get_facility_preview_data().duplicate(true) if facility.has_method("get_facility_preview_data") else {}
	if not original_fallback_data.has("body_size") and facility.get("body_size") is Vector2:
		original_fallback_data["body_size"] = facility.get("body_size")
	original_fallback_data["conveyor_direction"] = facility.get("conveyor_direction") if facility.get("conveyor_direction") != null else 1
	if facility.has_method("set_facility_carried"):
		facility.set_facility_carried(true)
	if facility.has_method("set_pickup_drop_highlight"):
		facility.set_pickup_drop_highlight(false)
	facility.visible = false
	refresh_placement()
	preview_changed.emit()
	AudioCue.at(player, &"pickup", -5.0)
	_record_tutorial_action(facility, &"pickup")
	return true

func try_place(rearrange_allowed: bool) -> Node2D:
	tick(rearrange_allowed)
	if not is_carrying() or not can_place:
		return null
	# Reject a trapping drop only when there is nowhere safe to relocate the
	# player. Do this before restoring the fixture's blocking collision.
	if player.has_method("_find_safe_player_position_after_facility_place") and not player._has_facility_escape_space(player.global_position, carried_facility, placement_position):
		if player._find_safe_player_position_after_facility_place(carried_facility, placement_position) == Vector2.INF:
			return null
	# tick() revalidates against current geometry immediately before commit.
	var placed := carried_facility
	_finish_carry(placement_position)
	_record_tutorial_action(placed, &"place")
	AudioCue.at(player, &"drop", -3.0)
	return placed

func cancel_carry() -> void:
	if is_carrying():
		carried_facility.rotation = original_rotation
		carried_facility.set_meta("facility_quarter_turn", original_quarter_turn)
		for property_name: String in original_direction_state:
			carried_facility.set(property_name, original_direction_state[property_name])
		if carried_facility.has_method("refresh_direction_art"): carried_facility.refresh_direction_art()
		if carried_facility.has_method("_refresh_art"): carried_facility._refresh_art()
		if carried_facility.has_method("_apply_shape"): carried_facility._apply_shape()
	_finish_carry(original_position)

func _finish_carry(position: Vector2) -> void:
	var placed: Node2D = carried_facility
	if is_carrying():
		carried_facility.remove_meta("facility_carrier")
		if carried_facility.has_method("set_facility_carried"):
			carried_facility.set_facility_carried(false)
		carried_facility.global_position = position
		carried_facility.visible = original_visible
	_restore_collision_states()
	if is_instance_valid(placed):
		preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(placed)
		if player.has_method("eject_from_facility_if_needed"):
			player.eject_from_facility_if_needed(placed)
	_clear_carry()

func _clear_carry() -> void:
	carried_facility = null
	original_position = Vector2.ZERO
	original_visible = true
	original_direction_state.clear()
	original_sprite_previews.clear()
	original_footprint = Vector2i.ONE
	original_fallback_data.clear()
	collision_states.clear()
	placement_rect = Rect2()
	placement_position = Vector2.ZERO
	can_place = false
	clear_preview()
	preview_changed.emit()

func rotate_carried_facility() -> bool:
	if not is_carrying():
		return false
	if not preload("res://Scripts/Facilities/FacilityGeometry.gd").rotate_facility(carried_facility):
		return false
	preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(carried_facility)
	AudioCue.at(player, &"ui_tab", -5.0)
	capture_preview(carried_facility)
	refresh_placement()
	preview_changed.emit()
	_record_tutorial_action(carried_facility, &"rotate")
	return true

func _record_tutorial_action(facility: Node, action: StringName) -> void:
	var tutorial: Node = player.get_parent().get_node_or_null("TutorialController")
	if tutorial != null and tutorial.has_method("record_facility_action"):
		tutorial.record_facility_action(facility, action)

func capture_preview(facility: Node2D) -> void:
	clear_preview()
	if is_instance_valid(facility):
		_capture_facility_sprite_previews(facility, facility.global_position)

func clear_preview() -> void:
	sprite_previews.clear()

func _disable_facility_collision(root: Node) -> Array[Dictionary]:
	var saved_states: Array[Dictionary] = []
	_disable_facility_collision_recursive(root, saved_states)
	return saved_states

func _disable_facility_collision_recursive(node: Node, saved_states: Array[Dictionary]) -> void:
	if node is CollisionObject2D:
		var collision_object := node as CollisionObject2D
		saved_states.append({
			"node": collision_object,
			"collision_layer": collision_object.collision_layer,
			"collision_mask": collision_object.collision_mask
		})
		collision_object.collision_layer = 0
		collision_object.collision_mask = 0
	for child in node.get_children():
		_disable_facility_collision_recursive(child, saved_states)

func _restore_collision_states() -> void:
	for state in collision_states:
		var saved_node: Variant = state.get("node", null)
		if not is_instance_valid(saved_node):
			continue
		var node := saved_node as CollisionObject2D
		node.collision_layer = int(state.get("collision_layer", node.collision_layer))
		node.collision_mask = int(state.get("collision_mask", node.collision_mask))
	collision_states.clear()

func get_sprite_previews() -> Array[Dictionary]:
	return sprite_previews

func get_original_sprite_previews() -> Array[Dictionary]:
	return original_sprite_previews

func get_original_footprint() -> Vector2i:
	return original_footprint

func get_original_fallback_data() -> Dictionary:
	return original_fallback_data

func _capture_facility_sprite_previews(node: Node, facility_origin: Vector2) -> void:
	if node is Sprite2D:
		var sprite_node := node as Sprite2D
		if sprite_node.texture != null and sprite_node.visible:
			var source_size: Vector2 = sprite_node.region_rect.size if sprite_node.region_enabled else sprite_node.texture.get_size()
			if source_size.x > 0.0 and source_size.y > 0.0:
				var silhouette_texture: Texture2D = _create_facility_silhouette_texture(sprite_node.texture, sprite_node.region_enabled, sprite_node.region_rect)
				var uses_silhouette: bool = silhouette_texture != null
				var relative_transform := sprite_node.global_transform
				relative_transform.origin -= facility_origin
				sprite_previews.append({
					"transform": relative_transform,
					"draw_rect": sprite_node.get_rect(),
					"centered": sprite_node.centered,
					"texture": sprite_node.texture,
					"silhouette_texture": silhouette_texture,
					"relative_position": sprite_node.global_position - facility_origin,
					"offset": sprite_node.offset,
					"scale": sprite_node.global_scale,
					"rotation": sprite_node.global_rotation,
					"source_size": source_size,
					"region_enabled": sprite_node.region_enabled,
					"region_rect": sprite_node.region_rect,
					"silhouette_region_enabled": false if uses_silhouette else sprite_node.region_enabled,
					"silhouette_region_rect": Rect2(Vector2.ZERO, source_size) if uses_silhouette else sprite_node.region_rect,
					"flip_h": sprite_node.flip_h,
					"flip_v": sprite_node.flip_v
				})
	for child in node.get_children():
		_capture_facility_sprite_previews(child, facility_origin)

func _create_facility_silhouette_texture(texture: Texture2D, region_enabled: bool, region_rect: Rect2) -> Texture2D:
	var source_image: Image = texture.get_image()
	if source_image == null or source_image.is_empty():
		return null
	var image_rect := Rect2i(Vector2i.ZERO, source_image.get_size())
	if region_enabled:
		var requested_rect := Rect2i(Vector2i(region_rect.position), Vector2i(region_rect.size))
		image_rect = requested_rect.intersection(image_rect)
	if image_rect.size.x <= 0 or image_rect.size.y <= 0:
		return null
	var silhouette_image := Image.create(image_rect.size.x, image_rect.size.y, false, Image.FORMAT_RGBA8)
	for y in range(image_rect.size.y):
		for x in range(image_rect.size.x):
			var source_color: Color = source_image.get_pixel(image_rect.position.x + x, image_rect.position.y + y)
			silhouette_image.set_pixel(x, y, Color(1.0, 1.0, 1.0, source_color.a))
	return ImageTexture.create_from_image(silhouette_image)

