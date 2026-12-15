extends Node2D

## World-sized brackets stay legible and upright after moving or rotating
## the cabinet. No collision, labels, or permanent changes to its art.
var elapsed := 0.0
var progression: RefCounted
var revealed_day := -1

static func show_for(cabinet: Node2D, state: RefCounted) -> void:
	var existing := cabinet.get_node_or_null("NewCabinetHighlight")
	if existing != null:
		return
	var hint: Node2D = load("res://Scripts/Kitchen/NewCabinetHighlight.gd").new()
	hint.name = "NewCabinetHighlight"
	hint.progression = state
	hint.revealed_day = state.day_index
	cabinet.add_child(hint)

func clear_if_day_changed(day: int) -> void:
	if day != revealed_day:
		dismiss()

func dismiss() -> void:
	hide()
	queue_free()

func _ready() -> void:
	top_level = true
	global_transform = Transform2D(0, get_parent().global_position)
	z_index = 30

func _process(delta: float) -> void:
	elapsed += delta
	if progression != null:
		clear_if_day_changed(progression.day_index)
	if is_queued_for_deletion():
		return
	global_transform = Transform2D(0, get_parent().global_position)
	visible = get_parent().is_visible_in_tree()
	queue_redraw()

func _draw() -> void:
	var pulse := .5 + .5 * sin(elapsed * TAU * .8)
	var alpha := 1.0
	var rect := Rect2(Vector2(-58, -58), Vector2(116, 116)).grow(pulse * 4)
	var tint := Color(1.0, .86, .3, (.65 + pulse * .35) * alpha)
	draw_rect(rect, Color(tint, .09 * alpha), true)
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var inward := (rect.get_center() - corner).sign()
		draw_line(corner, corner + Vector2(inward.x * 21, 0), Color(.15, .1, .03, alpha), 8, true)
		draw_line(corner, corner + Vector2(0, inward.y * 21), Color(.15, .1, .03, alpha), 8, true)
		draw_line(corner, corner + Vector2(inward.x * 21, 0), tint, 4, true)
		draw_line(corner, corner + Vector2(0, inward.y * 21), tint, 4, true)
