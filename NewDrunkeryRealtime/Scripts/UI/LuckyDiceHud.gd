extends CanvasLayer

const Defs = preload("res://Scripts/Player/LuckyDiceDefs.gd")
const Face = preload("res://Scripts/UI/DiceFace.gd")
const ROLL_DURATION := 0.62
const RESULT_DURATION := 1.4
const ICONS := [
	preload("res://ArtResource/UI/mana_cost.svg"),
	preload("res://ArtResource/UI/move.svg"),
	preload("res://ArtResource/UI/ultimate_skill.svg"),
	preload("res://ArtResource/UI/reward_coin.svg")
]

var actor: Node2D
var panel: PanelContainer
var die: Control
var outcomes: HBoxContainer
var pending: Array[Dictionary] = []
var current_effects: Dictionary = {}
var final_face := 1
var elapsed := 0.0
var animating := false
var cosmetic_rng := RandomNumberGenerator.new()

func _ready() -> void:
	layer = 12
	cosmetic_rng.randomize()
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := preload("res://Scripts/UI/AtelierStyle.gd").panel()
	style.content_margin_left = 10
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	die = Face.new()
	die.custom_minimum_size = Vector2(60, 60)
	row.add_child(die)
	outcomes = HBoxContainer.new()
	outcomes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outcomes.add_theme_constant_override("separation", 10)
	outcomes.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(outcomes)
	clear()

func show_roll(face: int) -> void:
	var actual: Dictionary = actor.lucky_dice.last_effects.duplicate(true) if is_instance_valid(actor) and actor.get("lucky_dice") != null else {}
	pending.append({"face": face, "effects": actual})
	if not animating: _begin_next()

func clear() -> void:
	pending.clear()
	animating = false
	if is_instance_valid(panel): panel.hide()
	set_process(false)

func _begin_next() -> void:
	if pending.is_empty():
		clear()
		return
	var entry: Dictionary = pending.pop_front()
	final_face = entry.face
	current_effects = entry.effects
	elapsed = 0
	animating = true
	die.face = cosmetic_rng.randi_range(1, 6)
	die.rotation = 0
	die.scale = Vector2.ONE
	for child: Node in outcomes.get_children(): child.free()
	panel.reset_size()
	panel.modulate.a = 1
	panel.show()
	set_process(true)

func _reveal() -> void:
	die.face = final_face
	die.rotation = 0
	die.scale = Vector2.ONE
	var effects := Defs.effects(final_face)
	var values := ["+2", "+9%", "+4%", "+5%"]
	if not current_effects.is_empty():
		for key in effects: effects[key] = int(current_effects.get(key, 0)) > 0
		values = ["+%d" % int(current_effects.magic), "+%d%%" % int(current_effects.move), "+%d%%" % int(current_effects.energy), "+%d%%" % int(current_effects.gold)]
	var names := ["magic", "move", "energy", "gold"]
	for index in range(4):
		if not effects[names[index]]: continue
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override("separation", 2)
		outcomes.add_child(pair)
		var icon := TextureRect.new()
		icon.texture = ICONS[index]
		icon.custom_minimum_size = Vector2(26, 26)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(icon)
		var number := Label.new()
		number.text = values[index]
		number.add_theme_font_size_override("font_size", 22)
		number.modulate = Color("fff0cf")
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(number)
	if final_face == 1:
		var dash := Label.new()
		dash.text = "—"
		dash.add_theme_font_size_override("font_size", 24)
		dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outcomes.add_child(dash)
	panel.reset_size()

func _process(delta: float) -> void:
	var previous := elapsed
	elapsed += delta
	if elapsed < ROLL_DURATION:
		if int(elapsed * 18) != int(previous * 18): die.face = cosmetic_rng.randi_range(1, 6)
		die.pivot_offset = die.size * .5
		die.rotation = sin(elapsed * 36) * .2 * (1 - elapsed / ROLL_DURATION)
		die.scale = Vector2.ONE * (1 + sin(elapsed * 28) * .08)
	elif previous < ROLL_DURATION:
		_reveal()
	panel.modulate.a = clampf((ROLL_DURATION + RESULT_DURATION - elapsed) / .25, 0, 1)
	if is_instance_valid(actor):
		var at := actor.get_global_transform_with_canvas() * Vector2(0, -150)
		var screen := actor.get_viewport_rect().size
		panel.position = (at - panel.size * Vector2(.5, 1)).clamp(Vector2(16, 16), (screen - panel.size - Vector2.ONE * 16).max(Vector2.ONE * 16)).round()
	if elapsed >= ROLL_DURATION + RESULT_DURATION: _begin_next()
