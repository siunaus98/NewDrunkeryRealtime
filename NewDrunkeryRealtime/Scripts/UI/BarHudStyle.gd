extends RefCounted

## A casing outside the track keeps thin bars and partially filled segments legible.
const OUTLINE := Color(0.02, 0.02, 0.02, 0.96)
const WIDTH := 4.0

static func add_outline(track: Control) -> void:
	var casing := Panel.new()
	casing.name = "BarCasing"
	casing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(casing)
	casing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	casing.offset_left = -WIDTH
	casing.offset_top = -WIDTH
	casing.offset_right = WIDTH
	casing.offset_bottom = WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = OUTLINE
	style.set_border_width_all(int(WIDTH))
	casing.add_theme_stylebox_override("panel", style)

static func draw_outline(canvas: CanvasItem, track: Rect2) -> void:
	canvas.draw_rect(track.grow(WIDTH * 0.5), OUTLINE, false, WIDTH)

static func draw_bar(canvas: CanvasItem, track: Rect2, ratio: float, fill: Color, background: Color) -> void:
	canvas.draw_rect(track, background)
	if ratio > 0.0:
		canvas.draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(ratio, 0.0, 1.0), track.size.y)), fill)
	draw_outline(canvas, track)
