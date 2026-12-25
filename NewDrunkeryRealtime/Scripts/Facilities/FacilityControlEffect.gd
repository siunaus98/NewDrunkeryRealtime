extends Node2D

var root_remaining := 0.0
var vulnerable_remaining := 0.0
var slow_remaining := 0.0
var slow_duration := 1.0
var slow_factor := 1.0
var permanent_factor := 1.0
var vulnerable_multiplier := 1.0
var constant_slow := false

static func attach(target: Node, root_seconds: float, vulnerable: float = 0.0, slow: float = 1.0, slow_seconds: float = 0.0, permanent: bool = false, damage_multiplier: float = 1.5, fixed_slow: bool = false) -> void:
	if target.has_method("is_control_immune") and target.is_control_immune():
		return
	var effect: Node = target.get_node_or_null("FacilityControlEffect")
	if effect == null:
		effect = load("res://Scripts/Facilities/FacilityControlEffect.gd").new()
		effect.name = "FacilityControlEffect"
		target.add_child(effect)
	effect.root_remaining = maxf(effect.root_remaining, root_seconds)
	if vulnerable > 0.0:
		effect.vulnerable_multiplier = maxf(effect.vulnerable_multiplier, damage_multiplier) if effect.vulnerable_remaining > 0.0 else damage_multiplier
		effect.vulnerable_remaining = maxf(effect.vulnerable_remaining, vulnerable)
	if permanent:
		effect.permanent_factor = minf(effect.permanent_factor, slow)
	else:
		effect.constant_slow = fixed_slow
		effect.slow_factor = minf(effect.slow_factor, slow)
		effect.slow_remaining = maxf(effect.slow_remaining, slow_seconds)
		effect.slow_duration = maxf(effect.slow_duration, slow_seconds)

static func rooted(target: Node) -> bool:
	var effect: Node = target.get_node_or_null("FacilityControlEffect")
	return effect != null and not effect.is_queued_for_deletion() and effect.root_remaining > 0

static func speed(target: Node) -> float:
	var effect: Node = target.get_node_or_null("FacilityControlEffect")
	if effect == null:
		return 1.0
	if effect.is_queued_for_deletion():
		return 1.0
	if effect.root_remaining > 0:
		return 0.0
	if effect.constant_slow and effect.slow_remaining > 0.0:
		return minf(effect.permanent_factor, effect.slow_factor)
	return minf(effect.permanent_factor, lerpf(1.0, effect.slow_factor, clampf(effect.slow_remaining / effect.slow_duration, 0, 1)))

static func get_damage_multiplier(target: Node) -> float:
	var effect: Node = target.get_node_or_null("FacilityControlEffect")
	var vulnerable: float = effect.vulnerable_multiplier if effect != null and not effect.is_queued_for_deletion() and effect.vulnerable_remaining > 0 else 1.0
	return vulnerable + preload("res://Scripts/Progression/BlessingExposure.gd").multiplier(target) - 1.0 + preload("res://Scripts/Player/NefertitiRules.gd").damage_multiplier(target) - 1.0

static func damage(target: Node, amount: int) -> int:
	return roundi(amount * maxf(get_damage_multiplier(target), 0.01))

static func hit_weight(target: Node) -> float:
	var effect: Node = target.get_node_or_null("FacilityControlEffect")
	return (effect.vulnerable_multiplier if effect != null and not effect.is_queued_for_deletion() and effect.vulnerable_remaining > 0 else 1.0) + preload("res://Scripts/Player/NefertitiRules.gd").damage_multiplier(target) - 1.0

func _process(delta: float) -> void:
	root_remaining = maxf(root_remaining - delta, 0)
	vulnerable_remaining = maxf(vulnerable_remaining - delta, 0)
	slow_remaining = maxf(slow_remaining - delta, 0)
	queue_redraw()
	if root_remaining <= 0 and vulnerable_remaining <= 0 and slow_remaining <= 0 and permanent_factor >= 1:
		queue_free()

func _draw() -> void:
	var parent_scale: Vector2 = get_parent().global_scale
	scale = Vector2.ONE / parent_scale
	var color := Color("81d7d0") if root_remaining > 0 else Color("ba986a")
	draw_arc(Vector2(0, 12), 38, 0, TAU, 24, color, 4, true)
	if root_remaining > 0:
		for x in [-24, 0, 24]:
			draw_line(Vector2(x, -35), Vector2(-x, 28), color, 3)
