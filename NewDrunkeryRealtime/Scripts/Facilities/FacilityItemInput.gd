extends Node

## Passive item input shared by belts and future transport systems.
## The host owns can_receive_item / receive_item_from_player, including costs,
## contents and capacity. This component owns geometry and transfer lifetime.
const GROUP := "facility_item_inputs"
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")

static func attach(host: Node2D) -> void:
	if Engine.is_editor_hint() or host.has_node("FacilityItemInput"):
		return
	var input: Node = load("res://Scripts/Facilities/FacilityItemInput.gd").new()
	input.name = "FacilityItemInput"
	host.add_child(input)

func _ready() -> void:
	add_to_group(GROUP)

func receiver() -> Node2D:
	return get_parent() as Node2D

func bounds() -> Rect2:
	var host := receiver()
	if host.has_method("get_conveyor_input_rect_global"):
		return host.get_conveyor_input_rect_global()
	if host.has_method("get_layout_footprint"):
		var size := Vector2(Geometry.footprint(host)) * Geometry.CELL_SIZE
		return Rect2(host.global_position - size * .5, size)
	return host.get_interaction_rect_global()

func available() -> bool:
	var host := receiver()
	if host == null or host.is_queued_for_deletion() or not host.is_visible_in_tree():
		return false
	var ancestor: Node = host
	while ancestor != null:
		if ancestor.has_meta("facility_carrier") or ancestor.get("is_carried") == true:
			return false
		ancestor = ancestor.get_parent()
	return not preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(host)

func receive(carrier: Node2D, input_point: Vector2 = Vector2.INF) -> bool:
	var host := receiver()
	if not available():
		return false
	if host.has_method("receive_conveyor_item"):
		if input_point == Vector2.INF or not host.receive_conveyor_item(carrier, input_point):
			return false
		if not carrier.is_transportable_item():
			carrier.queue_free()
		return true
	if not host.has_method("receive_item_from_player") or not host.can_receive_item(carrier):
		return false
	var before: Dictionary = preload("res://Scripts/Facilities/FacilityItems.gd").held(carrier)
	var receipt: Dictionary = carrier.conveyor_input_receipts.get(host.get_instance_id(), {})
	# A duplicator intentionally leaves the original on the belt. Do not
	# re-trigger it every physics tick while that same original waits here.
	if not receipt.is_empty() and receipt.host.get_ref() == host and receipt.item == before:
		return false
	if not host.receive_item_from_player(carrier):
		return false
	if not carrier.is_transportable_item():
		carrier.queue_free()
	elif preload("res://Scripts/Facilities/FacilityItems.gd").held(carrier) == before:
		carrier.conveyor_input_receipts[host.get_instance_id()] = {"host": weakref(host), "item": before}
	return true
