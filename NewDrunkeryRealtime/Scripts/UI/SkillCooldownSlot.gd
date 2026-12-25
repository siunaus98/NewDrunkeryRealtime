class_name SkillCooldownSlot

extends Control

@export var slot_size: Vector2 = Vector2(112.0, 128.0)
@export var icon_radius: float = 23.0
@export var icon_color: Color = Color(0.14, 0.16, 0.2, 0.95)
@export var ready_ring_color: Color = Color(0.44, 0.88, 1.0, 0.95)
@export var cooldown_ring_color: Color = Color(1.0, 0.75, 0.22, 0.95)
@export var ring_background_color: Color = Color(0.08, 0.1, 0.12, 0.82)
@export var key_label_text: String = "U"
@export var key_label_color: Color = Color(0.94, 0.96, 0.98, 1.0)
@export var key_label_bg_color: Color = Color(0.08, 0.09, 0.11, 0.86)
@export var key_label_border_color: Color = Color(0.72, 0.78, 0.84, 0.65)
@export var number_color: Color = Color(0.96, 0.96, 0.92, 1.0)
@export var ready_text: String = "就绪"
@export var cooldown_precision: int = 1
@export var show_remaining_number: bool = true

var skill_icon: Control
var cooldown_label: Label
var cost_label: Label
var key_badge: Panel
var key_label: Label
var progress: float = 1.0
var remaining_seconds: float = 0.0
var magic_cost: int = 0
var energy_mode: bool = false
var action_id: StringName = &""
var show_cost: bool = true
var compact_mode: bool = false
const ARTWORK_SIZE := Vector2(58, 58)

func get_icon_center() -> Vector2:
	if compact_mode: return Vector2(28, 29)
	return Vector2(size.x * 0.5, 38)

func _layout_artwork() -> void:
	if skill_icon != null:
		var extent := Vector2(36, 36) if compact_mode else ARTWORK_SIZE
		skill_icon.position = get_icon_center() - extent * 0.5
		skill_icon.size = extent
	if compact_mode and cooldown_label != null:
		cooldown_label.position = Vector2(54, 2)
		cooldown_label.size = Vector2(56, 27)
		cooldown_label.add_theme_font_size_override("font_size", 16)
		key_badge.position = Vector2(56, 35)
		key_badge.size.y = 25
		key_label.size.y = 25
		_fit_key_label()
	queue_redraw()

func _ready() -> void:
	custom_minimum_size = slot_size
	size = slot_size
	_build_ui()
	resized.connect(_layout_artwork)
	_layout_artwork()
	if energy_mode:
		set_energy_state(progress, remaining_seconds)
	else:
		set_slot_state(progress, remaining_seconds)
	queue_redraw()

func set_slot_state(cooldown_progress: float, remaining_time: float, new_key_label: String = "") -> void:
	progress = clampf(cooldown_progress, 0.0, 1.0)
	remaining_seconds = maxf(remaining_time, 0.0)
	if new_key_label != "":
		key_label_text = new_key_label
	if key_label != null:
		key_label.text = key_label_text
		_fit_key_label()
	if cooldown_label != null:
		if not show_remaining_number:
			cooldown_label.text = ready_text if progress >= 1.0 else ""
			cooldown_label.modulate = _ready_text_color() if progress >= 1.0 else Color(1.0, 1.0, 1.0, 0.0)
		elif progress >= 1.0:
			cooldown_label.text = ready_text
			cooldown_label.modulate = _ready_text_color()
		else:
			cooldown_label.text = _format_remaining_time(remaining_seconds)
			cooldown_label.modulate = number_color
	queue_redraw()

func set_key_label(new_key_label: String) -> void:
	key_label_text = new_key_label
	if key_label != null:
		key_label.text = key_label_text
		_fit_key_label()
	queue_redraw()

func set_energy_state(energy_progress: float, buff_remaining: float) -> void:
	set_slot_state(energy_progress, 0.0, preload("res://Scripts/Input/GameKeys.gd").label(&"skill_big"))
	if cooldown_label != null:
		cooldown_label.text = ("%.1f 秒" % buff_remaining) if buff_remaining > 0.0 else ("可释放" if progress >= 1.0 else "%d%%" % int(progress * 100.0))
	if cost_label != null:
		cost_label.text = ""
		cost_label.tooltip_text = "大技能能量"

func _fit_key_label() -> void:
	if key_label == null or key_badge == null: return
	if compact_mode:
		key_badge.size.x = 50
		key_label.size.x = 50
		key_label.add_theme_font_size_override("font_size", 13 if key_label_text.length() > 5 else 15)
		if cost_label != null:
			cost_label.position = Vector2(4, 49)
			cost_label.size = Vector2(48, 20)
			cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cost_label.add_theme_font_size_override("font_size", 14)
		return
	var width := minf(size.x - 16, maxf(40, ThemeDB.fallback_font.get_string_size(key_label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12))
	key_badge.size.x = width
	key_label.size.x = width
	key_label.add_theme_font_size_override("font_size", 13 if key_label_text.length() > 6 else 16)
	if cost_label != null:
		cost_label.position.x = width + 14
		cost_label.size.x = maxf(28, size.x - width - 18)
		cost_label.add_theme_font_size_override("font_size", 15 if width > 50 else 18)

func set_magic_cost(cost: int) -> void:
	magic_cost = maxi(cost, 0)
	if cost_label != null:
		cost_label.text = "−%d" % magic_cost
		cost_label.tooltip_text = "消耗魔力 %d" % magic_cost

func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.show_behind_parent = true
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	add_child(bg)
	var icon := TextureRect.new()
	icon.name = "SkillArtwork"
	icon.texture = load("res://ArtResource/UI/dash.svg" if action_id == &"dash" or key_label_text == "SP" else ("res://ArtResource/UI/ultimate_skill.svg" if energy_mode else "res://ArtResource/UI/small_skill.svg"))
	icon.size = ARTWORK_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	skill_icon = icon
	cooldown_label = Label.new()
	cooldown_label.position = Vector2(0, 70)
	cooldown_label.size = Vector2(slot_size.x, 26)
	cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cooldown_label.add_theme_font_size_override("font_size", 20)
	add_child(cooldown_label)
	cost_label = Label.new()
	cost_label.position = Vector2(55, slot_size.y - 27)
	cost_label.size = Vector2(slot_size.x - 60, 24)
	cost_label.add_theme_font_size_override("font_size", 18)
	cost_label.modulate = Color("8ed8f1")
	cost_label.text = "−%d" % magic_cost if show_cost and not energy_mode else ""
	add_child(cost_label)
	key_badge = Panel.new()
	key_badge.position = Vector2(8, slot_size.y - 27)
	key_badge.size = Vector2(40, 23)
	key_badge.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel(true))
	add_child(key_badge)
	key_label = Label.new()
	key_label.text = key_label_text
	key_label.size = key_badge.size
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", 16)
	key_badge.add_child(key_label)

func _draw() -> void:
	var center := get_icon_center()
	var color := Color("e8bd75") if energy_mode else Color("82cfdc")
	var ring_radius := 23.0 if compact_mode else 31.0
	draw_arc(center, ring_radius, 0, TAU, 64, Color("162b2d"), 4, true)
	if progress > 0:
		draw_arc(center, ring_radius, -PI * .5, -PI * .5 + TAU * maxf(progress, .001), 64, color, 3, true)
	if progress >= 1 and not compact_mode:
		for x in [-1, 1]:
			var at := center + Vector2(x * 41, 0)
			draw_colored_polygon(PackedVector2Array([at + Vector2(0,-4), at + Vector2(3,0), at + Vector2(0,4), at + Vector2(-3,0)]), color)

func _format_remaining_time(value: float) -> String:
	if cooldown_precision <= 0:
		return str(ceili(value))
	var factor := pow(10.0, float(cooldown_precision))
	return "%.*f" % [cooldown_precision, ceil(value * factor) / factor]

func _ready_text_color() -> Color:
	return Color(0.6, 0.96, 1.0, 1.0)
