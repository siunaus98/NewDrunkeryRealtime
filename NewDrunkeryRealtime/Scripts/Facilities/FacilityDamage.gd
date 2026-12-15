extends RefCounted

## Facility damage has no player attack-stat or on-hit blessing calculation.
## receive_hit still applies debuffs that belong to the enemy itself.
static func hit(target: Node, amount: int, direction: Vector2, kind: StringName) -> void:
	if target.is_in_group("player") and target.has_method("take_damage"):
		target.take_damage(amount, direction, kind)
	elif target.has_method("receive_hit"):
		target.receive_hit(amount, direction)
	elif target.has_method("take_damage"):
		target.take_damage(amount, direction, kind)
