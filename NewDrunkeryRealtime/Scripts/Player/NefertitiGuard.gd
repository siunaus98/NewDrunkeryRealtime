extends Node2D

var remaining: float = 0.0

func _process(delta: float) -> void:
	remaining = maxf(remaining - delta, 0.0)
	if remaining <= 0.0: queue_free()
	queue_redraw()

func _draw() -> void:
	if remaining > 0.0: draw_arc(Vector2(0, -35), 62, 0, TAU, 48, Color("ffe5a0"), 4, true)
