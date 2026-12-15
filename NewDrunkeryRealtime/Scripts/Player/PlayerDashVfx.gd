extends Node2D

const GHOST_COUNT := 8
const GHOST_LIFETIME := 0.24
const GHOST_SPACING := 30.0
const IMPACT_LIFETIME := 0.20
const Afterimage = preload("res://ArtResource/Shaders/dash_afterimage.gdshader")

class ImpactFlash extends Node2D:
	var progress := 0.0
	var normal := Vector2.LEFT

	func _draw() -> void:
		var angle := normal.angle()
		draw_arc(Vector2.ZERO, 8 + progress * 22, angle - PI * .42, angle + PI * .42, 20, Color(1, .88, .62, 1.0 - progress), 3, true)
		for side in [-1, 0, 1]:
			var ray := normal.rotated(side * .55)
			draw_line(ray * (5 + progress * 12), ray * (13 + progress * 20), Color(1, .97, .86, 1.0 - progress), 2, true)

var player: CharacterBody2D
var artwork: Sprite2D
var ghosts: Array[Sprite2D] = []
var ages: Array[float] = []
var next_ghost := 0
var tracking := false
var impacted := false
var last_sample := Vector2.ZERO
var impact_remaining := 0.0
var impact_position := Vector2.ZERO
var impact_normal := Vector2.LEFT
var dust: CPUParticles2D
var flash: ImpactFlash

func setup(host: CharacterBody2D, source: Sprite2D) -> void:
	player = host
	artwork = source
	# World-space snapshots stay still even as the player or camera moves.
	top_level = true
	show_behind_parent = true
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	z_index = host.z_index - 1
	for index in range(GHOST_COUNT):
		var ghost := Sprite2D.new()
		ghost.material = ShaderMaterial.new()
		ghost.material.shader = Afterimage
		ghost.visible = false
		add_child(ghost)
		ghosts.append(ghost)
		ages.append(GHOST_LIFETIME)
	flash = ImpactFlash.new()
	flash.visible = false
	flash.z_as_relative = false
	flash.z_index = host.z_index + 1
	add_child(flash)
	# A tiny burst is cheaper and more portable on CPU than GPU trail simulation.
	dust = CPUParticles2D.new()
	dust.emitting = false
	dust.one_shot = true
	dust.amount = 9
	dust.lifetime = 0.24
	dust.explosiveness = 1.0
	dust.local_coords = false
	dust.texture = preload("res://ArtResource/Effects/dish_spark.svg")
	dust.spread = 65.0
	dust.gravity = Vector2(0, 55)
	dust.initial_velocity_min = 35
	dust.initial_velocity_max = 95
	dust.scale_amount_min = 0.12
	dust.scale_amount_max = 0.28
	dust.color = Color("f4dbad")
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, .9))
	gradient.set_color(1, Color(1, 1, 1, 0))
	dust.color_ramp = gradient
	dust.z_as_relative = false
	dust.z_index = host.z_index + 1
	add_child(dust)

func begin_dash() -> void:
	tracking = true
	impacted = false
	last_sample = player.global_position
	_stamp()

func _stamp() -> void:
	if not artwork.is_visible_in_tree(): return
	var ghost := ghosts[next_ghost]
	ghost.texture = artwork.texture
	ghost.hframes = artwork.hframes
	ghost.vframes = artwork.vframes
	ghost.frame = artwork.frame
	ghost.region_enabled = artwork.region_enabled
	ghost.region_rect = artwork.region_rect
	ghost.centered = artwork.centered
	ghost.offset = artwork.offset
	ghost.flip_h = artwork.flip_h
	ghost.flip_v = artwork.flip_v
	ghost.global_transform = artwork.global_transform
	ghost.visible = true
	ghost.material.set_shader_parameter("opacity", .46)
	ages[next_ghost] = 0
	next_ghost = (next_ghost + 1) % GHOST_COUNT

func after_motion(before: Vector2, after: Vector2, direction: Vector2, expected_distance: float) -> void:
	if after.distance_to(last_sample) >= GHOST_SPACING:
		_stamp()
		last_sample = after
	if impacted or expected_distance <= .01: return
	var advance := (after - before).dot(direction)
	if advance >= expected_distance * .8: return
	var collision := KinematicCollision2D.new()
	var blocked := player.test_move(player.global_transform, direction * 7.0, collision)
	# Axis-separated movement and map bounds also block dashes; neither returns
	# move_and_slide collisions, so use the actual forward displacement as fallback.
	if blocked or advance <= expected_distance * .1:
		var normal := collision.get_normal() if blocked else -direction
		if normal.dot(direction) > -.25: return
		var center: Vector2 = player.collision_shape.global_position
		var radius: float = player.collision_shape.shape.radius
		impact_position = collision.get_position() if blocked else center + direction * radius
		impact_normal = normal
		impact_remaining = IMPACT_LIFETIME
		flash.global_position = impact_position
		flash.normal = normal
		flash.progress = 0
		flash.visible = true
		flash.queue_redraw()
		impacted = true
		dust.global_position = impact_position
		dust.direction = normal
		dust.restart()
		dust.emitting = true
		queue_redraw()

func _process(delta: float) -> void:
	if not is_instance_valid(player): return
	if not player.combat_controller.is_dash_active(): tracking = false
	for index in range(GHOST_COUNT):
		if not ghosts[index].visible: continue
		ages[index] += delta
		var ratio := clampf(1.0 - ages[index] / GHOST_LIFETIME, 0, 1)
		ghosts[index].material.set_shader_parameter("opacity", .46 * ratio * ratio)
		ghosts[index].visible = ratio > 0
	if impact_remaining > 0:
		impact_remaining = maxf(impact_remaining - delta, 0)
		flash.progress = 1.0 - impact_remaining / IMPACT_LIFETIME
		flash.visible = impact_remaining > 0
		flash.queue_redraw()
