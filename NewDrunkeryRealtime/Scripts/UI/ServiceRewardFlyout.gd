extends Node2D

const COIN = preload("res://ArtResource/UI/reward_coin.svg")
const MOTE = preload("res://ArtResource/Effects/reward_mote.svg")
const GLINT = preload("res://ArtResource/Shaders/reward_glint.gdshader")
const MAX_COINS := 10
const MAX_MOTES := 14
const MAX_ACTIVE := 64
const MAX_BURSTS := 4

var gold_target: Control
var xp_target: Control
var active: Array[Dictionary] = []
var burst_count := 0
var random := RandomNumberGenerator.new()

func _ready() -> void:
	random.randomize()

static func reward_count(amount: int, cap: int) -> int:
	return clampi(ceili(sqrt(float(maxi(amount, 0))) * 1.6), 1, cap) if amount > 0 else 0

func spawn_rewards(world_position: Vector2, gold: int, xp: int) -> void:
	if gold <= 0 and xp <= 0:
		return
	# Coordinates stay in viewport units: camera zoom/stretch is applied once.
	var source := get_global_transform_with_canvas().affine_inverse() * (get_viewport().get_canvas_transform() * world_position)
	var bounds := get_viewport_rect().grow(-36)
	source = source.clamp(bounds.position, bounds.end)
	var coins := reward_count(gold, MAX_COINS)
	var motes := reward_count(xp, MAX_MOTES)
	for index in range(coins):
		_spawn_token(source, true, index)
	for index in range(motes):
		_spawn_token(source, false, index)
	_burst(source)

func _spawn_token(source: Vector2, coin: bool, index: int) -> void:
	if active.size() >= MAX_ACTIVE:
		return
	var sprite := Sprite2D.new()
	sprite.texture = COIN if coin else MOTE
	sprite.position = source
	sprite.scale = Vector2.ONE * (0.78 if coin else 0.72)
	var mat := ShaderMaterial.new()
	mat.shader = GLINT
	mat.set_shader_parameter("phase", random.randf_range(0, TAU))
	sprite.material = mat
	add_child(sprite)
	active.append({"sprite": sprite, "coin": coin, "source": source,
		"float": source + Vector2(random.randf_range(-58, 58), random.randf_range(-80, -28)),
		"age": -float(index) * 0.018, "hold": random.randf_range(0.32, 0.47),
		"flight": random.randf_range(0.5, 0.7), "scale": sprite.scale.x})

func _process(delta: float) -> void:
	for index in range(active.size() - 1, -1, -1):
		var token: Dictionary = active[index]
		var sprite: Sprite2D = token.sprite
		token.age += delta
		var age: float = maxf(float(token.age), 0)
		sprite.visible = token.age >= 0
		if age < float(token.hold):
			var ratio := age / float(token.hold)
			sprite.position = Vector2(token.source).lerp(token.float, 1.0 - pow(1.0 - ratio, 3))
		else:
			var ratio := clampf((age - float(token.hold)) / float(token.flight), 0, 1)
			var target := gold_target if bool(token.coin) else xp_target
			if not is_instance_valid(target):
				sprite.queue_free()
				active.remove_at(index)
				continue
			var destination := get_global_transform_with_canvas().affine_inverse() * (target.get_global_transform_with_canvas() * (target.size * 0.5))
			var start := Vector2(token.float)
			var control := start.lerp(destination, 0.45) + Vector2(0, -100)
			var t := ratio * ratio
			sprite.position = start.bezier_interpolate(control, control, destination, t)
			sprite.scale = Vector2.ONE * float(token.scale) * lerpf(1, 0.35, ratio)
			sprite.modulate.a = 1.0 - smoothstep(0.85, 1.0, ratio)
			if ratio >= 1:
				sprite.queue_free()
				active.remove_at(index)

func _burst(source: Vector2) -> void:
	if burst_count >= MAX_BURSTS:
		return
	burst_count += 1
	# A small supporting burst; guided reward tokens above own the HUD flight.
	var particles := GPUParticles2D.new()
	particles.position = source
	particles.texture = MOTE
	particles.amount = 8
	particles.lifetime = 0.42
	particles.one_shot = true
	particles.explosiveness = 1
	particles.visibility_rect = Rect2(-128, -128, 256, 256)
	var process := ParticleProcessMaterial.new()
	process.particle_flag_disable_z = true
	process.direction = Vector3(0, -1, 0)
	process.spread = 100
	process.gravity = Vector3(0, 45, 0)
	process.initial_velocity_min = 35
	process.initial_velocity_max = 95
	process.scale_min = 0.2
	process.scale_max = 0.35
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0.7))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	particles.process_material = process
	add_child(particles)
	particles.finished.connect(func() -> void:
		burst_count = maxi(burst_count - 1, 0)
		particles.queue_free())
	particles.restart()

func clear_rewards() -> void:
	for token: Dictionary in active:
		token.sprite.queue_free()
	active.clear()
	for child: Node in get_children():
		if child is GPUParticles2D:
			child.queue_free()
	burst_count = 0
