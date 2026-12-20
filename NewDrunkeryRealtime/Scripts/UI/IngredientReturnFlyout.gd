extends Node2D

var target: WeakRef
var origin := Vector2.ZERO
var destination := Vector2.ZERO
var age := 0.0
var delay := 0.0
var sprite: Sprite2D

static func show_for(host: Node, id: StringName, source: Vector2, cabinet: Node2D, amount: int, index: int) -> void:
	var effect: Node2D = load("res://Scripts/UI/IngredientReturnFlyout.gd").new()
	effect.origin = source
	effect.destination = cabinet.global_position if is_instance_valid(cabinet) else source + Vector2(0, -100)
	effect.target = weakref(cabinet) if is_instance_valid(cabinet) else null
	effect.delay = index * .06
	host.add_child(effect)
	effect.add_to_group("ingredient_return_flyouts")
	effect.global_position = source
	effect.z_index = 90
	effect.sprite = Sprite2D.new()
	effect.sprite.texture = preload("res://Scripts/Kitchen/ItemDefinitions.gd").get_item_texture(id)
	effect.sprite.scale = Vector2.ONE * .5
	effect.add_child(effect.sprite)
	if amount > 1:
		var count := Label.new()
		count.text = str(amount)
		count.position = Vector2(12, -16)
		count.add_theme_font_size_override("font_size", 25)
		count.add_theme_color_override("font_outline_color", Color.BLACK)
		count.add_theme_constant_override("outline_size", 6)
		effect.add_child(count)

func _process(delta: float) -> void:
	age += delta
	visible = age >= delay
	if not visible: return
	var elapsed := age - delay
	var cabinet: Node2D = target.get_ref() if target != null else null
	if is_instance_valid(cabinet): destination = cabinet.global_position
	var floating := origin + Vector2(0, -55)
	if elapsed < .25:
		global_position = origin.lerp(floating, sin(elapsed / .25 * PI * .5))
	else:
		var ratio := clampf((elapsed - .25) / .65, 0, 1)
		global_position = floating.bezier_interpolate(floating + Vector2(0, -75), destination + Vector2(0, -75), destination, ratio * ratio)
		scale = Vector2.ONE * lerpf(1, .35, ratio)
		modulate.a = 1 - smoothstep(.85, 1, ratio)
		if ratio >= 1: queue_free()
