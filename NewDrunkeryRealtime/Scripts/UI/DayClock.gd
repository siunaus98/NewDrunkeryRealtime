extends Control

## Daily schedule, replaced by the group's shared patience during a banquet.
var total_duration := 240.0
var prepare_duration := 60.0
var progress_layer: Control
var panel: Panel
var inactive := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(78, 344)
	panel = Panel.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	add_child(panel)
	progress_layer = preload("res://Scripts/UI/DayClockProgress.gd").new()
	progress_layer.name = "Schedule"
	add_child(progress_layer)
	progress_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func set_schedule(value: float, total: float, prep: float, phase: String, boss_day: bool = false, phase_remaining: float = -1.0) -> void:
	total_duration = maxf(total, .01)
	prepare_duration = clampf(prep, 0, total_duration)
	progress_layer.set_progress(value, total_duration, phase, prepare_duration, boss_day, phase_remaining)

func set_inactive(value: bool) -> void:
	if inactive == value:
		return
	inactive = value
	progress_layer.set_inactive(value)
	var style := preload("res://Scripts/UI/AtelierStyle.gd").panel()
	if value:
		style.bg_color = Color("303634f5")
		style.border_color = Color("777e79")
	panel.add_theme_stylebox_override("panel", style)

func set_banquet(clock: Dictionary) -> void:
	var waiting: int = int(clock.get("waiting", 0))
	set_schedule(float(clock.remaining), float(clock.duration), 0, "宴会", true, float(clock.remaining))
	progress_layer.tooltip_text = "BOSS宴会耐心 · 已完成%d/%d道 · 候场%d位 · 所有恢复效果10%% · 拒绝冰水" % [clock.completed, clock.total, waiting]
	progress_layer.countdown.text = "%ds\n%d/%d" % [ceili(float(clock.remaining)), clock.completed, clock.total]
	progress_layer.countdown.add_theme_font_size_override("font_size", 15)
	progress_layer.countdown.position.y = 294
	progress_layer.countdown.size.y = 44
	if bool(clock.get("rage", false)):
		progress_layer.tooltip_text += " · 狂暴：流失速度+25%"
