extends RefCounted

static func damage_multiplier(target: Node) -> float:
	var effect := target.get_node_or_null("NefertitiMark")
	return 1.25 if effect != null and not effect.is_queued_for_deletion() and effect.remaining > 0 else 1.0

static func mark(target: Node) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion(): return
	var effect: Node = target.get_node_or_null("NefertitiMark")
	if effect == null or effect.is_queued_for_deletion():
		if effect != null: target.remove_child(effect)
		effect = load("res://Scripts/Player/NefertitiMark.gd").new()
		effect.name = "NefertitiMark"
		target.add_child(effect)
	effect.remaining = 6.0

static func guard(actor: Node, seconds: float) -> void:
	if not is_instance_valid(actor) or actor.is_downed(): return
	var effect: Node = actor.get_node_or_null("NefertitiGuard")
	if effect == null or effect.is_queued_for_deletion():
		if effect != null: actor.remove_child(effect)
		effect = load("res://Scripts/Player/NefertitiGuard.gd").new()
		effect.name = "NefertitiGuard"
		actor.add_child(effect)
	effect.remaining = maxf(effect.remaining, seconds)
	actor.clear_hostile_control()

static func protected(actor: Node) -> bool:
	var effect: Node = actor.get_node_or_null("NefertitiGuard")
	if effect != null and not effect.is_queued_for_deletion() and effect.remaining > 0: return true
	var skills: Variant = actor.get("skill_controller")
	return skills != null and skills.nfertiti != null and skills.nfertiti.motion_active()

static func enemy(target: Node) -> bool:
	return is_instance_valid(target) and target is Node2D and not target.is_queued_for_deletion() and (target.is_in_group("enemies") or target.is_in_group("scarab_enemies")) and not bool(target.get("is_dead")) and target.has_method("receive_hit")

static func hit(player: Node, target: Node2D, multiplier: float) -> Dictionary:
	if not enemy(target): return {"hit": false, "damage": 0, "kill": false}
	var health: Variant = target.get("current_health")
	var before := int(health) if health != null else 0
	var light_hits: Variant = target.get("light_hits")
	var count_before := int(light_hits) if light_hits != null else 0
	var damage := roundi(player.combat_controller.get_current_attack_damage() * multiplier)
	var direction: Vector2 = player.global_position.direction_to(target.global_position)
	if target.has_method("receive_player_hit"): target.receive_player_hit(damage, direction, player, false)
	else: target.receive_hit(damage, direction)
	var killed := bool(target.get("is_dead"))
	var actual := maxi(before - int(target.get("current_health")), 0) if health != null else 0
	var landed := actual > 0 or killed
	if light_hits != null: landed = landed or int(target.get("light_hits")) > count_before
	if killed:
		preload("res://Scripts/Player/UltimateEnergyRules.gd").award(player, &"kill", {"enemy_type": target.get_meta("enemy_type", &"chaser"), "source_region": target.get_meta("spawn_region", &"near")})
	elif landed: preload("res://Scripts/Player/UltimateEnergyRules.gd").award(player, &"light_hit")
	return {"hit": landed, "damage": actual, "kill": killed}
