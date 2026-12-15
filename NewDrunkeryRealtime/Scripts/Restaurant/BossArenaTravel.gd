extends RefCounted

## Statues travel to a collision-checked arena entrance, never to the boss's
## body. A crowded entrance fails without moving the player or carried items.
static func current_boss(statue: Node) -> Node2D:
	var flow: Node = statue.level_flow_controller
	if flow == null or flow.get_current_level_state() not in [6, 7, 8]:
		return null
	for boss: Node2D in statue.get_tree().get_nodes_in_group("bosses"):
		if not boss.is_dead and not boss.is_queued_for_deletion():
			return boss
	return null

static func travel(statue: Node, player: CharacterBody2D) -> bool:
	var boss := current_boss(statue)
	if boss == null:
		return false
	if player.is_downed():
		return false
	if player.is_carrying_facility():
		player.show_hint("放下设施后再传送")
		return false
	var bounds: Rect2 = boss.get_movement_bounds()
	var preferred := Vector2(bounds.get_center().x, bounds.end.y - 190.0)
	var landing := preload("res://Scripts/Player/SafePlayerLanding.gd").find(player, bounds, preferred, boss)
	if landing == Vector2.INF:
		player.show_hint("战斗区入口被占据，暂时无法传送")
		return false
	player.teleport_to_safe_position(landing)
	player.grant_travel_immunity(1.0)
	player.show_hint("已抵达BOSS战斗区")
	var tutorial: Node = statue.get_tree().current_scene.get_node_or_null("TutorialController")
	if tutorial != null:
		tutorial.record_event(&"boss_travel")
	return true
