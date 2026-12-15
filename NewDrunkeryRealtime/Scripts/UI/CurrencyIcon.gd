extends Control

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var center := size * .5
	var radius := minf(size.x, size.y) * .44
	draw_circle(center + Vector2(1, 2), radius, Color("75502a"))
	draw_circle(center, radius, Color("e9b84e"))
	draw_arc(center, radius - 3, 0, TAU, 32, Color("fff0a0"), 2, true)
	draw_line(center + Vector2(-2, -radius * .45), center + Vector2(2, radius * .45), Color("996325"), 3, true)
