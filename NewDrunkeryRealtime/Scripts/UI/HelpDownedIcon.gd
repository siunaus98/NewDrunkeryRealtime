extends Control

const PLAYER = preload("res://ArtResource/Player/CBB_QQ_172x271.png")

func _draw() -> void:
	var center := size * 0.5
	# Use the actual player art, lying down, rather than an unrelated enemy.
	draw_set_transform(center + Vector2(0, 5), -PI * 0.5)
	draw_texture_rect(PLAYER, Rect2(-12, -19, 24, 38), false, Color("b6b0c7"))
	draw_set_transform(Vector2.ZERO)
	for offset: Vector2 in [Vector2(-13, -13), Vector2(0, -19), Vector2(13, -13)]:
		var at := center + offset
		draw_line(at - Vector2(3, 0), at + Vector2(3, 0), Color("ffe59b"), 2, true)
		draw_line(at - Vector2(0, 3), at + Vector2(0, 3), Color("ffe59b"), 2, true)
