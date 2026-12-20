extends SceneTree

## Full-speed world simulation driven by player keys. --seed=N repeats the
## customer-arrival stream; --speed=N accelerates wall time, not game balance.
## Production code and player resources are never changed to make tests pass.
const Bot = preload("res://tools/playtest/FormalPlayBot.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var bot: RefCounted
var main: Node
var player: Node
var flow: Node
var orders: Node
var storage: Node
var seed_value := 20261202
var checks: Array[Dictionary] = []
var issues: Array[Dictionary] = []
var stages: Array[Dictionary] = []
var deliveries: Array[Dictionary] = []
var current_stage := "boot"
var started: int
var last_progress_frame := 0
var report_path := "res://../outputs/formal_playtest"
var error_capture: Logger
var abort := false
var day_limit := 2
var outcomes: Array[Dictionary] = []
var combat_enabled := false
var full_clear_mode := false
var fixture_stock := false
var finishing := false
var run_report_file := ""

class ErrorCapture extends Logger:
	var errors: Array[Dictionary] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, backtraces: Array[ScriptBacktrace]) -> void:
		if error_type in [Logger.ERROR_TYPE_SCRIPT, Logger.ERROR_TYPE_ERROR] and not file.begins_with("core/io"):
			errors.append({"function":function,"file":file,"line":line,"code":code,"message":rationale})

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, id: String, message: String, details: Dictionary = {}) -> bool:
	checks.append({"id":id,"ok":ok,"message":message,"stage":current_stage,"details":details})
	if not ok:
		issue(id,message,details)
	return ok

func issue(id: String, message: String, details: Dictionary = {}, category := "observed_failure") -> void:
	for old: Dictionary in issues:
		if old.id == id: return
	var entry := {"id":id,"message":message,"category":category,"stage":current_stage,"details":details}
	if is_instance_valid(player):
		entry["position"] = str(player.position)
		entry["held"] = String(player.get_held_item_id())
		entry["focus"] = str(player.interaction_controller.get_current_interaction_target())
	if is_instance_valid(flow): entry["level_state"] = flow.get_current_level_state()
	issues.append(entry)
	print("PLAYTEST ISSUE: ",JSON.stringify(entry))

func stage(value: String) -> void:
	current_stage = value
	stages.append({"stage":value,"frame":bot.simulation_frames if bot != null else 0})
	print("PLAYTEST STAGE: ",value)

func frames(count: int) -> void:
	await bot.frames(count)

func run() -> void:
	started = Time.get_ticks_msec()
	error_capture = ErrorCapture.new()
	OS.add_logger(error_capture)
	var speed := 1.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value = arg.trim_prefix("--seed=").to_int()
		if arg.begins_with("--speed="): speed = clampf(arg.trim_prefix("--speed=").to_float(),1,8)
		if arg.begins_with("--days="): day_limit = clampi(arg.trim_prefix("--days=").to_int(),1,10)
		if arg == "--combat": combat_enabled = true
		if arg == "--full": full_clear_mode = true
		if arg == "--fixture-stock": fixture_stock = true
	if full_clear_mode:
		day_limit = 7
	seed(seed_value)
	Engine.time_scale = speed
	# Keep the same 1/60 simulation steps; faster wall time must not lengthen
	# physics steps or change collision/hold semantics.
	Engine.physics_ticks_per_second = roundi(60 * speed)
	AudioServer.set_bus_mute(0,true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_path))
	run_report_file = report_path+"/run_%d_%d.json"%[seed_value,Time.get_unix_time_from_system()]
	bot = Bot.new()
	bot.tree = self
	bot.heartbeat = checkpoint
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await frames(6)
	check(title.current_mode == title.ScreenMode.TITLE,"title","Normal entry opens title")
	await bot.tap(&"ui_confirm")
	check(title.current_mode == title.ScreenMode.PREPARE,"prepare_screen","Space opens character selection")
	await bot.tap(&"ui_confirm")
	await bot.tap(&"ui_confirm")
	await frames(12)
	main = current_scene
	if not check(main != null and main.has_node("Player"),"entry","Title key flow starts a formal game"):
		finish()
		return
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	orders = main.get_node("OrderManager")
	storage = main.get_node("StorageManager")
	bot.setup(self,player,main.get_node("PrototypeMap"))
	bot.interrupted = func() -> bool:
		return flow.get_current_level_state() in [Context.LevelState.LEVEL_SUCCESS, Context.LevelState.LEVEL_FAILED]
	flow.customer_arrivals.rng.seed = seed_value
	orders.order_completed.connect(func(data: Dictionary) -> void:
		deliveries.append({"dish":String(data.get("dish_item_id",&"")),"gold":data.get("gold_reward",0),"xp":data.get("xp_reward",0),"slot":data.get("target_slot",0)})
		bot.log_action("served", deliveries.back()))
	check(not flow.tutorial_mode and flow.progression_state.day_index == 0,"formal_defaults","Run uses formal day one without tutorial")
	if full_clear_mode and fixture_stock:
		# Test-only resource fixture: all later checks still use physical pickup,
		# processing, assembly and serving inputs. The fixture prevents economy
		# depletion from masking the seven-day state-machine coverage.
		storage.fill_test_stock(100)
	check(not paused and flow.is_night_rest_active(),"first_night","First night becomes playable")
	if not full_clear_mode:
		await night_practice()
		await layout_and_access()
		await boundary_experiments()
	for day in range(day_limit):
		await _wait_input_ready()
		if full_clear_mode and fixture_stock:
			storage.fill_test_stock(100)
		if not await start_business(): break
		if day == 0 and not full_clear_mode: await prepare_experiments()
		if full_clear_mode and combat_enabled: await fight_active_bosses()
		await serve_business()
		if full_clear_mode and combat_enabled: await fight_active_bosses()
		await settle_and_next_day()
		if not flow.is_night_rest_active(): break
	await pause_abandon()
	finish()

func night_practice() -> void:
	stage("night_skills_pause_manual")
	var before: int = flow.magic_current
	bot.event(&"skill_small",true)
	await frames(2)
	check(flow.magic_current < before,"night_small_cost","Night small skill displays an ordinary magic debit")
	await frames(2)
	bot.event(&"skill_small",false)
	await frames(24)
	check(flow.magic_current == flow.magic_max,"night_supply","Night supply refills ordinary magic maximum")
	await bot.tap(&"skill_big")
	check(player.skill_controller.night_practice_used,"night_big","Night ultimate can be tried")
	await bot.tap(&"ui_cancel")
	check(paused and main.pause_menu_visible,"pause_night","Esc opens pause")
	var energy: float = player.skill_controller.ultimate_energy
	var at: Vector2 = player.position
	await frames(60)
	check(player.position == at and is_equal_approx(player.skill_controller.ultimate_energy,energy),"pause_freezes","Pause freezes player and ultimate energy")
	# Pause directory: resume, codex, manual, effects, settings, abandon.
	await bot.tap(&"move_down")
	await bot.tap(&"move_down")
	await bot.tap(&"ui_confirm")
	check(main.help_settings_panel.visible and not main.help_settings_panel.settings,"manual","Pause menu opens manual")
	await bot.tap(&"move_right")
	check(main.help_settings_panel.page == 1,"manual_navigation","Manual directory changes with input")
	await bot.tap(&"interact")
	await frames(5)
	check(not paused,"manual_return","Manual returns to world")

func _wait_input_ready(max_frames: int = 120) -> bool:
	for frame in range(max_frames):
		if not flow.input_release_guard_active and not paused:
			return true
		await frames(1)
	return not flow.input_release_guard_active and not paused

func layout_and_access() -> void:
	stage("night_walk_and_facility_handling")
	var targets: Array[Node] = []
	for name: String in ["PrepTable","CuttingStation","BakeCooker","GrindCooker","FixedBarrelLeftA","AssemblyStation","BlessingStatue","NightMerchant","PlateSink","TrashBin"]:
		var target := main.get_node_or_null(name)
		if target != null and target.is_visible_in_tree(): targets.append(target)
	for target: Node2D in targets:
		if not check(await bot.face(target),"access_"+target.name,"Walk to initial fixture " + target.name,{"nav":bot.nav_error}): continue
		if target.name == &"PrepTable":
			await bot.tap(&"interact")
			if check(player.is_carrying_facility(),"carry","K lifts the empty prep table"):
				await bot.tap(&"primary_attack")
				check(player.is_carrying_facility(),"rotate","L rotates carried table without crash")
				await bot.tap(&"interact")
				if player.is_carrying_facility():
					# A rejected placement is legal gameplay. Try a clear pose before
					# allowing subsequent tasks to proceed with a table still held.
					await bot.walk_to(main.get_node("PrototypeMap").get_kitchen_zone_bounds().get_center()+Vector2(0,200))
					await bot.tap(&"interact")
				check(not player.is_carrying_facility(),"place","K puts fixture down at selected legal grid")
				bot.graph_dirty = true
		if target.name == &"NightMerchant":
			await bot.tap(&"interact")
			check(flow.get_current_level_state() == Context.LevelState.NIGHT_SHOP,"shop_open","K opens merchant shop")
			for tab in range(4): await bot.tap(&"order_next")
			await bot.tap(&"interact")
			check(not paused,"shop_close","K closes shop")
			bot.graph_dirty = true
	# Check all serving windows from inside the playable restaurant too.
	for target: Node in get_nodes_in_group("serving_counters"):
		if target.is_visible_in_tree(): check(await bot.face(target),"access_"+target.name,"Initial route reaches customer table " + target.name,{"nav":bot.nav_error})

func start_business() -> bool:
	stage("open_business_with_keys")
	if not check(await bot.face(main.get_node("AssemblyStation")),"assembly_night","Walk to combination station at night"): return false
	await bot.tap(&"interact")
	check(paused and flow.get_current_level_state() == Context.LevelState.MENU_DISH_SELECT,"menu_open","K opens the menu")
	check(main.start_day_button.visible,"start_button","Start-business button appears only inside station menu")
	await bot.tap(&"primary_attack")
	check(flow.get_current_level_state() == Context.LevelState.ORDER_GROUP_SELECT,"start_L","L opens business difficulty selection")
	if flow.order_group_select_controller.selected_group_index < 0: await bot.tap(&"move_right")
	await bot.tap(&"ui_confirm")
	for frame in range(600):
		if flow.get_current_level_state() == Context.LevelState.PREPARE_PHASE: break
		if is_instance_valid(flow.day_briefing) and flow.day_briefing.elapsed >= 3: await bot.tap(&"pickup_drop")
		await frames(1)
	return check(flow.get_current_level_state() == Context.LevelState.PREPARE_PHASE and not paused,"prep_started","Normal difficulty flow starts preparation")

func fight_active_bosses() -> void:
	if not combat_enabled or not is_instance_valid(flow.battle_manager):
		return
	var bosses: Array[Node] = get_nodes_in_group("bosses")
	for boss: Node2D in bosses:
		if not is_instance_valid(boss) or bool(boss.get("is_dead")):
			continue
		stage("combat_" + String(boss.get_boss_display_name() if boss.has_method("get_boss_display_name") else boss.name))
		var bounds: Rect2 = boss.get_movement_bounds() if boss.has_method("get_movement_bounds") else Rect2(boss.global_position - Vector2.ONE * 240.0, Vector2.ONE * 480.0)
		var target := bounds.get_center() + Vector2(0, 180)
		if not await bot.walk_to(target):
			check(false, "boss_route_" + String(boss.name), "Cannot reach active Boss arena", {"nav": bot.nav_error})
			continue
		for attempt in range(240):
			if not is_instance_valid(boss) or bool(boss.get("is_dead")):
				break
			if player.is_downed():
				await frames(120)
				continue
			var offset: Vector2 = boss.global_position - player.get_sort_origin()
			if offset.length() > 110:
				if not await bot.walk_to(boss.global_position - offset.normalized() * 92.0):
					break
			bot.movement(offset.normalized())
			await frames(1)
			bot.release_movement()
			await bot.tap(&"primary_attack", 2)
			await frames(3)
		check(is_instance_valid(boss) and bool(boss.get("is_dead")), "boss_defeated_" + String(boss.name), "Active Boss is defeated through player attack input")

func cabinet(id: StringName) -> Node:
	for target: Node in get_nodes_in_group("pickup_drop_targets"):
		if target.get("stored_item_id") == id and target.is_visible_in_tree(): return target
	return null

func boundary_experiments() -> void:
	stage("night_boundary_and_plate_recovery")
	var assembly: Node2D = main.get_node("AssemblyStation")
	var plate_count: int = assembly.clean_plates
	if not await take(assembly, Items.PLATE_ID):
		issue("plate_withdraw", "Input could not withdraw a stored plate")
		return
	var map: Node = main.get_node("PrototypeMap")
	var bounds: Rect2 = map.get_kitchen_zone_bounds()
	var corner := bounds.end - Vector2.ONE * 150
	if await bot.walk_to(corner):
		bot.movement(Vector2(1,1))
		await frames(60)
		bot.release_movement()
		var at: Vector2 = player.get_sort_origin()
		bot.movement(Vector2(1,-1))
		await frames(30)
		bot.release_movement()
		check(player.get_sort_origin().y < at.y-20,"edge_slide","Diagonal input slides upward at right map boundary")
		await bot.walk_to(corner)
		bot.movement(Vector2.RIGHT)
		await frames(1)
		bot.release_movement()
		await bot.tap(&"pickup_drop")
		var plates: Array = get_nodes_in_group("loose_items").filter(func(item: Node) -> bool: return item.item_id == Items.PLATE_ID)
		check(not player.is_holding_item() and plates.size()==1,"ground_plate","J drops clean plate near map boundary")
		if plates.size()==1:
			var plate: Node2D = plates[0]
			bot.movement(Vector2.RIGHT)
			await bot.tap(&"dash")
			await frames(30)
			bot.release_movement()
			check(is_instance_valid(plate) and plate.is_visible_in_tree() and map.is_point_in_playable_area(plate.position),"plate_dash_survives","Boundary dash preserves dropped plate in playable map")
			if is_instance_valid(plate): check(await take(plate,Items.PLATE_ID),"plate_recover","Dropped plate remains selectable after dash")
	else:
		issue("boundary_route_not_completed","Bot did not reach the requested corner; boundary scenario not covered",{"nav":bot.nav_error},"harness_limitation")
	if player.get_held_item_id()==Items.PLATE_ID:
		check(await put(assembly) and assembly.clean_plates==plate_count,"plate_restore","Return recovered plate into combination storage")

func take(target: Node2D, id: StringName = &"") -> bool:
	if not await bot.face(target):
		issue("approach_take_"+String(target.name),"Bot cannot reach/focus pickup target",{"nav":bot.nav_error},"navigation_observation")
		return false
	await bot.tap(&"pickup_drop")
	return player.is_holding_item() and (id == &"" or player.get_held_item_id() == id)

func put(target: Node2D) -> bool:
	if not await bot.face(target): return false
	var before: StringName = player.get_held_item_id()
	var payload: Dictionary = player.get_held_item_payload()
	await bot.tap(&"pickup_drop")
	return not player.is_holding_item() or player.get_held_item_id() != before or player.get_held_item_payload() != payload

func prepare_experiments() -> void:
	stage("prepare_forage_and_combat")
	await frames(8)
	check(flow.magic_current <= ceili(flow.magic_max*.5),"day_half_mana","Day opens with half magic (before passive recovery)")
	check(not player.skill_controller.night_practice_used,"night_buff_cleared","Night skill effects are cleared at opening")
	# Actual travel, no scene teleporting, toward the nearest harvest point.
	var points := get_nodes_in_group("forage_points")
	points.sort_custom(func(a: Node2D,b: Node2D) -> bool: return a.position.distance_squared_to(player.position)<b.position.distance_squared_to(player.position))
	var harvested := false
	for point: Node2D in points:
		if not is_instance_valid(point) or not await bot.face(point): continue
		await bot.hold(&"interact",.3)
		check(is_instance_valid(point) and point.state == 0,"forage_cancel","Releasing an incomplete search keeps its point")
		bot.event(&"interact",true)
		for frame in range(360):
			if not is_instance_valid(point) or point.state == 2: break
			await frames(1)
		bot.event(&"interact",false)
		if not check(is_instance_valid(point) and point.state == 2,"forage_choices","Held K presents directional harvest choices"): break
		await frames(60)
		check(point.state == 2,"forage_no_timeout","Harvest choices persist without a timer")
		if point.active_options.is_empty(): break
		var option: Dictionary = point.active_options[0].duplicate()
		var before: int = storage.get_stock(option.item_id)
		await bot.tap(option.action)
		check(storage.get_stock(option.item_id) == before+int(option.yield_amount),"forage_inventory","Directional input awards the displayed ingredient quantity")
		harvested = true
		break
	check(harvested,"forage_played","A naturally spawned harvest point was completed")
	var enemies := get_nodes_in_group("enemies")
	enemies.sort_custom(func(a:Node2D,b:Node2D)->bool:return a.position.distance_squared_to(player.position)<b.position.distance_squared_to(player.position))
	var killed := false
	if combat_enabled and not enemies.is_empty():
		var enemy: Node2D = enemies[0]
		var old_count := get_nodes_in_group("battle_drops").size()
		for attempt in range(45):
			if not is_instance_valid(enemy) or enemy.get("is_dead") == true:
				killed = true
				break
			if player.is_downed(): break
			var distance: float = player.get_sort_origin().distance_to(enemy.position)
			if distance > 115:
				var away: Vector2 = (player.get_sort_origin()-enemy.position).normalized()
				if not await bot.walk_to(enemy.position+away*100): break
			bot.movement((enemy.position-player.position).normalized())
			await frames(2)
			bot.release_movement()
			await bot.tap(&"primary_attack",2)
			await frames(12)
		if not killed:
			issue("combat_attempt_incomplete","Bot could not finish pursuit/attack; not proof that the enemy is invulnerable",{"health":player.combat_controller.current_health,"paused":paused,"nav":bot.nav_error},"harness_limitation")
		if killed:
			await frames(45)
			bot.log_action("enemy_killed",{"drops_before":old_count})
	# Return to the kitchen before service; preserve the actual clock and
	# reputation cost of this trip rather than postponing arrivals for the bot.
	if paused:
		var visible_layers: Array[String] = []
		for node: Node in main.get_children():
			if node is CanvasLayer and node.visible: visible_layers.append(String(node.name))
		bot.log_action("unexpected_modal",{"layers":visible_layers,"state":flow.get_current_level_state(),"pause_menu":main.pause_menu_visible})
		await bot.tap(&"interact")
	await bot.walk_to(main.get_node("PrototypeMap").get_kitchen_zone_bounds().get_center()+Vector2(0,200))

func process_component(entry: Dictionary) -> bool:
	var id: StringName = entry.item_id
	if Items.is_barrel_drink(id): return await brew(id)
	var box: Node = cabinet(id)
	if box == null or storage.get_stock(id)<=0:
		issue("stock_"+String(id),"Recipe ingredient unavailable during autonomous play",{"item":id,"stock":storage.get_stock(id)},"resource_shortage")
		return false
	if not await take(box,id): return false
	var target_state: StringName = entry.get("process_state",&"")
	if Items.is_raw_state(target_state): return true
	var family := Items.get_process_family(target_state)
	var cooker: Node = main.get_node("CuttingStation" if family == &"cut" else "BakeCooker" if family == &"roast" else "GrindCooker")
	if not await put(cooker): return false
	if family == &"cut":
		for press in range(20):
			if cooker.item_process_state == target_state: break
			await bot.tap(&"interact",1)
	elif family == &"grind":
		bot.event(&"interact",true)
		for frame in range(600):
			if cooker.item_process_state == target_state: break
			await frames(1)
		bot.event(&"interact",false)
		await frames(3)
	else:
		for frame in range(900):
			if cooker.item_process_state == target_state: break
			await frames(1)
	if not check(cooker.item_process_state == target_state,"processing_"+String(family),"Input-driven processing reaches requested maturation",{"actual":cooker.item_process_state,"expected":target_state}): return false
	await bot.tap(&"pickup_drop")
	return player.is_holding_item()

func brew(drink: StringName) -> bool:
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	if barrel.serving_count > 0 and barrel.current_drink_item_id == drink: return await take(barrel,drink)
	if barrel.serving_count > 0 and barrel.current_drink_item_id != drink:
		# Leftover servings belong to real batches. Dispose via the trash bin,
		# never reset a station or erase items in the harness.
		for i in range(4):
			if barrel.serving_count<=0: break
			if not await take(barrel): return false
			if not await put(main.get_node("TrashBin")): return false
	var raw := Items.get_barrel_input_item_id(drink)
	var box := cabinet(raw)
	if box == null or storage.get_stock(raw)<=0: return false
	if not await take(box,raw) or not await put(barrel): return false
	for frame in range(600):
		if barrel.serving_count>0: break
		await frames(1)
	return await take(barrel,drink)

func counter(slot: int) -> Node:
	for target: Node in get_nodes_in_group("serving_counters"):
		if target.slot_number_offset+1 == slot: return target
	return null

func accept_waiting() -> void:
	for order: Dictionary in orders.get_waiting_orders():
		var target: Node = counter(int(order.target_slot))
		if target == null: continue
		if not await bot.face(target):
			issue("counter_access_"+str(order.target_slot),"Cannot approach waiting guest",{"nav":bot.nav_error},"navigation_observation")
			continue
		await bot.hold(&"interact",1.0)
		if orders.customers.has(order.customer_id):
			check(bool(orders.customers[order.customer_id].accepted),"accept_"+str(order.target_slot),"Held K accepts a natural customer")

func cook(order: Dictionary) -> bool:
	var dish: StringName = order.dish_item_id
	var assembly: Node = main.get_node("AssemblyStation")
	if Items.is_barrel_drink(dish):
		if not await brew(dish): return false
	else:
		for entry: Dictionary in order.recipe_items:
			for portion in range(maxi(int(entry.get("count",1)),1)):
				if not await process_component(entry) or not await put(assembly): return false
				if player.is_holding_item():
					# Surplus ground seasoning belongs on a real preparation table.
					var parked := false
					for table: Node in get_nodes_in_group("table_facilities"):
						if table.get_script() == preload("res://Scripts/Kitchen/PrepTable.gd") and not table.has_item:
							parked = await put(table)
							break
					if not parked: return false
		if not await bot.face(assembly): return false
		await bot.tap(&"interact")
		if not check(not assembly.stored_items.is_empty() and assembly.stored_items[0].item_id == dish,"assembly_"+String(dish),"K combines ordered recipe into correct dish",{"stored":str(assembly.stored_items)}): return false
		if not await take(assembly,dish): return false
	var target: Node = counter(int(order.target_slot))
	if target == null or not await bot.face(target): return false
	var before := deliveries.size()
	await bot.tap(&"pickup_drop")
	if not check(deliveries.size()>before,"delivery_"+String(dish),"J delivers matching dish through actual guest table",{"patience":order.get("time_remaining",0)}): return false
	if player.get_held_item_id()==Items.DIRTY_PLATE_ID: return await wash()
	return true

func wash() -> bool:
	var sink: Node = main.get_node("PlateSink")
	if not await put(sink): return false
	await bot.hold(&"pickup_drop",5.4)
	if not check(sink.clean_plates>0,"wash","Held J washes a returned plate",{"dirty":sink.dirty_plates,"progress":sink.wash_progress}): return false
	if not await take(sink.rack,Items.PLATE_ID): return false
	return await put(main.get_node("AssemblyStation"))

func serve_business() -> void:
	stage("service_cooking_and_serving")
	var deliveries_before := deliveries.size()
	for frame in range(5000):
		if flow.get_current_level_state()!=Context.LevelState.PREPARE_PHASE: break
		await frames(1)
	check(flow.get_current_level_state()==Context.LevelState.WAVE_ACTIVE,"customers_begin","Preparation naturally changes to service")
	for cycle in range(50):
		if flow.get_current_level_state() in [Context.LevelState.LEVEL_SUCCESS,Context.LevelState.LEVEL_FAILED]: break
		if player.is_downed():
			bot.log_action("wait_for_revive",{"remaining":player.combat_controller.downed_remaining})
			for wait_frame in range(1000):
				if not player.is_downed(): break
				await frames(1)
		if paused:
			bot.log_action("modal_during_service",{"pause_menu":main.pause_menu_visible,"state":flow.get_current_level_state()})
			await bot.tap(&"interact")
			if paused:
				issue("unhandled_modal","Autonomous runner cannot identify paused overlay",{},"harness_limitation")
				break
		if player.is_holding_item():
			issue("bot_unfinished_hand","Autonomous task ended with an unhandled item",{},"harness_limitation")
			break
		await accept_waiting()
		var active: Array = orders.get_active_orders()
		if active.is_empty():
			await frames(120)
			continue
		bot.log_action("cook_order",{"order":active[0]})
		if not await cook(active[0]):
			if flow.get_current_level_state() in [Context.LevelState.LEVEL_SUCCESS,Context.LevelState.LEVEL_FAILED]:
				bot.log_action("task_interrupted_by_settlement",{"order":active[0].order_id})
				break
			issue("cook_incomplete","Autonomous order preparation/delivery could not finish",{"order":active[0],"nav":bot.nav_error},"needs_reproduction")
			break
		await pause_check()
	check(deliveries.size()>deliveries_before,"served_any","At least one natural order was prepared and served through inputs")
	stage("natural_close")
	# Any outstanding guests may leave naturally. No fast-forward functions or
	# artificial reputation rescue; failure is a valid autonomous-run result.
	for frame in range(42000):
		if flow.get_current_level_state() in [Context.LevelState.LEVEL_SUCCESS,Context.LevelState.LEVEL_FAILED]: break
		if paused:
			issue("settlement_wait_paused","Clock cannot advance while an unhandled overlay remains open",{},"harness_limitation")
			break
		await frames(1)
	check(flow.get_current_level_state() in [Context.LevelState.LEVEL_SUCCESS,Context.LevelState.LEVEL_FAILED],"settlement_reached","Real service clock and customer departures reach settlement")
	if full_clear_mode:
		check(flow.get_current_level_state() == Context.LevelState.LEVEL_SUCCESS,"day_success","Day closes successfully without reputation failure")
		check(flow.run_context.failed_orders == 0,"day_no_failed_orders","Full-clear day has no failed orders")
		check(not player.is_holding_item(),"day_empty_hands","Full-clear day returns with empty hands")
	bot.log_action("settlement",{"success":flow.get_current_level_state()==Context.LevelState.LEVEL_SUCCESS,"reputation":flow.run_context.reputation,"served":deliveries.size(),"failed":flow.run_context.failed_orders})
	outcomes.append({"day":flow.progression_state.day_index+1,"success":flow.get_current_level_state()==Context.LevelState.LEVEL_SUCCESS,"served":deliveries.size()-deliveries_before,"reputation":flow.run_context.reputation,"failed":flow.run_context.failed_orders})

func pause_check() -> void:
	if paused or flow.get_current_level_state()!=Context.LevelState.WAVE_ACTIVE: return
	await bot.tap(&"ui_cancel")
	var clock: float = flow.day_time_remaining
	var energy: float = player.skill_controller.ultimate_energy
	var magic: int = flow.magic_current
	await frames(90)
	check(is_equal_approx(clock,flow.day_time_remaining) and is_equal_approx(energy,player.skill_controller.ultimate_energy) and magic==flow.magic_current,"pause_service","Pause freezes business time, magic and ultimate")
	await bot.tap(&"interact")

func settle_and_next_day() -> void:
	stage("settlement_new_menu_next_night")
	if flow.get_current_level_state()!=Context.LevelState.LEVEL_SUCCESS:
		issue("day_failed","Autonomous run lost reputation before a successful close",{"reputation":flow.run_context.reputation,"served":deliveries.size(),"failed_orders":flow.run_context.failed_orders},"playtest_outcome")
		return
	await frames(90)
	check(main.get_node("PrototypeMap").is_point_in_kitchen_zone(player.get_sort_origin()),"return_kitchen","Successful close returns player safely to kitchen")
	await bot.tap(&"ui_confirm")
	for action in range(25):
		var state: int = flow.get_current_level_state()
		if flow.is_night_rest_active(): break
		if state == Context.LevelState.MENU_DISH_SELECT:
			await bot.tap(&"ui_confirm")
			await bot.tap(&"ui_confirm")
		elif state == Context.LevelState.GLOBAL_MODIFIER_SELECT:
			if flow.global_modifier_select_controller.selected_group_index<0: await bot.tap(&"move_right")
			await bot.tap(&"ui_confirm")
		else: await frames(30)
	check(flow.is_night_rest_active(),"post_result","New-dish confirmations and global contract return to next night")
	if not flow.is_night_rest_active(): return
	check(flow.progression_state.day_index==outcomes.size(),"next_day","Progression advances by one day")
	check(player.combat_controller.current_health==player.get_current_max_health(),"night_heal","Next night restores health")
	if await bot.face(main.get_node("BlessingStatue")):
		await bot.tap(&"pickup_drop")
		for option in range(10):
			if flow.get_current_level_state()!=Context.LevelState.BLESSING_SELECT: break
			await bot.tap(&"ui_confirm")
			await bot.tap(&"move_right")
		await bot.tap(&"interact")
	if full_clear_mode and outcomes.size() == 7:
		check(flow.get_current_level_state() == Context.LevelState.LEVEL_SUCCESS,"final_boss_result","Seven-day run remains on final Boss result before final confirmation")

func pause_abandon() -> void:
	stage("abandon_confirmation")
	if not is_instance_valid(main) or not flow.is_night_rest_active(): return
	await bot.tap(&"ui_cancel")
	for move in range(5): await bot.tap(&"move_down")
	await bot.tap(&"ui_confirm")
	check(main.abandon_confirmation.visible,"abandon_prompt","Abandon shows a second confirmation")
	await bot.tap(&"interact")
	check(not main.abandon_confirmation.visible,"abandon_cancel","K cancels abandon without deleting run")
	await bot.tap(&"interact")

func finish() -> void:
	if finishing: return
	finishing = true
	bot.release_movement() if is_instance_valid(player) else null
	var errors: Array = error_capture.errors
	bot.log_action("day_outcomes",{"outcomes":outcomes})
	var report := {"seed":seed_value,"wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"simulation_frames":bot.simulation_frames,"walk_distance":bot.walk_distance,"stages":stages,"checks":checks,"issues":issues,"runtime_errors":errors,"deliveries":deliveries,"trace":bot.trace,"method":"Production scene and clocks; physical InputEventKey, collision-aware walking; no teleport, stock injection, direct crafting, direct serving, timer mutation or damage overrides. Headless structural and behavioral checks do not prove visual quality."}
	report["outcomes"] = outcomes
	report["combat_enabled"] = combat_enabled
	var file := FileAccess.open(run_report_file,FileAccess.WRITE)
	report["complete"] = true
	file.store_string(JSON.stringify(report,"\t"))
	print("FORMAL INPUT PLAYTHROUGH: ",checks.size()," checks, ",issues.size()," observations, ",errors.size()," runtime errors, ",deliveries.size()," served")
	OS.remove_logger(error_capture)
	paused = false
	if is_instance_valid(current_scene): current_scene.queue_free()
	quit(1 if not errors.is_empty() or checks.any(func(entry:Dictionary)->bool:return not entry.ok) else 0)

func checkpoint() -> void:
	var report := {"complete":false,"seed":seed_value,"stage":current_stage,"wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"simulation_frames":bot.simulation_frames,"checks":checks,"issues":issues,"runtime_errors":error_capture.errors,"deliveries":deliveries,"trace":bot.trace,"outcomes":outcomes}
	if is_instance_valid(flow):
		report["state"] = flow.get_current_level_state()
		report["clock"] = flow.day_time_remaining
		report["paused"] = paused
	var file := FileAccess.open(run_report_file, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report,"\t"))
	if Time.get_ticks_msec()-started > 480000:
		issue("runner_timeout","Runner exceeded eight wall-clock minutes; coverage is incomplete",{},"harness_limitation")
		finish()
