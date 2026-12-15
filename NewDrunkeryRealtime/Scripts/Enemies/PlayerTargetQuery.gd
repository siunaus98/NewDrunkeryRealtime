extends RefCounted

## Keep cached AI targets, homing attacks and multiplayer selection consistent.
static func can_target(actor: Node) -> bool:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		return false
	if actor.has_method("is_enemy_targetable"):
		return actor.is_enemy_targetable()
	return not (actor.has_method("is_downed") and actor.is_downed())

static func find_player(source: Node2D) -> Node2D:
	var nearest: Node2D
	var distance := INF
	for actor: Node in source.get_tree().get_nodes_in_group("player"):
		if not actor is Node2D or not can_target(actor):
			continue
		var next_distance := source.global_position.distance_squared_to(actor.global_position)
		if next_distance < distance:
			nearest = actor
			distance = next_distance
	return nearest
