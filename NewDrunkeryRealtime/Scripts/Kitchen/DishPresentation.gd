extends RefCounted

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const HIGHLIGHT = preload("res://ArtResource/Shaders/dish_highlight.gdshader")
const SPARK = preload("res://ArtResource/Effects/dish_spark.svg")
const COLORS: Array[Color] = [Color("f1f0ff"), Color("488fed"), Color("c6a1ff"), Color("ffd376")]
const BOSS_DISHES: Array[StringName] = [Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID, Items.DISH_SCORPION_SUNPLATE_ID, Items.DISH_VULTURE_FEATHER_FEAST_ID, Items.DISH_MONITOR_ROYAL_BANQUET_ID]
static var materials: Dictionary = {}
static var tiers: Dictionary = {}

static func tier(item_id: StringName) -> int:
	if not Items.is_dish(item_id):
		return 0
	if not tiers.has(item_id):
		tiers[item_id] = 4 if item_id in BOSS_DISHES else clampi(Items.get_dish_difficulty(item_id), 1, 3)
	return int(tiers[item_id])

static func color_for(item_id: StringName) -> Color:
	return COLORS[maxi(tier(item_id) - 1, 0)]

static func apply(sprite: Sprite2D, item_id: StringName, fallback: Material = null) -> void:
	var grade: int = tier(item_id)
	if grade == 0:
		sprite.material = fallback
		return
	if not materials.has(grade):
		var material := ShaderMaterial.new()
		material.shader = HIGHLIGHT
		material.set_shader_parameter("tier_color", COLORS[grade - 1])
		materials[grade] = material
	sprite.material = materials[grade]

static func celebrate(sprite: Sprite2D, item_id: StringName) -> void:
	if tier(item_id) == 0 or Engine.is_editor_hint():
		return
	# At most twelve short-lived sparks, once per successful preparation.
	# Work in world units, independently of the assembly artwork's scale.
	var sparks := GPUParticles2D.new()
	sparks.name = "DishCompletionSparkles"
	sparks.emitting = false
	sparks.one_shot = true
	sparks.amount = 8 + tier(item_id)
	sparks.lifetime = 0.65
	sparks.explosiveness = 1.0
	sparks.local_coords = false
	sparks.visibility_rect = Rect2(-120, -120, 240, 240)
	sparks.texture = SPARK
	sparks.top_level = true
	sparks.z_index = 3
	var process := ParticleProcessMaterial.new()
	process.particle_flag_disable_z = true
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	process.emission_ring_axis = Vector3(0, 0, 1)
	# Stay within the new serving inset rather than spilling into prep wells.
	process.emission_ring_radius = 42.0
	process.emission_ring_inner_radius = 30.0
	process.emission_ring_height = 1.0
	process.direction = Vector3(0, -1, 0)
	process.spread = 70.0
	process.initial_velocity_min = 8.0
	process.initial_velocity_max = 16.0
	process.gravity = Vector3(0, -8, 0)
	process.scale_min = 0.25
	process.scale_max = 0.55
	var gradient := Gradient.new()
	var color: Color = color_for(item_id)
	gradient.set_color(0, color.lightened(0.25))
	gradient.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	var size_curve := Curve.new()
	size_curve.add_point(Vector2(0.0, 1.0))
	size_curve.add_point(Vector2(0.65, 0.65))
	size_curve.add_point(Vector2(1.0, 0.0))
	var size_texture := CurveTexture.new()
	size_texture.curve = size_curve
	process.scale_curve = size_texture
	sparks.process_material = process
	sprite.add_child(sparks)
	sparks.global_position = sprite.global_position
	sparks.restart()
	sparks.emitting = true
	sparks.finished.connect(sparks.queue_free, CONNECT_ONE_SHOT)
	# Headless validation does not simulate GPU emission. A fallback also keeps
	# interrupted/culled effects from remaining attached indefinitely.
	var spark_ref: WeakRef = weakref(sparks)
	sprite.get_tree().create_timer(1.1).timeout.connect(func() -> void:
		var remaining: Node = spark_ref.get_ref()
		if is_instance_valid(remaining):
			remaining.queue_free())
	# A gentle single pop; rebuilding highlights never replays it.
	var final_scale := sprite.scale
	sprite.scale = final_scale * 0.92
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "scale", final_scale * 1.06, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "scale", final_scale, 0.17).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
