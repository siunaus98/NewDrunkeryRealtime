extends CanvasLayer

var target: WeakRef
var marker: PanelContainer
var elapsed := 0.0

static func show_for(cabinet: Node2D) -> void:
	var screen := cabinet.get_global_transform_with_canvas().origin
	if cabinet.get_viewport_rect().grow(-64).has_point(screen): return
	var hint: CanvasLayer = load("res://Scripts/UI/CabinetSpawnNotice.gd").new()
	hint.target = weakref(cabinet)
	cabinet.add_child(hint)

func _ready() -> void:
	layer = 85
	marker = PanelContainer.new()
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	add_child(marker)
	var row := HBoxContainer.new()
	row.name = "Row"
	marker.add_child(row)
	var icon := TextureRect.new()
	icon.texture = preload("res://Scripts/Kitchen/ItemDefinitions.gd").get_item_texture(target.get_ref().stored_item_id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(48, 48)
	row.add_child(icon)
	var label := Label.new()
	label.name = "Direction"
	label.add_theme_font_size_override("font_size", 23)
	row.add_child(label)
	_update_marker()

func _process(delta: float) -> void:
	if get_tree().paused: return
	elapsed += delta
	if elapsed >= 6: queue_free(); return
	_update_marker()

func _update_marker() -> void:
	var cabinet: Node2D = target.get_ref()
	if not is_instance_valid(cabinet) or not cabinet.visible: queue_free(); return
	var screen := cabinet.get_global_transform_with_canvas().origin
	var bounds := cabinet.get_viewport_rect().grow(-64)
	if bounds.has_point(screen): queue_free(); return
	var direction := screen - bounds.get_center()
	var arrow := "→" if absf(direction.x) > absf(direction.y) and direction.x > 0 else "←" if absf(direction.x) > absf(direction.y) else "↓" if direction.y > 0 else "↑"
	marker.get_node("Row/Direction").text = "新食材箱 " + arrow
	marker.position = screen.clamp(bounds.position, bounds.end - Vector2(220, 60))
