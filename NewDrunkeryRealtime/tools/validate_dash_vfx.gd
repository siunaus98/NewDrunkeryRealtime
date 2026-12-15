extends SceneTree

var failures: Array[String] = []
var main: Node
var player: CharacterBody2D
var vfx: Node2D
var step := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)

func capture(file: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	for index in range(3): await process_frame
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../_artifact_work/dash_" + file + ".png")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for index in range(4): await physics_frame
	paused = false
	stop_ticks(main)
	player = main.player
	vfx = player.dash_vfx
	player.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	player.prototype_map = null
	player.push_controller.set_prototype_map(null)
	player.push_controller.set_movement_bounds(Rect2(-10000, -10000, 20000, 20000))
	player.global_position = Vector2(3600, 1000)
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position_smoothing_enabled = false
	camera.global_position = player.global_position + Vector2(70, -40)
	camera.zoom = Vector2(2, 2)
	camera.reset_smoothing()
	main.level_flow_controller.overlay_controller.set_transition_visible(false)
	main.level_flow_controller._set_overlay_visible(false)
	main.level_flow_controller.overlay_controller.hide_toast()
	check(is_equal_approx(player.move_speed, 336) and is_equal_approx(player.dash_cooldown, 0.5), "Base movement unchanged and dash cooldown half a second")
	check(is_equal_approx(player.dash_speed_multiplier, 3.6) and is_equal_approx(player.dash_duration, .16), "Dash speed and duration unchanged")
	var start := player.global_position
	check(player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT), "First dash starts")
	check(not player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT), "No stored second dash")
	for index in range(6):
		player._physics_process(step)
		vfx._process(step)
		player.combat_controller.tick_cooldowns(step)
	check(player.global_position.x > start.x + 90, "Dash moves through actual physics path")
	check(vfx.ghosts.filter(func(ghost: Sprite2D) -> bool: return ghost.visible).size() >= 3, "Moving dash leaves multiple bounded afterimages")
	var frozen: Vector2 = vfx.ghosts[0].global_position
	player.global_position += Vector2(0, 30)
	check(vfx.ghosts[0].global_position == frozen, "Afterimages stay in world space when player moves")
	player.global_position -= Vector2(0, 30)
	check(not vfx.impacted, "Unobstructed dash does not produce impact")
	await capture("trail")
	for index in range(20): vfx._process(step)
	check(vfx.ghosts.all(func(ghost: Sprite2D) -> bool: return not ghost.visible), "All afterimages fade and pool remains bounded")
	player.combat_controller.reset_temporary_state()
	player.global_position = start
	var wall := StaticBody2D.new()
	wall.collision_layer = 4
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(32, 400)
	wall.add_child(shape)
	var art := Polygon2D.new()
	art.polygon = PackedVector2Array([Vector2(-16,-200),Vector2(16,-200),Vector2(16,200),Vector2(-16,200)])
	art.color = Color("887768")
	wall.add_child(art)
	main.add_child(wall)
	wall.global_position = player.collision_shape.global_position + Vector2(player.collision_shape.shape.radius + 17, 0)
	await physics_frame
	await physics_frame
	player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT)
	player._physics_process(step)
	check(player.global_position.distance_to(start) < 2, "Blocked dash cannot pass through wall")
	check(vfx.impacted and vfx.impact_remaining > 0 and vfx.dust.emitting, "Fully blocked dash gives an arc and a one-shot particle burst")
	check(vfx.ghosts.any(func(ghost: Sprite2D) -> bool: return ghost.visible), "Blocked dash still gives a launch silhouette")
	for index in range(4): player._physics_process(step)
	check(vfx.impact_remaining == vfx.IMPACT_LIFETIME, "A blocked dash emits one impact, not a burst each frame")
	await capture("blocked")
	# A diagonal slide against the same wall should produce one impact but keep
	# its unobstructed axis, without changing existing movement resolution.
	player.combat_controller.reset_temporary_state()
	player.global_position = start
	vfx.tracking = false
	player.combat_controller.try_dash(Vector2(1, -1), Vector2.RIGHT)
	player._physics_process(step)
	check(vfx.impacted and player.global_position.x < start.x + 2 and player.global_position.y < start.y - 5, "Diagonal wall contact keeps sliding and emits feedback")
	var frozen_age: float = vfx.ages[vfx.next_ghost - 1]
	var cooldown: float = player.get_dash_cooldown_remaining()
	vfx.set_process(true)
	paused = true
	await create_timer(.1, true).timeout
	check(vfx.ages[vfx.next_ghost - 1] == frozen_age and player.get_dash_cooldown_remaining() == cooldown, "Pause freezes afterimages and cooldown")
	paused = false
	vfx.set_process(false)
	player.combat_controller.tick_cooldowns(1.01)
	check(player.combat_controller.try_dash(Vector2.LEFT, Vector2.LEFT), "Dash recovers after one second")
	wall.free()
	player.global_position = start
	player.sprite.flip_h = true
	vfx.tracking = false
	player._physics_process(step)
	check(vfx.ghosts[vfx.next_ghost - 1].flip_h, "Afterimages copy facing")
	check(not vfx.impacted, "A fresh unobstructed dash resets the impact guard")
	# Boundaries are resolved by the map clamp, without a physics collision.
	player.combat_controller.reset_temporary_state()
	player.push_controller.set_movement_bounds(Rect2(start - Vector2(100, 100), Vector2(200, 200)))
	player.global_position = start + Vector2(76, 0)
	vfx.tracking = false
	player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT)
	player._physics_process(step)
	check(vfx.impacted and player.global_position.x <= start.x + 76.1, "Map-edge blocked dash also gives feedback without crossing boundary")
	main.queue_free()
	await process_frame
	print("DASH VFX: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
