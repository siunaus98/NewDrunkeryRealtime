extends Control

const PREP := Color("8dacc0")
const SERVICE := Color("efb85e")
const TRACK := Color("172827")
const PREP_ICON = preload("res://ArtResource/UI/attack.svg")
const SERVICE_ICON = preload("res://ArtResource/Generated/Dish/drink_gold_ale.svg")
const BANQUET_ICON = preload("res://ArtResource/UI/customer_order.svg")
var total_duration := 240.0
var prepare_duration := 60.0
var remaining := 240.0
var phase_text := "备菜"
var phase_remaining := -1.0
var boss_day := false
var countdown: Label
var phase_icon: TextureRect
var pulse_time := 0.0
var inactive := false
var icon_material: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_icon = TextureRect.new()
	phase_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	phase_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	phase_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_icon.position = Vector2(25, 10)
	phase_icon.size = Vector2(28, 28)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; uniform bool inactive = false; void fragment() { vec4 c = texture(TEXTURE, UV) * COLOR; if (inactive) { float grey = dot(c.rgb, vec3(0.299, 0.587, 0.114)); c.rgb = vec3(grey) * 0.65; } COLOR = c; }"
	icon_material = ShaderMaterial.new()
	icon_material.shader = shader
	phase_icon.material = icon_material
	add_child(phase_icon)
	countdown = Label.new()
	countdown.position = Vector2(4, 302)
	countdown.size = Vector2(70, 28)
	countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown.add_theme_font_size_override("font_size", 22)
	countdown.position.y = 302
	countdown.add_theme_color_override("font_color", Color("ffe1a1"))
	countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(countdown)
	_refresh()
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree() and is_closing()))

func set_progress(value: float, total: float, phase: String, prep: float = 0, is_boss_day: bool = false, current_phase_remaining: float = -1.0) -> void:
	remaining = clampf(value, 0, maxf(total, .01))
	total_duration = maxf(total, .01)
	prepare_duration = clampf(prep, 0, total_duration)
	phase_text = phase
	boss_day = is_boss_day
	phase_remaining = current_phase_remaining
	_refresh()

func is_closing() -> bool:
	return not inactive and (phase_text in ["收尾", "BOSS即将到来"] or (phase_text == "营业" and remaining > 0 and remaining <= 30))

func set_inactive(value: bool) -> void:
	inactive = value
	if icon_material != null: icon_material.set_shader_parameter("inactive", value)
	_refresh()

func get_track_rect() -> Rect2:
	return Rect2(25, 48, 28, 244)

func get_phase_rect(preparation: bool) -> Rect2:
	var track := get_track_rect()
	var split := track.size.y * prepare_duration / total_duration
	return Rect2(track.position, Vector2(track.size.x, split)) if preparation else Rect2(track.position + Vector2(0, split), Vector2(track.size.x, track.size.y - split))

func get_remaining_rect(preparation: bool) -> Rect2:
	var phase := get_phase_rect(preparation)
	var elapsed_y := get_track_rect().position.y + get_track_rect().size.y * (1.0 - remaining / total_duration)
	var start := maxf(phase.position.y, elapsed_y)
	return Rect2(Vector2(phase.position.x, start), Vector2(phase.size.x, maxf(phase.end.y - start, 0)))

func _refresh() -> void:
	if countdown == null: return
	phase_icon.texture = BANQUET_ICON if phase_text == "宴会" else (PREP_ICON if phase_text == "备菜" else SERVICE_ICON)
	countdown.add_theme_font_size_override("font_size", 22)
	countdown.size.y = 28
	var shown_time := phase_remaining if phase_remaining >= 0.0 else remaining
	countdown.text = "%ds" % ceili(maxf(shown_time, 0.0)) if not inactive and phase_text in ["备菜", "营业", "BOSS即将到来"] else ""
	countdown.visible = not inactive and phase_text in ["备菜", "营业", "BOSS即将到来", "宴会"]
	if not inactive and phase_text == "收尾":
		countdown.text = "收尾"
		countdown.visible = true
	tooltip_text = "夜间休整" if inactive else (("BOSS客人即将到来" if boss_day else "即将停止迎客") if is_closing() else phase_text)
	if not inactive and phase_text == "收尾":
		tooltip_text = "停止迎客；所有在座客人离店后闭店，耐心流失逐渐加快"
	if not inactive and phase_text == "BOSS即将到来":
		tooltip_text = "营业结束；30秒后BOSS宴会到来。现有订单继续计时"
	phase_icon.tooltip_text = tooltip_text
	set_process(is_visible_in_tree() and is_closing())
	if not is_closing(): pulse_time = 0
	queue_redraw()

func _process(delta: float) -> void:
	if get_tree().paused: return
	pulse_time += delta
	queue_redraw()

func _draw() -> void:
	for prep: bool in [true, false]:
		var phase := get_phase_rect(prep)
		if phase.size.y <= 0: continue
		if inactive:
			draw_rect(phase, Color("59605e") if prep else Color("444c49"))
			continue
		draw_rect(phase, TRACK.lerp(PREP if prep else SERVICE, .18))
		var filled := get_remaining_rect(prep)
		if filled.size.y > 0: draw_rect(filled, Color("e77970") if phase_text == "宴会" else (PREP if prep else SERVICE))
	var split := get_phase_rect(true).end.y
	if prepare_duration > 0 and prepare_duration < total_duration:
		draw_line(Vector2(23, split), Vector2(55, split), Color("828884") if inactive else Color("f3e7cb"), 3)
	preload("res://Scripts/UI/BarHudStyle.gd").draw_outline(self, get_track_rect())
	if is_closing():
		var color := SERVICE
		color.a = .30 + .25 * (sin(pulse_time * TAU * .8) + 1) * .5
		draw_rect(get_track_rect().grow(6), color, false, 2)
