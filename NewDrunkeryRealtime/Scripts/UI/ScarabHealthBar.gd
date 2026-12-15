extends Control

## Three hits are easier to read than numeric HP on a tiny kitchen intruder.
const SEGMENTS := 3
const SEGMENT_SIZE := Vector2(22, 10)
const GAP := 4.0
var remaining := 3.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(SEGMENTS * SEGMENT_SIZE.x + (SEGMENTS - 1) * GAP, SEGMENT_SIZE.y)
	z_index = 30

func set_remaining(value: float) -> void:
	remaining = clampf(value, 0.0, float(SEGMENTS))
	queue_redraw()

func _draw() -> void:
	for index in range(SEGMENTS):
		var slot := Rect2(Vector2(index * (SEGMENT_SIZE.x + GAP), 0), SEGMENT_SIZE)
		draw_rect(slot, Color("493e3b"))
		var fraction := clampf(remaining - index, 0.0, 1.0)
		if fraction > 0:
			draw_rect(Rect2(slot.position, Vector2(slot.size.x * fraction, slot.size.y)), Color("ef766d"))
			draw_line(slot.position + Vector2(1, 1), slot.position + Vector2(slot.size.x * fraction - 1, 1), Color("ffd4a2"), 1)
		preload("res://Scripts/UI/BarHudStyle.gd").draw_outline(self, slot)
