extends Node

const Spawn = preload("res://Scripts/Facilities/FacilitySpawnQuery.gd")
var flow: Node
var pending: Dictionary = {}
var retry_remaining := 0.0
var synced := false
var pending_cursor := 0
const MAX_PLACEMENT_QUERIES_PER_TICK := 12

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func clear_new_cabinet_highlights() -> void:
	# Night planning already uses the upcoming day's index. Beginning prep,
	# rather than waiting for another index increment, expires its new-box hints.
	for cabinet: Node in get_tree().get_nodes_in_group("storage_facilities"):
		var hint := cabinet.get_node_or_null("NewCabinetHighlight")
		if hint != null:
			hint.dismiss()
	# A blocked reveal may finish after prep starts; it must not revive the hint.
	for id: int in pending:
		pending[id]["highlight"] = false

func sync(host: Node, ingredient_ids: Array[StringName]) -> void:
	flow = host
	if flow.has_method("reconcile_removed_menu_ingredients"):
		flow.reconcile_removed_menu_ingredients(ingredient_ids)
	# Hide all obsolete fixtures before searching, so iteration order does not
	# keep a box occupying a cell that this same update is about to release.
	for cabinet: Node2D in get_tree().get_nodes_in_group("storage_facilities"):
		if not cabinet.has_method("set_menu_allowed_item_ids"): continue
		var hint := cabinet.get_node_or_null("NewCabinetHighlight")
		if hint != null:
			hint.clear_if_day_changed(flow.progression_state.day_index)
		var needed: bool = cabinet.stored_item_id in ingredient_ids
		var was_visible := cabinet.visible or cabinet.has_meta("facility_carrier")
		cabinet.set_menu_allowed_item_ids(ingredient_ids)
		if not needed:
			pending.erase(cabinet.get_instance_id())
			if cabinet.has_meta("facility_carrier"):
				var carrier: Node = cabinet.get_meta("facility_carrier").get_ref()
				if is_instance_valid(carrier): carrier.facility_carry_controller.cancel_carry()
			flow._set_runtime_facility_visible(cabinet, false)
		elif not was_visible and not pending.has(cabinet.get_instance_id()):
			pending[cabinet.get_instance_id()] = {
				"cabinet": weakref(cabinet),
				"preferred": cabinet.global_position,
				"highlight": synced,
				"candidates": Spawn.nearby_candidates(cabinet, flow.level_refs.get_prototype_map(), cabinet.global_position),
				"next_candidate": 0,
				"candidate_stage": 0,
				"retry_after": 0.0
			}
		elif not pending.has(cabinet.get_instance_id()) and not cabinet.has_meta("facility_carrier"):
			flow._set_runtime_facility_visible(cabinet, true)
	retry_pending()
	if not pending.is_empty(): call_deferred("retry_pending")
	synced = true

func retry_pending() -> void:
	if flow == null or flow.level_refs == null: return
	var map: Node2D = flow.level_refs.get_prototype_map()
	if map == null: return
	var ids: Array = pending.keys()
	if ids.is_empty(): return
	var query_budget := MAX_PLACEMENT_QUERIES_PER_TICK
	var start := pending_cursor % ids.size()
	for offset in range(ids.size()):
		if query_budget <= 0: break
		var id: int = ids[(start + offset) % ids.size()]
		var entry: Dictionary = pending[id]
		var cabinet: Node2D = entry.cabinet.get_ref()
		if not is_instance_valid(cabinet) or cabinet.is_queued_for_deletion():
			pending.erase(id)
			continue
		preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(cabinet)
		if float(entry.get("retry_after", 0.0)) > 0.0:
			continue
		var candidates: Array[Vector2] = entry.get("candidates", [])
		var next_candidate := int(entry.get("next_candidate", 0))
		if next_candidate >= candidates.size():
			var stage := int(entry.get("candidate_stage", 0)) + 1
			if stage == 1:
				candidates = Spawn.ordered_candidates(cabinet, map, entry.preferred)
			elif stage == 2:
				candidates = Spawn.ordered_candidates(cabinet, map, entry.preferred, true)
			else:
				# All nearby, kitchen, and outdoor cells are blocked. Retry the
				# inexpensive local ring after players move equipment or clear space.
				candidates = Spawn.nearby_candidates(cabinet, map, entry.preferred)
				stage = 0
				entry["retry_after"] = 1.0
			entry["candidates"] = candidates
			entry["next_candidate"] = 0
			entry["candidate_stage"] = stage
			next_candidate = 0
			if stage == 0:
				pending[id] = entry
				continue
		var result := Spawn.find_clear_candidate(cabinet, map, candidates, next_candidate, query_budget)
		query_budget -= int(result.get("checked", 0))
		var at: Vector2 = result.get("position", Vector2.INF)
		entry["next_candidate"] = int(result.get("next_index", next_candidate))
		pending[id] = entry
		if at == Vector2.INF:
			continue
		cabinet.global_position = at
		flow._set_runtime_facility_visible(cabinet, true)
		preload("res://Scripts/Facilities/FacilityGeometry.gd").refresh_footprint(cabinet)
		for player: Node in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(player) and player.has_method("eject_from_facility_if_needed"):
				player.eject_from_facility_if_needed(cabinet)
		var fixture_rect := Rect2(at - Vector2(preload("res://Scripts/Facilities/FacilityGeometry.gd").footprint(cabinet)) * map.get_tile_size() * 0.5, Vector2(preload("res://Scripts/Facilities/FacilityGeometry.gd").footprint(cabinet)) * map.get_tile_size())
		for item: Node in get_tree().get_nodes_in_group("loose_items"):
			if not is_instance_valid(item) or not item.has_method("apply_conveyor_obstacle_motion"):
				continue
			var center: Vector2 = item.get_push_center() if item.has_method("get_push_center") else item.global_position
			var radius := float(item.get("collision_radius")) if item.get("collision_radius") != null else 22.0
			if not fixture_rect.grow(radius).has_point(center):
				continue
			var edge_distances := [
				{"distance": center.x - fixture_rect.position.x, "direction": Vector2.LEFT},
				{"distance": fixture_rect.end.x - center.x, "direction": Vector2.RIGHT},
				{"distance": center.y - fixture_rect.position.y, "direction": Vector2.UP},
				{"distance": fixture_rect.end.y - center.y, "direction": Vector2.DOWN}
			]
			edge_distances.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance))
			var push_direction: Vector2 = edge_distances[0].direction
			var push_distance := maxf(float(edge_distances[0].distance), 0.0) + radius + 8.0
			item.apply_conveyor_obstacle_motion(push_direction * push_distance)
		if entry.highlight:
			preload("res://Scripts/Kitchen/NewCabinetHighlight.gd").show_for(cabinet, flow.progression_state)
			preload("res://Scripts/UI/CabinetSpawnNotice.gd").show_for(cabinet)
		pending.erase(id)
	pending_cursor = (start + 1) % maxi(ids.size(), 1)

func _process(delta: float) -> void:
	if pending.is_empty(): return
	for id: int in pending:
		pending[id]["retry_after"] = maxf(float(pending[id].get("retry_after", 0.0)) - delta, 0.0)
	retry_remaining -= delta
	if retry_remaining <= 0:
		retry_remaining = .16
		retry_pending()
