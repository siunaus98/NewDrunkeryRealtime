extends Control

## Shared dice art for character selection and the gameplay roll.
var face := 1:
	set(value):
		face = clampi(value, 1, 6)
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var length := minf(size.x, size.y) - 6
	var rect := Rect2((size - Vector2.ONE * length) * .5, Vector2.ONE * length)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("fff0cf")
	style.border_color = Color("59462d") if face != 6 else Color("d29235")
	style.set_border_width_all(3)
	style.set_corner_radius_all(int(length * .2))
	draw_style_box(style, rect)
	var positions: Array[Vector2] = []
	if face in [1, 3, 5]: positions.append(Vector2(.5, .5))
	if face >= 2: positions.append_array([Vector2(.25, .25), Vector2(.75, .75)])
	if face >= 4: positions.append_array([Vector2(.75, .25), Vector2(.25, .75)])
	if face == 6: positions.append_array([Vector2(.25, .5), Vector2(.75, .5)])
	for point: Vector2 in positions:
		draw_circle(rect.position + point * length, length * .075, Color("4a3628"), true, -1, true)
