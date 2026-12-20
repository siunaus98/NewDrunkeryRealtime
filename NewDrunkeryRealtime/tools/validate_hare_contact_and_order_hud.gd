extends SceneTree

const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await physics_frame
	await physics_frame
	paused = false
	stop_ticks(main)
	var actor: CharacterBody2D = main.get_node("Player")
	var map: Node = main.get_node("PrototypeMap")
	var combat: RefCounted = actor.combat_controller
	var empty: Array[StringName] = []
	actor.set_owned_blessings_for_run(empty)
	var hare: CharacterBody2D = load("res://Scenes/Enemies/pig_enemy.tscn").instantiate()
	main.add_child(hare)
	stop_ticks(hare)
	hare.movement_bounds = map.get_region_bounds(&"top")
	var center: Vector2 = hare.movement_bounds.get_center()
	var actor_body: CollisionShape2D = actor.get_node("CollisionShape2D")
	var hare_body: CollisionShape2D = hare.get_node("CollisionShape2D")
	var separation: float = actor_body.shape.radius + hare_body.shape.radius
	var actor_offset: Vector2 = actor_body.position
	combat.reset_temporary_state()
	hare.global_position = center
	actor.global_position = center + Vector2(separation + 80, 0) - actor_offset
	await physics_frame
	actor.move_and_collide(Vector2(-100, 0))
	check(actor_body.global_position.distance_to(hare_body.global_position) <= separation + 0.5, "Real player movement reaches hare body contact")
	hare.move_speed = 0
	hare.attack_cooldown_remaining = 100
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == actor.get_current_max_health() - hare.contact_damage, "Actual movement into hare deals contact damage")
	# Exercise the actual enemy physics callback at body contact in eight directions.
	for state: int in [hare.AttackState.CHASE, hare.AttackState.WINDUP, hare.AttackState.RECOVERY]:
		for angle: int in range(8):
			combat.reset_temporary_state()
			hare.global_position = center
			var direction := Vector2.RIGHT.rotated(angle * TAU / 8.0)
			actor.global_position = center + direction * (separation - 0.1) - actor_offset
			hare.move_speed = 0
			hare.attack_state = state
			hare.state_time_remaining = 1
			hare.attack_cooldown_remaining = 100
			hare.contact_cooldown_remaining = 0
			var before: int = combat.current_health
			hare._physics_process(1.0 / 60.0)
			check(combat.current_health == before - hare.contact_damage, "Hare body contact damages in state %d direction %d" % [state, angle])
	combat.reset_temporary_state()
	hare.global_position = center
	actor.global_position = center + Vector2(separation + 3, 0) - actor_offset
	hare.contact_cooldown_remaining = 0
	hare.attack_state = hare.AttackState.CHASE
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == actor.get_current_max_health(), "Near but non-contacting bodies stay safe")
	actor.global_position = center + Vector2(separation - 0.1, 0) - actor_offset
	hare._physics_process(1.0 / 60.0)
	var after: int = combat.current_health
	actor.global_position = hare.global_position + Vector2(separation - 0.1, 0) - actor_offset
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == after, "Contact cooldown prevents frame-by-frame damage")
	combat.tick_cooldowns(1)
	hare._process(1)
	actor.global_position = hare.global_position + Vector2(separation - 0.1, 0) - actor_offset
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == after - hare.contact_damage, "Contact damages again after immunity and cooldown")
	combat.reset_temporary_state()
	hare.global_position = center
	actor.global_position = center + Vector2(separation - 0.1, 0) - actor_offset
	hare.contact_cooldown_remaining = 0
	combat.contact_immunity_remaining = 0.2
	var immune_position := actor.global_position
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == actor.get_current_max_health() and actor.global_position == immune_position, "Contact immunity prevents damage and knockback")
	combat.reset_temporary_state()
	hare.global_position = center
	actor.global_position = center - actor_offset
	hare.attack_state = hare.AttackState.DASH
	hare.dash_hit_applied = false
	hare.state_time_remaining = 1
	hare.dash_speed = 0
	hare.contact_cooldown_remaining = 0
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == actor.get_current_max_health() - hare.dash_damage, "Dash applies only its stronger special damage")
	hare.attack_state = hare.AttackState.RECOVERY
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == actor.get_current_max_health() - hare.dash_damage, "Dash recovery cannot immediately add body damage")
	hare.is_dead = true
	hare.contact_cooldown_remaining = 0
	combat.reset_temporary_state()
	hare._physics_process(1.0 / 60.0)
	check(combat.current_health == actor.get_current_max_health(), "Dead hare cannot deal body damage")
	hare.queue_free()
	var flow: Node = main.get_node("LevelFlowController")
	flow.day_transition_active = false
	flow.input_release_guard_active = false
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	var manager: Node = main.get_node("OrderManager")
	var hud: CanvasLayer = main.get_node("OrderHud")
	var status: CanvasLayer = main.get_node("RunStatusHud")
	var orders: Array[Dictionary] = []
	for slot: int in range(1, 7):
		orders.append(Groups._order("layout_%d" % slot, slot, Items.DISH_RED_ID, 150))
	manager.set_orders(orders)
	for slot: int in range(1, 7):
		manager.take_order_at_slot(slot)
	status.set_status_visible(true)
	status.day_clock.show()
	for width: int in [1920, 1280]:
		root.content_scale_size = Vector2i(width, 1080)
		root.size = Vector2i(width, 1080)
		await process_frame
		status._layout_ui()
		for boss_visible: bool in [false, true]:
			status.boss_panel.visible = boss_visible
			for expanded: bool in [true, false]:
				hud.set_visibility_mode(expanded, true)
				var cards: Array = hud.order_cards.values()
				for i: int in range(cards.size()):
					var rect: Rect2 = cards[i].get_global_rect()
					check(rect.end.x <= hud.get_viewport().get_visible_rect().size.x, "Order stays within viewport")
					for excluded: Rect2 in status.get_order_exclusion_rects():
						check(not rect.intersects(excluded), "Order avoids clock, Boss bar and right-side meters")
					for j: int in range(i):
						check(not rect.intersects(cards[j].get_global_rect()), "Order cards do not overlap each other")
				if width == 1920:
					check(cards[0].global_position.y == 0, "First order stays flush against top edge")
	if OS.get_cmdline_user_args().has("--capture"):
		root.content_scale_size = Vector2i(1920, 1080)
		root.size = Vector2i(1280, 720)
		await process_frame
		status.boss_panel.hide()
		status._layout_ui()
		hud.set_visibility_mode(true, true)
		flow.overlay_controller.overlay_layer.hide()
		flow.overlay_controller.transition_layer.hide()
		flow.overlay_controller.toast_layer.hide()
		status.set_day_clock(120, 240, 60, "营业")
		for frame: int in range(4):
			await process_frame
			RenderingServer.force_draw(false)
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://_artifact_work/order_clock_layout.png")
	main.queue_free()
	await process_frame
	print("HARE CONTACT / ORDER HUD: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
