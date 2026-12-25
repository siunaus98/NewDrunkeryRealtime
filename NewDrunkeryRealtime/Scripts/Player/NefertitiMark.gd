extends Node2D

var remaining: float = 6.0

func _process(delta: float) -> void:
	remaining = maxf(remaining - delta, 0.0)
	if remaining <= 0.0: queue_free()
	queue_redraw()

func _draw() -> void:
	if remaining <= 0.0: return
	draw_arc(Vector2(0, -42), 25, 0, TAU, 32, Color("ffcb7b"), 3, true)
	draw_line(Vector2(-33, -42), Vector2(-15, -42), Color("ffcb7b"), 3)
	draw_line(Vector2(15, -42), Vector2(33, -42), Color("ffcb7b"), 3)
