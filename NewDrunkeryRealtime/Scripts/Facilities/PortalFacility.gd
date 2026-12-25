extends "res://Scripts/Facilities/FacilityBase.gd"

var partner: Node2D
var transit: Dictionary = {}
var travel_time := 0.0
var remaining := 0.0
var pushed := false
var orb: Sprite2D
var output_arrow: Sprite2D

func _ready() -> void:
	super._ready()
	add_to_group("item_portals")
	orb = Sprite2D.new()
	orb.texture = load("res://ArtResource/Facilities/transit_orb.svg")
	orb.z_as_relative = false
	orb.z_index = 150
	add_child(orb)
	orb.hide()
	output_arrow = Sprite2D.new()
	output_arrow.name = "OutputArrow"
	output_arrow.texture = preload("res://ArtResource/Facilities/portal_output_arrow.svg")
	output_arrow.z_index = 4
	add_child(output_arrow)
	refresh_direction_art()
	status.text = ""

func refresh_direction_art() -> void:
	# A sprite is captured by both carry previews; custom _draw arrows are not.
	if is_instance_valid(output_arrow):
		output_arrow.position = direction * 64
		output_arrow.rotation = direction.angle()

func rotate_carried_facility() -> void:
	direction = direction.rotated(PI * .5).round()
	refresh_direction_art()
	queue_redraw()

func output_at(at: Vector2) -> Vector2:
	return at + direction * 128.0

func output_rect(at: Vector2) -> Rect2:
	return Rect2(output_at(at) - Vector2(63, 63), Vector2(126, 126))

func validate_placement(at: Vector2) -> bool:
	var reference: Node = refs()
	if reference == null:
		return false
	var map: Node = reference.get_prototype_map()
	var output := output_at(at)
	if not map.is_point_in_kitchen_zone(output):
		return false
	var cell: Vector2i = map.get_cell_for_point(output)
	if map.is_cell_reserved_for_fixed_layout(cell, self):
		return false
	return _exit_clear(output, false)

func _exit_clear(at: Vector2, include_units: bool, cargo_only: bool = false) -> bool:
	var reference: Node = refs()
	var map: Node = reference.get_prototype_map() if reference != null else null
	if map != null and not map.is_point_in_playable_area(at, Vector2.ONE * (32 if cargo_only else 56)):
		return false
	var shape: Shape2D
	if cargo_only:
		var circle := CircleShape2D.new()
		circle.radius = 32
		shape = circle
	else:
		var rectangle := RectangleShape2D.new()
		rectangle.size = Vector2(112, 112)
		shape = rectangle
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform.origin = at
	query.collision_mask = (1 | 2 | 4 | 8 | 16) if include_units else (4 | 16)
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 8).is_empty()

func is_busy() -> bool:
	return not transit.is_empty() or (is_instance_valid(partner) and not partner.transit.is_empty())

func can_be_moved_by_player(player: Node) -> bool:
	return not is_busy() and super.can_be_moved_by_player(player)

func can_receive_item(player: Node) -> bool:
	return active() and is_instance_valid(partner) and partner.active() and not is_busy() and (player.is_holding_item() or Upgrades.has(self, &"portal_player")) and _is_input_side(player)

func _is_input_side(player: Node2D) -> bool:
	return (player.global_position - global_position).normalized().dot(direction) < 0.6

func receive_item_from_player(player: Node) -> bool:
	if not can_receive_item(player) or not pay(player, preload("res://Scripts/Facilities/FacilityCatalog.gd").magic_cost(facility_type)):
		return false
	if not player.is_holding_item():
		var exit: Vector2 = partner.output_at(partner.global_position)
		if not partner._exit_clear(exit, true):
			return false
		player.global_position = exit
		AudioCue.at(partner, &"skill", -8.0)
		return true
	transit = Cargo.held(player)
	player.clear_held_item()
	travel_time = maxf(1.0, global_position.distance_to(partner.global_position) / (1300.0 if Upgrades.has(self, &"portal_speed") else 650.0))
	remaining = travel_time
	pushed = false
	orb.texture = Cargo.Items.get_world_item_texture(StringName(transit.item_id), transit.get("payload", {}))
	orb.scale = Vector2.ONE * 0.56
	orb.global_position = global_position
	orb.show()
	return true

func can_take_item(player: Node) -> bool:
	var sender: Node = _recoverable_sender()
	return active() and sender != null and player.can_pick_up_item(StringName(sender.transit.item_id), StringName(sender.transit.get("process_state", &"")), sender.transit.get("payload", {}))

func _recoverable_sender() -> Node:
	if not transit.is_empty(): return self
	if is_instance_valid(partner) and not partner.transit.is_empty() and partner.remaining <= 0:
		return partner
	return null

func take_item_to_player(player: Node) -> bool:
	# A blocked, interrupted or orphaned transfer is always recoverable at
	# its sending gate, including after the night-to-day transition.
	var sender: Node = _recoverable_sender()
	if not can_take_item(player) or not Cargo.give(player, sender.transit):
		return false
	sender._finish_transit()
	return true

func _finish_transit() -> void:
	transit = {}
	remaining = 0
	pushed = false
	orb.hide()
	status.text = ""

func _process(delta: float) -> void:
	super._process(delta)
	if transit.is_empty() or not is_instance_valid(partner):
		return
	if not active() or not partner.active():
		return
	remaining = maxf(remaining - delta * penalty_efficiency(), 0.0)
	orb.global_position = global_position.lerp(partner.global_position, clampf(1.0 - remaining / travel_time, 0, 1))
	var exit: Vector2 = partner.output_at(partner.global_position)
	if remaining <= 0.2 and not pushed:
		pushed = true
		for group in ["player", "enemies", "scarab_enemies"]:
			for unit: Node2D in get_tree().get_nodes_in_group(group):
				if unit.global_position.distance_to(exit) > 128:
					continue
				var away := (unit.global_position - exit).normalized()
				if away.is_zero_approx():
					away = partner.direction.orthogonal()
				if unit.has_method("apply_contact_push"):
					unit.apply_contact_push(away, 140)
				elif unit is CharacterBody2D:
					unit.move_and_collide(away * 140)
	if remaining <= 0 and partner._exit_clear(exit, true, true):
		Cargo.drop(get_parent(), exit, transit)
		AudioCue.at(partner, &"skill", -8.0)
		_finish_transit()
	status.text = "!" if remaining <= 0 and not transit.is_empty() else ""

func reset_state() -> void:
	super.reset_state()
	# Retain cargo across the phase cleanup (which removes ground items).
	# The sender always offers recovery, and a cleared exit resumes delivery.
	# Retry clearing units after a phase transition rather than preserving the
	# one-shot push flag from a blocked night transfer.
	pushed = false

func get_interaction_button_prompt(player: Node) -> String:
	if _recoverable_sender() != null: return "J 取回"
	return "J 传送玩家 / K 搬起" if not player.is_holding_item() and Upgrades.has(self, &"portal_player") else "J 传送物品 / K 搬起"

func get_interaction_magic_costs_for_player(_player: Node) -> Dictionary:
	return {"J": Upgrades.magic_cost(self, facility_type, preload("res://Scripts/Facilities/FacilityCatalog.gd").magic_cost(facility_type))} if _recoverable_sender() == null else {}

func _draw() -> void:
	super._draw()
	if active():
		draw_rect(Rect2(direction * 128 - Vector2(60, 60), Vector2(120, 120)), Color(0.35, 0.8, 0.86, 0.3), false, 3)
