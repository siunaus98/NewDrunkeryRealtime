extends Node2D

var elapsed := 0.0

func _ready() -> void:
	z_index = 20

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > .8:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var t := clampf(elapsed / .8, 0, 1)
	for index in range(8):
		var angle := index * TAU / 8
		var at := Vector2(cos(angle) * 60 * t, sin(angle) * 22 * t)
		draw_circle(at, 15 * (1 - t) + 3, Color(.88, .70, .38, (1 - t) * .7))
