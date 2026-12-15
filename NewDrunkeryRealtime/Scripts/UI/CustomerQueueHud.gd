extends CanvasLayer

const Style = preload("res://Scripts/UI/AtelierStyle.gd")

class QueueIcon extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(42, 46)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# A small queue of people, with the first guest in the foreground.
		for x: float in [31.0, 21.0, 10.0]:
			var tint := Color("f6d99a") if x == 10 else Color("b39469")
			draw_circle(Vector2(x, 13), 6, tint)
			var shape := StyleBoxFlat.new()
			shape.bg_color = tint
			shape.set_corner_radius_all(5)
			draw_style_box(shape, Rect2(x - 7, 22, 14, 17))

var root: Control
var panel: PanelContainer
var count_label: Label
var seconds_label: Label
var loss_label: Label
var patience: ProgressBar
var border: StyleBoxFlat
var pulse: Tween
var notice_remaining: float = 0.0

func _ready() -> void:
	layer = 34
	process_mode = Node.PROCESS_MODE_PAUSABLE
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var anchor := CenterContainer.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -186
	anchor.offset_bottom = -100
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(anchor)
	panel = PanelContainer.new()
	panel.name = "CustomerQueueWarning"
	panel.custom_minimum_size = Vector2(310, 76)
	border = Style.panel()
	border.border_color = Color("efbb68")
	border.content_margin_left = 12
	border.content_margin_right = 12
	border.content_margin_top = 9
	border.content_margin_bottom = 9
	panel.add_theme_stylebox_override("panel", border)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(QueueIcon.new())
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 5)
	row.add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	count_label = _label(25, Color("f3e7cb"))
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(count_label)
	seconds_label = _label(25, Color("f3e7cb"))
	header.add_child(seconds_label)
	patience = ProgressBar.new()
	patience.custom_minimum_size.y = 14
	patience.show_percentage = false
	patience.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("171f1e")
	background.set_corner_radius_all(5)
	patience.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("efb95e")
	fill.set_corner_radius_all(5)
	patience.add_theme_stylebox_override("fill", fill)
	column.add_child(patience)
	preload("res://Scripts/UI/BarHudStyle.gd").add_outline(patience)
	loss_label = _label(23, Color("ff9985"))
	loss_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(loss_label)
	hide()

func _label(font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _process(delta: float) -> void:
	notice_remaining = maxf(notice_remaining - delta, 0.0)

func announce_arrival() -> void:
	if pulse != null and pulse.is_valid():
		pulse.kill()
	border.border_color = Color("fff0b0")
	pulse = create_tween()
	pulse.tween_property(border, "border_color", Color("ff9c48"), 0.28)
	pulse.tween_property(border, "border_color", Color("efbb68"), 0.28)
	pulse.set_loops(3)

func announce_loss(penalty: int, protected: bool = false) -> void:
	loss_label.text = "◇" if protected else "−%d" % penalty
	# Losses affect the existing reputation HUD; this badge avoids prose.
	notice_remaining = 2.5

func update_queue(data: Dictionary, service_active: bool) -> void:
	var waiting := bool(data.get("waiting", false))
	visible = service_active and (waiting or notice_remaining > 0.0)
	if not visible:
		return
	var remaining := float(data.get("remaining", 0.0))
	count_label.text = "×%d" % int(data.get("count", 0))
	count_label.tooltip_text = "等位人数：%d" % int(data.get("count", 0))
	seconds_label.text = "%ds" % ceili(remaining) if waiting else ""
	patience.visible = waiting
	patience.value = 100.0 * remaining / maxf(float(data.get("duration", 1.0)), 0.001)
	patience.modulate = Color("ff7967") if remaining <= 10.0 else Color.WHITE
	seconds_label.modulate = patience.modulate
	loss_label.visible = notice_remaining > 0.0

func clear_notice() -> void:
	notice_remaining = 0.0
	hide()
