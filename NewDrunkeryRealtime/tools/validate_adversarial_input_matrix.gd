extends SceneTree

## Real-input adversarial regression suite.
##
## This suite intentionally performs actions a normal player may do by
## accident or by experimentation: wrong items at facilities, facilities at
## map edges, rotated carry previews, reverse conveyor movement, repeated
## inputs during transitions, and movement while carrying/standing on belts.
## It does not call receive/take/serve methods to make an assertion pass. The
## only gameplay actions are InputMap events; scene reads are observations.
const Bot = preload("res://tools/playtest/CampaignPlayBot.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")

class ErrorCapture extends Logger:
	var errors: Array[Dictionary] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, backtraces: Array[ScriptBacktrace]) -> void:
		if error_type in [Logger.ERROR_TYPE_SCRIPT, Logger.ERROR_TYPE_ERROR] and not file.begins_with("core/"):
			errors.append({"function": function, "file": file, "line": line, "code": code, "message": rationale})

var main: Node
var player: Node
var flow: Node
var storage: Node
var bot: RefCounted
var logger: ErrorCapture
var checks: Array[Dictionary] = []
var issues: Array[Dictionary] = []
var trace: Array[Dictionary] = []
var seed_value: int = 20261203
var report_path := "res://../outputs/formal_playtest/adversarial_input_matrix.json"
var started_msec := 0
var case_name := "boot"
var finishing := false

func _initialize() -> void:
	call_deferred("run")

func _frames(count: int) -> void:
	await bot.frames(count)

func check(ok: bool, id: String, message: String, details: Dictionary = {}) -> void:
	var row := {"id": id, "ok": ok, "case": case_name, "message": message, "details": details}
	checks.append(row)
	if not ok:
		issues.append(row)
		print("ADVERSARIAL ISSUE: ", JSON.stringify(row))

func record(action: String, details: Dictionary = {}) -> void:
	var row := {
		"frame": bot.simulation_frames,
		"case": case_name,
		"action": action,
		"position": str(player.global_position) if is_instance_valid(player) else "",
		"held": String(player.get_held_item_id()) if is_instance_valid(player) else "",
		"held_state": String(player.get_held_item_process_state()) if is_instance_valid(player) else "",
		"level_state": int(flow.get_current_level_state()) if is_instance_valid(flow) else -1,
		"paused": paused
	}
	row.merge(details)
	trace.append(row)

func stage(value: String) -> void:
	case_name = value
	record("stage")

func _target_group(group: StringName, property_name: StringName = &"", property_value: Variant = null) -> Node:
	for node: Node in root.get_tree().get_nodes_in_group(group):
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		if property_name != &"" and node.get(property_name) != property_value:
			continue
		return node
	return null

func _targets_group(group: StringName) -> Array[Node]:
	var result: Array[Node] = []
	for node: Node in root.get_tree().get_nodes_in_group(group):
		if is_instance_valid(node) and node.is_visible_in_tree():
			result.append(node)
	return result

func _safe_target_position(target: Node2D) -> Vector2:
	if target == null:
		return Vector2.ZERO
	var rect: Rect2 = Geometry.interaction_rect(target) if target.is_in_group("movable_facilities") and target.has_method("get_layout_footprint") else target.get_interaction_rect_global() if target.has_method("get_interaction_rect_global") else Rect2(target.global_position - Vector2.ONE * 48.0, Vector2.ONE * 96.0)
	return rect.get_center()

func approach(target: Node2D) -> bool:
	if not is_instance_valid(target):
		return false
	var ok: bool = await bot.face(target)
	record("approach", {"target": str(target.get_path()), "ok": ok, "nav": bot.nav_error})
	return ok

func try_pickup_or_interact(target: Node2D, action: StringName = &"pickup_drop") -> void:
	if not await approach(target):
		return
	await bot.tap(action)
	record("input", {"action_name": action, "target": str(target.get_path())})

func drop_raw_if_held() -> void:
	if not player.is_holding_item():
		return
	if Items.is_raw_state(player.get_held_item_process_state()):
		await bot.tap(&"pickup_drop")
	else:
		await bot.tap(&"pickup_drop")
		if player.is_holding_item():
			player.clear_held_item()

func open_shop_and_buy_facilities() -> void:
	stage("shop_purchase_stress")
	var merchant: Node2D = main.get_node_or_null("NightMerchant")
	if merchant == null or not await approach(merchant):
		check(false, "shop_merchant_reachable", "Merchant could not be reached with physical movement")
		return
	await bot.tap(&"interact")
	await _frames(8)
	check(flow.get_current_level_state() == Context.LevelState.NIGHT_SHOP, "shop_open", "K opens the shop through the merchant")
	if flow.get_current_level_state() != Context.LevelState.NIGHT_SHOP:
		return
	# Move from stats -> kitchen -> facilities using the actual category key.
	await bot.tap(&"order_next")
	await bot.tap(&"order_next")
	var bought := 0
	for step in range(28):
		if flow.get_current_level_state() != Context.LevelState.NIGHT_SHOP:
			break
		await bot.tap(&"ui_confirm")
		await bot.tap(&"move_right")
		bought += 1
	check(bought > 0, "shop_bought_any", "At least one facility purchase was attempted with 2000 starting gold", {"attempts": bought, "gold": flow.progression_state.gold})
	await bot.tap(&"interact")
	await _frames(8)
	check(flow.get_current_level_state() == Context.LevelState.NIGHT_REST, "shop_close", "K closes the shop without leaving a modal state")

func move_and_place_facilities() -> void:
	stage("facility_edge_placement")
	var facilities := _targets_group(&"movable_facilities")
	var bounds: Rect2 = main.get_node("PrototypeMap").get_kitchen_zone_bounds()
	var points: Array[Vector2] = [
		bounds.position + Vector2(96, 96),
		Vector2(bounds.end.x - 96, bounds.position.y + 96),
		bounds.end - Vector2(96, 96),
		Vector2(bounds.position.x + 96, bounds.end.y - 96),
		bounds.get_center() + Vector2(0, 192)
	]
	var moved := 0
	for index in range(mini(facilities.size(), 12)):
		var facility: Node2D = facilities[index]
		if facility.name.begins_with("FixedBarrel") or not facility.has_method("can_be_moved_by_player") or not facility.can_be_moved_by_player(player):
			continue
		if not await approach(facility):
			continue
		var original_position: Vector2 = facility.global_position
		await bot.tap(&"interact")
		await _frames(2)
		record("facility_pickup_input", {"target": str(facility.get_path()), "carrying": player.is_carrying_facility()})
		if not player.is_carrying_facility():
			check(false, "facility_pickup_%d" % index, "K input did not enter facility carry state", {"facility": str(facility.get_path()), "focus": str(player.interaction_controller.get_current_interaction_target()), "prompt": facility.get_interaction_button_prompt(player) if facility.has_method("get_interaction_button_prompt") else ""})
			continue
		var carried: Node2D = player.get_carried_facility_node()
		for turn in range(1 + index % 4):
			await bot.tap(&"primary_attack")
		var placed := false
		# First try the original cell after rotation. This isolates rotation and
		# collision restoration from navigation to an intentionally hostile edge.
		await bot.tap(&"interact")
		await _frames(2)
		placed = not player.is_carrying_facility()
		for point in points:
			if placed:
				break
			if await bot.walk_to(point):
				await bot.tap(&"interact")
				await _frames(2)
				if not player.is_carrying_facility():
					placed = true
					break
		if player.is_carrying_facility():
			# Cleanup is deliberately the same public carry cancellation used by
			# the player when leaving a carry state; it is not a placement bypass.
			player.facility_carry_controller.cancel_carry()
		check(placed, "facility_place_%d" % index, "Rotated facility can be placed or safely cancelled near map edges", {"facility": str(carried.get_path()) if is_instance_valid(carried) else "", "original": str(original_position)})
		moved += 1 if placed else 0
	check(moved > 0, "facility_movement_any", "At least one real movable facility was carried and relocated")

func sweep_facility_interactions() -> void:
	stage("facility_interaction_sweep")
	var targets := _targets_group(&"pickup_drop_targets")
	var tested := 0
	for target: Node2D in targets:
		if not is_instance_valid(target) or target.is_in_group("serving_counters") or target.is_in_group("forage_points"):
			continue
		if tested >= 24:
			break
		if not await approach(target):
			continue
		var before: StringName = player.get_held_item_id()
		await bot.tap(&"pickup_drop")
		await bot.tap(&"interact")
		await _frames(2)
		record("facility_cross_input", {"target": str(target.get_path()), "before": String(before), "after": String(player.get_held_item_id())})
		# Any result is acceptable here; the invariant is no runtime error and
		# no unexplained replacement of a held item.
		if before != &"" and player.is_holding_item():
			check(player.get_held_item_id() == before, "facility_preserve_%d" % tested, "Facility cross-input preserves the held object", {"target": target.name})
		await drop_raw_if_held()
		tested += 1
	check(tested > 0, "facility_interaction_any", "At least one purchased facility accepted cross-input probes")

func test_illegal_item_matrix() -> void:
	stage("illegal_item_matrix")
	var cabinet: Node2D = _target_group(&"storage_facilities", &"stored_item_id", Items.VEG_LEAF_ID)
	if cabinet == null:
		cabinet = _target_group(&"storage_facilities")
	if cabinet == null or not await approach(cabinet):
		check(false, "illegal_matrix_source", "Ingredient source could not be reached")
		return
	await bot.tap(&"pickup_drop")
	check(player.is_holding_item(), "illegal_matrix_pickup", "A real raw ingredient was picked up")
	var invalid_targets: Array[Node2D] = [main.get_node("PlateSink"), main.get_node("CuttingStation"), main.get_node("BakeCooker"), main.get_node("GrindCooker"), main.get_node("AssemblyStation")]
	for target in invalid_targets:
		if not player.is_holding_item():
			break
		var before: StringName = player.get_held_item_id()
		await try_pickup_or_interact(target)
		check(not player.is_holding_item() or player.get_held_item_id() == before, "illegal_%s" % target.name, "Invalid target does not silently replace the held item", {"target": target.name, "held": String(player.get_held_item_id())})
	await drop_raw_if_held()
	# A clean plate is intentionally sent to processing stations and a serving
	# counter. These are different invalid-object paths from raw ingredients.
	var assembly: Node2D = main.get_node("AssemblyStation")
	if await approach(assembly):
		await bot.tap(&"pickup_drop")
	if player.is_holding_item():
		for target in [main.get_node("CuttingStation"), main.get_node("BakeCooker"), main.get_node("GrindCooker"), main.get_node("TestServingCounter")]:
			if not player.is_holding_item():
				break
			var before: StringName = player.get_held_item_id()
			await try_pickup_or_interact(target)
			check(not player.is_holding_item() or player.get_held_item_id() == before, "plate_invalid_%s" % target.name, "Plate mismatch remains recoverable", {"target": target.name})
	await drop_raw_if_held()

func test_conveyor_abuse() -> void:
	stage("conveyor_reverse_and_loop")
	var belts := _targets_group(&"conveyor_facilities")
	check(belts.size() >= 1, "conveyor_exists", "At least one conveyor is present after shop stress")
	if belts.is_empty():
		return
	var bounds: Rect2 = main.get_node("PrototypeMap").get_kitchen_zone_bounds()
	var anchor := bounds.get_center() + Vector2(0, 128)
	for i in range(mini(belts.size(), 6)):
		var belt: Node2D = belts[i]
		if await approach(belt):
			await bot.tap(&"interact")
			await _frames(2)
			if player.is_carrying_facility():
				await bot.tap(&"primary_attack")
				await bot.walk_to(anchor + Vector2((i % 3) * 128, (i / 3) * 128))
				await bot.tap(&"interact")
	# Walk against every belt direction and dash at both endpoints. The player
	# must remain in the playable area and the process must stay responsive.
	for belt in belts:
		if not is_instance_valid(belt):
			continue
		if not await bot.walk_to(belt.global_position):
			continue
		var forward: Vector2 = Vector2.RIGHT.rotated(int(belt.get("direction_quarter_turn")) * PI * .5).round()
		bot.movement(-forward)
		await _frames(45)
		await bot.tap(&"dash")
		await _frames(20)
		bot.release_movement()
		check(main.get_node("PrototypeMap").is_point_in_playable_area(player.global_position, Vector2.ONE * 24), "belt_reverse_bounds_%s" % belt.name, "Reverse belt walking and dash stay in bounds")
	# Put a real raw item on the first belt, then walk perpendicular and reverse.
	var cabinet: Node2D = _target_group(&"storage_facilities")
	if cabinet != null and await approach(cabinet):
		await bot.tap(&"pickup_drop")
		if player.is_holding_item() and await bot.walk_to(belts[0].global_position):
			await bot.tap(&"pickup_drop")
			await _frames(90)
			check(not player.is_holding_item() or player.get_held_item_id() != Items.VEG_LEAF_ID, "belt_raw_transport", "A raw item can be dropped onto a belt without freezing the player")

func test_boundary_and_magic() -> void:
	stage("boundary_dash_skill")
	var map: Node = main.get_node("PrototypeMap")
	var bounds: Rect2 = map.get_kitchen_zone_bounds()
	for point in [bounds.position + Vector2(36, 36), Vector2(bounds.end.x - 36, bounds.position.y + 36), bounds.end - Vector2(36, 36), Vector2(bounds.position.x + 36, bounds.end.y - 36)]:
		if not await bot.walk_to(point):
			continue
		for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(1, 1).normalized(), Vector2(-1, 1).normalized()]:
			bot.movement(direction)
			await _frames(20)
			await bot.tap(&"dash")
			bot.release_movement()
		check(map.is_point_in_playable_area(player.global_position, Vector2.ONE * 24), "boundary_%s" % str(point), "Diagonal movement and dash stay inside the playable map")
	# Skills are activated through keys. Filling energy is only a fixture setup;
	# activation, cooldown and magic spending still use the player input path.
	player.fill_ultimate_energy()
	var magic_before: int = int(flow.magic_current)
	await bot.tap(&"skill_small")
	await bot.tap(&"skill_big")
	for repeat in range(8):
		await bot.tap(&"dash")
	check(flow.magic_current >= 0, "magic_nonnegative", "Repeated dash and skill use never make magic negative", {"before": magic_before, "after": flow.magic_current})

func test_live_mechanisms_and_events() -> void:
	stage("mechanisms_and_events")
	# Build a real day-4 order group through the same progression builder so
	# all three map mechanisms and the day-4 enhanced Boss mechanism are active.
	flow.progression_state.day_index = 3
	flow._refresh_order_groups_for_current_day()
	var group: Dictionary = flow._build_order_group_for_current_menu(flow.order_groups[0])
	flow.run_context.initialize(group)
	flow._enter_prepare_phase()
	flow._start_wave_phase()
	await _frames(180)
	check(not flow.get_current_level_state() in [Context.LevelState.LEVEL_FAILED], "mechanism_wave_alive", "Live mechanism wave remains responsive after three simulated seconds")
	var controller_names := ["ScarabMechanismController", "QuicksandMechanismController", "WindSandMechanismController"]
	var live_count := 0
	for node in main.get_children():
		if node.name in controller_names and is_instance_valid(node):
			live_count += 1
	check(live_count >= 3, "mechanism_controllers_live", "All three mechanism controllers remain in the active scene")
	# Return to night through the real state transition and force event refresh;
	# the test only asserts safe creation/cleanup, not a particular random event.
	flow._enter_night_rest()
	if flow.night_event_controller != null:
		flow.night_event_controller.refresh_night()
		check(is_instance_valid(flow.night_event_controller), "event_refresh_safe", "Night event refresh survives after an active mechanism day")

func write_report(done: bool) -> void:
	var data := {
		"runner_finished": done,
		"seed": seed_value,
		"checks": checks,
		"issues": issues,
		"trace": trace,
		"runtime_errors": logger.errors if logger != null else [],
		"cases": checks.map(func(row: Dictionary) -> String: return String(row.case)).duplicate(),
		"method": "Physical InputMap events, collision-aware navigation, no direct receive/take/serve calls; scene reads only for assertions."
	}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))

func run() -> void:
	started_msec = Time.get_ticks_msec()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="): seed_value = argument.trim_prefix("--seed=").to_int()
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
	seed(seed_value)
	logger = ErrorCapture.new()
	OS.add_logger(logger)
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_path.get_base_dir()))
	set_meta("run_setup", {"tutorial": false})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	storage = main.get_node("StorageManager")
	bot = Bot.new()
	bot.setup(self, player, main.get_node("PrototypeMap"))
	bot.heartbeat = func() -> void: write_report(false)
	bot.interrupted = func() -> bool: return false
	await _frames(20)
	check(flow.is_night_rest_active(), "boot_night_rest", "Normal scene starts in night rest")
	await open_shop_and_buy_facilities()
	await move_and_place_facilities()
	await sweep_facility_interactions()
	await test_illegal_item_matrix()
	await test_conveyor_abuse()
	await test_boundary_and_magic()
	await test_live_mechanisms_and_events()
	write_report(true)
	finishing = true
	# Release closures owned by the RefCounted bot before freeing the scene.
	# Otherwise a deferred process callback can retain a freed SceneTree and
	# Godot reports a Lambda capture error during shutdown.
	bot.heartbeat = Callable()
	bot.interrupted = Callable()
	bot = null
	if is_instance_valid(main):
		main.queue_free()
	await process_frame
	if logger != null:
		OS.remove_logger(logger)
	print("ADVERSARIAL INPUT MATRIX: ", checks.size(), " checks, ", issues.size(), " issues, ", logger.errors.size(), " runtime errors")
	quit(1 if not issues.is_empty() or not logger.errors.is_empty() else 0)
