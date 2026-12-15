extends Control

func _ready() -> void:
	custom_minimum_size = Vector2(26, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func _draw() -> void:
	var gold := Color("f4d796")
	var outline := Color("172724")
	draw_arc(Vector2(13, 12), 7, PI, TAU, 20, outline, 8, true)
	draw_arc(Vector2(13, 12), 7, PI, TAU, 20, gold, 4, true)
	draw_style_box(_body(outline, gold), Rect2(2, 11, 22, 17))
	draw_circle(Vector2(13, 18), 2.2, outline, true, -1, true)
	draw_line(Vector2(13, 18), Vector2(13, 23), outline, 3, true)

static func _body(outline: Color, gold: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = gold
	style.border_color = outline
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	return style
