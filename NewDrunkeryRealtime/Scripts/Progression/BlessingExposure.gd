extends Node

var remaining := 3.0

static func apply(target: Node) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion(): return
	var effect := target.get_node_or_null("BlessingExposure")
	if effect == null:
		effect = load("res://Scripts/Progression/BlessingExposure.gd").new()
		effect.name = "BlessingExposure"
		target.add_child(effect)
	effect.remaining = 3.0

static func multiplier(target: Node) -> float:
	var effect := target.get_node_or_null("BlessingExposure")
	return 1.5 if effect != null and not effect.is_queued_for_deletion() and effect.remaining > 0 else 1.0

func _process(delta: float) -> void:
	remaining = maxf(remaining - delta, 0)
	if remaining <= 0: queue_free()
