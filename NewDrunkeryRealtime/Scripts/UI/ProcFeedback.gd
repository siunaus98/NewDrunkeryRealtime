extends CanvasLayer

## Short, camera-stable trigger cards. They report an already resolved result;
## neither animation timing nor dismissal can trigger gameplay a second time.
const LIFETIME := 1.5
const CARD_SIZE := Vector2(304, 57)
var actor: Node2D
var entries: Array[Dictionary] = []

static func show_for(player: Node2D, title: String, detail: String, tint := Color("f3d17b")) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree(): return
	var feedback: Node = player.get_node_or_null("ProcFeedback")
	if feedback == null:
		feedback = load("res://Scripts/UI/ProcFeedback.gd").new()
		feedback.name = "ProcFeedback"
		feedback.actor = player
		player.add_child(feedback)
	feedback.add_effect(title, detail, tint)

func _ready() -> void:
	layer = 6

func add_effect(title: String, detail: String, tint: Color) -> void:
	var card := PanelContainer.new()
	card.name = "TriggerCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	var style := StyleBoxFlat.new()
	style.bg_color = Color("243533f2")
	style.border_color = tint
	style.set_border_width_all(3)
	style.set_corner_radius_all(9)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	card.add_theme_stylebox_override("panel", style)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 0)
	for text_value: String in ["✦ " + title, detail]:
		var label := Label.new()
		label.text = text_value
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 18 if rows.get_child_count() == 0 else 16)
		label.add_theme_color_override("font_color", tint if rows.get_child_count() == 0 else Color("fff1d7"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(label)
	card.add_child(rows)
	card.set_meta("effect_title", title)
	card.set_meta("effect_detail", detail)
	add_child(card)
	entries.append({"card": card, "age": 0.0})
	_process(0.0)

func _process(delta: float) -> void:
	if not is_instance_valid(actor):
		queue_free()
		return
	var viewport := actor.get_viewport()
	var anchor: Vector2 = viewport.get_canvas_transform() * (actor.global_position + Vector2(0, -120))
	var bounds := viewport.get_visible_rect().grow(-12)
	for index in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[index]
		entry.age += delta
		var card: Control = entry.card
		if float(entry.age) >= LIFETIME:
			card.queue_free()
			entries.remove_at(index)
			continue
		var age: float = entry.age
		var pop := 1.0 + sin(clampf(age / 0.24, 0, 1) * PI) * 0.08
		card.scale = Vector2.ONE * pop
		card.modulate.a = 1.0 - smoothstep(1.05, LIFETIME, age)
		var target := anchor - Vector2(CARD_SIZE.x * 0.5, CARD_SIZE.y + index * 62.0 + minf(age * 15, 18))
		card.position = target.clamp(bounds.position, bounds.end - card.size)
