extends CanvasLayer

signal finished
var elapsed := 0.0
var was_paused := false
var veil: ColorRect
var card: PanelContainer
const DURATION := 2.4

func present(members: int, courses: int) -> void:
	layer = 115
	process_mode = Node.PROCESS_MODE_ALWAYS
	was_paused = get_tree().paused
	get_tree().paused = true
	veil = ColorRect.new()
	veil.color = Color(0.07, 0.04, 0.03, 0.7)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	card = PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 216)
	card.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel(true))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	for text_value: String in ["BOSS 宴会到来", "%d位团体客人 · 共%d道菜" % [members, courses], "共享耐心开始倒计时 · 无空桌时候座", "拒绝冰水 · 所有耐心恢复仅发挥10%"]:
		var label := Label.new()
		label.text = text_value
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 34 if column.get_child_count() == 0 else 23)
		column.add_child(label)
	card.add_child(column)
	add_child(card)
	_process(0)

func _process(delta: float) -> void:
	if card == null or is_queued_for_deletion(): return
	elapsed += delta
	var viewport := get_viewport().get_visible_rect().size
	card.scale = Vector2.ONE * minf((viewport.x - 36) / 720.0, 1.0)
	card.position = (viewport - card.size * card.scale) * 0.5 + Vector2(0, -100 * (1 - smoothstep(0, 0.45, elapsed)))
	var opacity := smoothstep(0, 0.35, elapsed) * (1 - smoothstep(DURATION - 0.35, DURATION, elapsed))
	card.modulate.a = opacity
	veil.modulate.a = opacity
	if elapsed >= DURATION:
		get_tree().paused = was_paused
		finished.emit()
		queue_free()
