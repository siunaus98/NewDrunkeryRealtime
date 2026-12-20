extends SceneTree

const Groups = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks: int = 0

class TrackedOrders extends "res://Scripts/UI/OrderHud.gd":
	var layout_checks: int = 0
	var layouts: int = 0
	func _get_layout_exclusions() -> Array[Rect2]:
		layout_checks += 1
		return super._get_layout_exclusions()
	func _relayout_cards(immediate: bool = true) -> void:
		layouts += 1
		super._relayout_cards(immediate)

class TrackedStatus extends "res://Scripts/UI/RunStatusHud.gd":
	var boss_selections: int = 0
	func _select_active_boss() -> void:
		boss_selections += 1
		super._select_active_boss()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for index: int in range(4):
		await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func check_layout(hud: Node) -> void:
	for card: Control in hud.order_cards.values():
		for exclusion: Rect2 in hud._get_layout_exclusions():
			check(not card.get_global_rect().intersects(exclusion), "Cards avoid changed exclusion rectangles")
		check(card.get_global_rect().end.x <= root.get_visible_rect().size.x, "Cards remain inside resized viewport")

func spawn_boss(main: Node, path: String) -> Node:
	var boss: Node = load(path).instantiate()
	main.add_child(boss)
	stop_ticks(boss)
	return boss

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	main.get_node("OrderHud").set_script(TrackedOrders)
	main.get_node("RunStatusHud").set_script(TrackedStatus)
	root.add_child(main)
	current_scene = main
	stop_ticks(main)
	paused = false
	var hud: Node = main.get_node("OrderHud")
	var status: Node = main.get_node("RunStatusHud")
	status.set_status_visible(true)
	status.day_clock.show()
	var orders: Array[Dictionary] = []
	for slot: int in range(1, 7):
		orders.append(Groups._order("events_%d" % slot, slot, Items.DISH_RED_ID, 150))
	hud.set_orders(orders)
	await settle()
	check(not hud.is_processing(), "Order HUD needs no process callback")
	var before: int = hud.layout_checks
	var selections: int = status.boss_selections
	for index: int in range(120):
		status._process(1.0 / 60.0)
		await process_frame
	check(hud.layout_checks == before, "120 idle frames perform zero exclusion queries")
	check(status.boss_selections == selections, "120 frames without Boss perform zero Boss selection scans")
	before = hud.layouts
	status.magic_panel.position += Vector2(-50, 20)
	status.reputation_panel.hide()
	status.day_clock.position += Vector2(10, 0)
	await settle()
	check(hud.layouts == before + 1, "Several synchronous geometry changes coalesce into one relayout")
	check_layout(hud)
	before = hud.layouts
	hud.set_visibility_mode(false)
	var animation: Tween = hud.relayout_tween
	status.order_exclusions_changed.emit()
	await process_frame
	check(hud.layouts == before + 1 and hud.relayout_tween == animation, "Unchanged exclusion notification preserves toggle tween")
	await create_timer(0.3).timeout
	check(hud.can_toggle_visibility_mode(), "Toggle animation completes after unchanged notifications")
	status.hide()
	await settle()
	check(hud.layout_exclusions.is_empty(), "Hidden status layer reserves no space")
	status.show()
	status.day_clock.hide()
	await settle()
	check_layout(hud)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	await settle()
	check(hud.layout_viewport_size == Vector2(1280, 720), "Viewport resize invalidates cached layout")
	check_layout(hud)
	var boss: Node = spawn_boss(main, "res://Scenes/Enemies/scorpion_boss.tscn")
	status._process(0)
	await settle()
	check(status.active_boss == boss and status.boss_panel.visible, "Runtime Boss is tracked after its ready signal")
	check_layout(hud)
	selections = status.boss_selections
	var health: int = boss.current_health
	boss.current_health -= 500
	status._process(0)
	check(status.last_boss_health == health - 500, "Cached Boss still refreshes changed health")
	for index: int in range(120):
		status._process(0)
	check(status.boss_selections == selections, "120 Boss frames reuse active reference")
	var replacement: Node = spawn_boss(main, "res://Scenes/Enemies/monitor_boss.tscn")
	boss._die()
	status._process(0)
	check(status.active_boss == replacement, "Defeated Boss switches to cached surviving Boss")
	boss.queue_free()
	replacement.queue_free()
	status._process(0)
	check(status.active_boss == null and not status.boss_panel.visible, "Queued deletion hides stale Boss before it is freed")
	await settle()
	check(status.tracked_bosses.is_empty(), "Deleted Bosses release cached references")
	boss = spawn_boss(main, "res://Scenes/Enemies/scorpion_boss.tscn")
	status._process(0)
	check(status.active_boss == boss, "New encounter binds a Boss after the previous encounter ends")
	boss.queue_free()
	await settle()
	# A fresh HUD must also discover Bosses that predate it.
	boss = spawn_boss(main, "res://Scenes/Enemies/sandworm_boss.tscn")
	var fresh_status: Node = TrackedStatus.new()
	main.add_child(fresh_status)
	fresh_status.set_process(false)
	fresh_status._process(0)
	check(fresh_status.active_boss == boss, "HUD startup finds an already existing Boss")
	fresh_status.queue_free()
	boss.queue_free()
	await settle()
	main.queue_free()
	await settle()
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 0})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	hud = main.get_node("OrderHud")
	var tutorial: Node = main.get_node("TutorialController")
	check(hud.exclusion_providers.has(tutorial.get_instance_id()), "Dynamic tutorial registers its exclusion provider")
	check(hud.layout_exclusions.has(tutorial.actions.get_global_rect().grow(8)), "Tutorial actions reserve their settled container size")
	tutorial.actions.hide()
	await settle()
	check(not hud.layout_exclusions.has(tutorial.actions.get_global_rect().grow(8)), "Hidden tutorial actions release their area")
	tutorial.actions.show()
	await settle()
	check(hud.layout_exclusions.has(tutorial.actions.get_global_rect().grow(8)), "Shown tutorial actions restore exclusion")
	tutorial.hud.hide()
	await settle()
	check(not hud.layout_exclusions.has(tutorial.actions.get_global_rect().grow(8)), "Hidden tutorial canvas releases exclusion")
	tutorial.hud.show()
	tutorial.actions.offset_top += 20
	await settle()
	check(hud.layout_exclusions.has(tutorial.actions.get_global_rect().grow(8)), "Moved tutorial actions update exclusion")
	var tutorial_id: int = tutorial.get_instance_id()
	tutorial.queue_free()
	await settle()
	check(not hud.exclusion_providers.has(tutorial_id), "Tutorial removal unregisters provider")
	main.queue_free()
	await settle()
	print("HUD LAYOUT EVENTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
