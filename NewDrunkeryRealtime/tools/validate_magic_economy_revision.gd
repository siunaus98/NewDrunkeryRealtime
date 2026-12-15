extends SceneTree

const MAIN = preload("res://Scenes/Main/main.tscn")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const Effects = preload("res://Scripts/Facilities/FacilityControlEffect.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var main: Node
var player: Node
var flow: Node

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	main = MAIN.instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	for node: Node in main.find_children("*", "", true, false):
		node.process_mode = Node.PROCESS_MODE_DISABLED
	check(flow.magic_max == 10 and is_equal_approx(flow.magic_regen_interval, 10.0), "Run starts with 10 magic and ten-second passive recovery")
	flow.magic_current = 0
	paused = false
	flow.magic_regen_remaining = 0.0
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	flow._update_magic(0.1)
	check(flow.magic_current == 1, "Passive recovery adds one magic")
	flow.magic_current = 4
	flow.add_magic_capacity_bonus(2)
	check(flow.magic_max == 12 and flow.magic_current == 4, "Capacity upgrade is long-term and does not refill")
	flow.magic_current = 10
	check(player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT), "Dash spends magic when available")
	check(flow.magic_current == 9, "Dash costs one magic")
	player.combat_controller.reset_temporary_state()
	flow.magic_current = 0
	check(not player.combat_controller.try_dash(Vector2.RIGHT, Vector2.RIGHT), "Dash is blocked at zero magic")
	var net := Catalog.create(&"net_rack")
	main.add_child(net)
	flow.magic_current = 10
	var normal: Node2D = load("res://Scenes/Enemies/pig_enemy.tscn").instantiate()
	main.add_child(normal)
	normal.global_position = player.global_position + Vector2(20, 0)
	Effects.attach(normal, 5.0, 5.0, 1.0, 0.0, false, 2.0)
	check(Effects.rooted(normal) and Effects.damage(normal, 10) == 20, "Magic net doubles normal enemy damage")
	var boss: Node2D = load("res://Scenes/Enemies/sandworm_boss.tscn").instantiate()
	main.add_child(boss)
	Effects.attach(boss, 0.0, 6.0, 0.7, 6.0, false, 1.25, true)
	check(is_equal_approx(Effects.speed(boss), 0.7) and Effects.damage(boss, 100) == 125, "Magic net slows and exposes bosses")
	check(int(Catalog.definition(&"trap_rack").limit) == 0, "Traps are repeatable")
	check(int(Catalog.definition(&"ballista").cost) == 80 and int(load("res://Scripts/Facilities/BallistaBolt.gd").new().damage) == 150, "Ballista baseline price and damage match the current facility upgrade model")
	main.queue_free()
	await process_frame
	print("MAGIC ECONOMY REVISION: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
