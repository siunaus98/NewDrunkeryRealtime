extends "res://tools/validate_formal_input_playthrough.gd"

## Seven-day end-to-end acceptance run. Only test code changes: all gameplay
## mutations are physical key inputs. Observations may read the scene state.
const CampaignBot = preload("res://tools/playtest/CampaignPlayBot.gd")
var campaign_days: Array[Dictionary] = []
var boss_kills: Array[Dictionary] = []
var campaign_victory := false
var running_day := 1
var task := "boot"
var full_timeout := 1800
var campaign_speed: float = 1.0

func run() -> void:
	started = Time.get_ticks_msec()
	error_capture = ErrorCapture.new()
	OS.add_logger(error_capture)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value = arg.trim_prefix("--seed=").to_int()
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
		if arg.begins_with("--timeout="): full_timeout = arg.trim_prefix("--timeout=").to_int()
		if arg.begins_with("--speed="): campaign_speed = clampf(arg.trim_prefix("--speed=").to_float(), 1.0, 8.0)
	seed(seed_value)
	Engine.time_scale = campaign_speed
	# Match --fixed-fps to 60 * speed. Each observed frame stays 1/60 game
	# second; raising time_scale alone changes collisions and input durations.
	Engine.physics_ticks_per_second = roundi(60 * campaign_speed)
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_path))
	run_report_file = report_path + "/campaign.json"
	bot = CampaignBot.new()
	bot.tree = self
	bot.heartbeat = checkpoint
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await frames(8)
	await bot.tap(&"ui_confirm")
	await bot.tap(&"ui_confirm")
	await bot.tap(&"ui_confirm")
	await frames(15)
	main = current_scene
	if not check(main != null and main.has_node("Player"),"formal_entry","Title inputs enter production game"):
		finish()
		return
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	orders = main.get_node("OrderManager")
	storage = main.get_node("StorageManager")
	bot.setup(self, player, main.get_node("PrototypeMap"))
	bot.interrupted = func() -> bool: return terminal()
	orders.order_completed.connect(func(data: Dictionary) -> void:
		deliveries.append({"day":running_day,"order":data.get("order_id",""),"dish":String(data.get("dish_item_id",&"")),"boss":data.get("special_guest",false),"gold":data.get("gold_reward",0),"xp":data.get("xp_reward",0),"slot":data.get("target_slot",0)})
		bot.log_action("served",deliveries.back()))
	flow.battle_manager.boss_defeated.connect(func(kind: StringName) -> void:
		boss_kills.append({"day":running_day,"kind":kind,"frame":bot.simulation_frames})
		bot.log_action("boss_defeated",boss_kills.back()))
	check(not flow.tutorial_mode and flow.progression_state.day_index == 0,"day_one","Production day one without tutorial or test-day entry")
	for day in range(7):
		running_day = day + 1
		stage("day_%d_night" % running_day)
		if not await night_choices(): break
		if not await start_business(): break
		var day_start: int = bot.simulation_frames
		var delivered_before: int = deliveries.size()
		if not await play_day():
			campaign_days.append({"day":running_day,"success":false,"served":deliveries.size()-delivered_before,"reputation":flow.run_context.reputation,"failed":flow.run_context.failed_orders,"task":task})
			break
		var boss_day: bool = bool(flow.run_context.selected_order_group.get("boss_special_guest",false))
		var boss_courses := deliveries.filter(func(d: Dictionary) -> bool: return d.day == running_day and d.boss).size()
		campaign_days.append({"day":running_day,"success":true,"served":deliveries.size()-delivered_before,"reputation":flow.run_context.reputation,"failed":flow.run_context.failed_orders,"boss_courses":boss_courses,"frames":bot.simulation_frames-day_start})
		check(not boss_day or boss_courses == 3,"boss_courses_day_%d" % running_day,"Boss guest receives all three courses through J input")
		print("CAMPAIGN DAY: ",JSON.stringify(campaign_days.back()))
		checkpoint()
		if day == 6:
			await frames(90)
			campaign_victory = bool(flow.run_context.selected_order_group.get("final_boss",false)) and flow.overlay_controller.settlement_panel.title.text == "七日盛宴 · 通关" and campaign_days.size() == 7 and boss_courses == 3
			check(campaign_victory,"campaign_victory","Visible final victory screen after seven successful days")
			if campaign_victory:
				await bot.tap(&"ui_confirm")
				await frames(10)
				check(current_scene != main,"victory_returns_title","Final confirmation returns to title")
			break
		if not await next_night(): break
	finish()

func terminal() -> bool:
	return is_instance_valid(flow) and flow.get_current_level_state() in [Context.LevelState.LEVEL_SUCCESS,Context.LevelState.LEVEL_FAILED]

func task_stage(value: String) -> void:
	task = value
	bot.log_action("task",{"task":task,"day":running_day})
	print("CAMPAIGN TASK: ", task, " stock=", storage.fresh_stock)

func night_choices() -> bool:
	bot.release_all()
	await frames(8)
	bot.graph_dirty = true
	if not flow.is_night_rest_active(): return false
	# Skill upgrades are mandatory after designated days. Do not accidentally
	# open and immediately cancel them as the old runner did.
	for selection in range(20):
		if not flow.progression_state.has_pending_skill_upgrade() and flow.progression_state.get_blessing_points() <= 0: break
		if not await bot.face(main.get_node("BlessingStatue")): return false
		await bot.tap(&"pickup_drop")
		for choice in range(15):
			if flow.get_current_level_state() != Context.LevelState.BLESSING_SELECT: break
			await bot.tap(&"ui_confirm")
			if flow.get_current_level_state() == Context.LevelState.BLESSING_SELECT: await bot.tap(&"move_right")
		if not flow.is_night_rest_active(): return false
		bot.release_all()
		await frames(8)
	return check(not flow.progression_state.has_pending_skill_upgrade(),"skills_ready_%d"%running_day,"Required skill upgrade is selected before opening")

func start_business() -> bool:
	stage("day_%d_open" % running_day)
	if not await bot.face(main.get_node("AssemblyStation")): return false
	for attempt in range(3):
		bot.release_all()
		await frames(5)
		await bot.tap(&"interact")
		if flow.get_current_level_state() == Context.LevelState.MENU_DISH_SELECT: break
		bot.log_action("menu_did_not_open",{"pending_skill":flow.progression_state.has_pending_skill_upgrade(),"gates":player.input_gate.blocked_actions,"storm":player.storm_controller.blocks_actions(),"carrying":player.is_carrying_facility()})
	if not check(flow.get_current_level_state() == Context.LevelState.MENU_DISH_SELECT,"menu_%d"%running_day,"K opens combination station menu"): return false
	await bot.tap(&"primary_attack")
	for transition in range(800):
		var state: int = flow.get_current_level_state()
		if state == Context.LevelState.PREPARE_PHASE: return true
		if state == Context.LevelState.ORDER_GROUP_SELECT:
			if flow.order_group_select_controller.selected_group_index < 0: await bot.tap(&"move_right")
			await bot.tap(&"ui_confirm")
		elif state == Context.LevelState.GLOBAL_MODIFIER_SELECT:
			await bot.tap(&"ui_confirm")
		elif is_instance_valid(flow.day_briefing) and flow.day_briefing.elapsed >= 3:
			await bot.tap(&"pickup_drop")
		else: await frames(1)
	return check(false,"open_timeout_%d"%running_day,"Opening flow did not reach preparation")

func play_day() -> bool:
	stage("day_%d_prepare_service" % running_day)
	# Preparation is real game time. Start with the actual opening stock and
	# avoid speculative combat trips; acquire only when a live order needs it.
	while flow.get_current_level_state() == Context.LevelState.PREPARE_PHASE:
		if flow.prepare_time_remaining <= 30 and not get_nodes_in_group("map_mechanism_bosses").is_empty():
			if not await fight_bosses(): return false
			break
		await frames(1)
	await bot.walk_to(main.get_node("PrototypeMap").get_kitchen_zone_bounds().get_center()+Vector2(0,230))
	while flow.get_current_level_state() == Context.LevelState.PREPARE_PHASE: await frames(1)
	var limit: int = bot.simulation_frames + 60 * 1500
	while not terminal() and bot.simulation_frames < limit:
		if not await handle_modal(): return false
		if player.is_downed():
			bot.release_all()
			await frames(60)
			continue
		if not get_nodes_in_group("map_mechanism_bosses").filter(func(b:Node)->bool:return not b.is_dead).is_empty():
			if not await fight_bosses(): return false
		if player.is_holding_item():
			if player.get_held_item_id() == Items.DIRTY_PLATE_ID:
				if not await wash(): return false
			elif player.get_held_item_id() == Items.PLATE_ID:
				if not await put(main.get_node("AssemblyStation")): return false
			else:
				if not await put(main.get_node("TrashBin")): return false
		await accept_waiting()
		var active: Array = orders.get_active_orders()
		if active.is_empty():
			await frames(30)
			continue
		active.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.get("time_remaining",9999)) < float(b.get("time_remaining",9999)))
		var order: Dictionary = active[0]
		task_stage("cook_"+String(order.dish_item_id))
		if not await cook(order):
			if await retry_held_delivery(order):
				continue
			if terminal(): break
			issue("task_failed_%d_%s"%[running_day,order.order_id],"Autonomous order task failed; not automatically classified as a game bug",{"task":task,"nav":bot.nav_error,"order":order},"harness_or_game_blocker")
			return false
	if not terminal(): return check(false,"day_timeout_%d"%running_day,"Day did not reach settlement within 25 simulated minutes")
	return check(flow.get_current_level_state() == Context.LevelState.LEVEL_SUCCESS,"day_success_%d"%running_day,"Natural clock and guest resolution produce successful settlement")

func handle_modal() -> bool:
	if not paused: return true
	bot.release_all()
	if flow.get_current_level_state() == Context.LevelState.BLESSING_SELECT:
		await bot.tap(&"ui_confirm")
		return true
	if terminal(): return true
	issue("unknown_modal_%d"%running_day,"Unexpected paused overlay",{},"harness_limitation")
	return false

func accept_waiting() -> void:
	var waiting: Array = orders.get_waiting_orders()
	waiting.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.get("order_take_time_remaining",999))<float(b.get("order_take_time_remaining",999)))
	for order: Dictionary in waiting:
		if terminal(): return
		var target: Node = counter(int(order.target_slot))
		if target == null or not await bot.face(target): continue
		# The table owns a held K interaction. Give it a margin over the
		# configured 0.8s action so a frame boundary cannot leave the guest
		# waiting while the bot immediately retries the same table.
		await bot.hold(&"interact",1.2)
		var accepted := false
		if orders.customers.has(order.customer_id):
			accepted = bool(orders.customers[order.customer_id].get("accepted",false))
		bot.log_action("order_attempt",{"slot":order.target_slot,"order":order.order_id,"accepted":accepted,"take_remaining":order.get("order_take_time_remaining",-1)})

func wash() -> bool:
	if terminal(): return true
	task_stage("wash")
	var sink: Node = main.get_node("PlateSink")
	if player.get_held_item_id() == Items.DIRTY_PLATE_ID and not await put(sink): return false
	if not await bot.face(sink): return false
	bot.event(&"pickup_drop",true)
	for tick in range(600):
		if terminal() or sink.dirty_plates == 0: break
		await frames(1)
	bot.event(&"pickup_drop",false)
	await frames(3)
	if terminal(): return true
	if sink.dirty_plates > 0: return false
	if not await take(sink.rack,Items.PLATE_ID): return false
	return await put(main.get_node("AssemblyStation"))

func retry_held_delivery(order: Dictionary) -> bool:
	if not player.is_holding_item() or player.get_held_item_id() != order.dish_item_id:
		return false
	var target: Node = counter(int(order.target_slot))
	for attempt in range(4):
		if target != null and await bot.face(target):
			var before := deliveries.size()
			await bot.tap(&"pickup_drop")
			if deliveries.size() > before:
				if player.get_held_item_id() == Items.DIRTY_PLATE_ID: return await wash()
				return true
		await frames(6)
	return false

func take(target: Node2D, id: StringName = &"") -> bool:
	if not is_instance_valid(target) or terminal(): return false
	if not await bot.face(target): return false
	for attempt in range(2):
		await bot.tap(&"pickup_drop")
		if player.is_holding_item() and (id == &"" or player.get_held_item_id() == id): return true
		await frames(4)
	bot.log_action("take_rejected",{"target":str(target.get_path()),"expected":id,"gates":player.input_gate.blocked_actions})
	return false

func put(target: Node2D) -> bool:
	if not is_instance_valid(target) or terminal(): return false
	if not await bot.face(target): return false
	var before: StringName = player.get_held_item_id()
	var payload: Dictionary = player.get_held_item_payload()
	await bot.tap(&"pickup_drop")
	if not player.is_holding_item() or player.get_held_item_id() != before or player.get_held_item_payload() != payload: return true
	bot.log_action("put_rejected",{"target":str(target.get_path()),"can_receive":target.can_receive_item(player) if target.has_method("can_receive_item") else false,"gates":player.input_gate.blocked_actions})
	return false

func cook(order: Dictionary) -> bool:
	var dish: StringName = order.dish_item_id
	if player.is_holding_item():
		return await retry_held_delivery(order) if player.get_held_item_id() == dish else false
	var assembly: Node = main.get_node("AssemblyStation")
	if Items.is_barrel_drink(dish):
		if not await brew(dish): return false
	else:
		for entry: Dictionary in order.recipe_items:
			for portion in range(maxi(int(entry.get("count",1)),1)):
				if not await process_component(entry) or not await put(assembly): return false
				if player.is_holding_item():
					var parked := false
					for table: Node in get_nodes_in_group("table_facilities"):
						if table.get_script() == preload("res://Scripts/Kitchen/TestTable.gd") and not table.has_item:
							parked = await put(table)
							break
					if not parked: return false
		if not await bot.face(assembly): return false
		await bot.tap(&"interact")
		if assembly.stored_items.is_empty() or assembly.stored_items[0].item_id != dish: return false
		if not await take(assembly,dish): return false
	var target: Node = counter(int(order.target_slot))
	if target == null or not await bot.face(target): return false
	var before := deliveries.size()
	await bot.tap(&"pickup_drop")
	if deliveries.size() <= before: return false
	if player.get_held_item_id() == Items.DIRTY_PLATE_ID: return await wash()
	return true

func process_component(entry: Dictionary) -> bool:
	var id: StringName = entry.item_id
	if not Items.is_barrel_drink(id) and storage.get_stock(id) <= 0:
		if not await acquire(id,2): return false
	return await super.process_component(entry)

func brew(drink: StringName) -> bool:
	var raw: StringName = Items.get_barrel_input_item_id(drink)
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	if (barrel.serving_count == 0 or barrel.current_drink_item_id != drink) and storage.get_stock(raw) <= 0:
		if not await acquire(raw,2): return false
	return await super.brew(drink)

func next_night() -> bool:
	stage("day_%d_settlement_choices"%running_day)
	bot.release_all()
	# Settlement is paused while its entrance animation runs. Let the panel
	# finish, then explicitly create a clean confirm edge (the panel ignores
	# the key that was already held when it appeared).
	for tick in range(180):
		if flow.overlay_controller.is_result_ready(): break
		await frames(1)
	bot.release_all()
	await frames(8)
	bot.log_action("settlement_ready",{"ready":flow.overlay_controller.is_result_ready(),"state":flow.get_current_level_state()})
	await bot.tap(&"ui_confirm",3)
	await frames(12)
	bot.log_action("settlement_after_confirm",{"state":flow.get_current_level_state(),"paused":paused,"ready":flow.overlay_controller.is_result_ready()})
	for step in range(80):
		if flow.is_night_rest_active():
			bot.release_all()
			await frames(8)
			return true
		var state: int = flow.get_current_level_state()
		bot.log_action("night_state",{"step":step,"state":state,"mode":String(flow.global_modifier_select_controller.mode) if is_instance_valid(flow.global_modifier_select_controller) else ""})
		if state == Context.LevelState.MENU_DISH_SELECT:
			# Space stages the highlighted card; a second clean press commits.
			# L refreshes offers, so must never be used as preselection here.
			await bot.tap(&"ui_confirm")
		elif state == Context.LevelState.GLOBAL_MODIFIER_SELECT:
			if flow.global_modifier_select_controller.mode == &"offer" and flow.global_modifier_select_controller.get_active_group_index() < 0:
				await bot.tap(&"move_right")
			if flow.global_modifier_select_controller.mode == &"offer":
				await bot.tap(&"ui_confirm")
				if flow.global_modifier_select_controller.mode == &"offer":
					await bot.tap(&"pickup_drop")
			if flow.global_modifier_select_controller.mode == &"reveal":
				await frames(12)
				await bot.tap(&"ui_confirm")
				if flow.global_modifier_select_controller.mode == &"reveal": await bot.tap(&"pickup_drop")
		elif state == Context.LevelState.BLESSING_SELECT:
			await bot.tap(&"ui_confirm")
		elif state in [Context.LevelState.LEVEL_SUCCESS, Context.LevelState.LEVEL_FAILED]:
			bot.release_all()
			await frames(8)
			await bot.tap(&"ui_confirm",3)
		else: await frames(5)
	return check(false,"night_timeout_%d"%running_day,"Settlement choices did not reach next night")

func gather_low_stock() -> bool:
	var id: StringName = &""
	var min_stock := 999
	for dish: StringName in flow.progression_state.get_menu_dish_ids():
		for entry: Dictionary in Items.get_display_recipe_for_dish(dish):
			var raw: StringName = entry.item_id
			if Items.is_barrel_drink(raw): raw = Items.get_barrel_input_item_id(raw)
			if Items.is_ingredient(raw) and not Items.is_boss_ingredient(raw) and storage.get_stock(raw) < min_stock:
				min_stock = storage.get_stock(raw)
				id = raw
	return id != &"" and await acquire(id,min_stock+4)

func acquire(id: StringName, amount: int) -> bool:
	task_stage("acquire_"+String(id))
	if Items.is_boss_ingredient(id):
		# Boss ingredients are physical carry items, never ordinary box stock.
		return false
	var start_frame: int = bot.simulation_frames
	while storage.get_stock(id)<amount and not terminal() and bot.simulation_frames-start_frame < 60*50:
		if player.is_downed():
			bot.release_all()
			var revive_limit: int = bot.simulation_frames + 900
			while player.is_downed() and not terminal() and bot.simulation_frames < revive_limit:
				await frames(1)
			if player.is_downed():
				issue("revive_timeout_%d" % running_day, "Player did not revive during autonomous resource gathering", {"remaining": player.combat_controller.downed_remaining}, "game_or_harness_blocker")
				return false
			continue
		# ForageRegion bodies are also advertised as focus targets, but they are
		# signs/containers rather than harvestable points. Only concrete points
		# expose the progress API and can complete a real search.
		var points: Array = get_nodes_in_group("forage_points").filter(func(p:Node)->bool:
			return p.has_method("get_interaction_progress_data") and int(p.get("state")) == 0 and id in p.get("forage_item_ids"))
		points.sort_custom(func(a:Node2D,b:Node2D)->bool:return a.global_position.distance_squared_to(player.global_position)<b.global_position.distance_squared_to(player.global_position))
		var gathered := false
		for point: Node in points:
			if not await bot.face(point): continue
			bot.event(&"interact",true)
			for tick in range(400):
				if not is_instance_valid(point) or point.state == 2 or terminal(): break
				await frames(1)
			bot.event(&"interact",false)
			if is_instance_valid(point) and point.state == 2:
				var option: Dictionary = point.active_options[0]
				for candidate: Dictionary in point.active_options:
					if candidate.item_id == id: option = candidate
				await bot.tap(option.action)
				gathered = true
				bot.graph_dirty = true
				break
		if gathered: continue
		# A point may be between spawn ticks. Keep the physical run alive and
		# let the region produce another point instead of walking into a region
		# body and repeatedly retrying an impossible interaction.
		await frames(30)
		if storage.get_stock(id) >= amount: break
		var enemies: Array = get_nodes_in_group("enemies").filter(func(e:Node)->bool:return not bool(e.get("is_dead")) and e.get("drop_item_id") == id)
		if enemies.is_empty(): await frames(30); continue
		enemies.sort_custom(func(a:Node2D,b:Node2D)->bool:return a.global_position.distance_squared_to(player.global_position)<b.global_position.distance_squared_to(player.global_position))
		if not await fight(enemies[0]): return false
		for drop: Node2D in get_nodes_in_group("battle_drops"):
			if drop.get("item_id") == id: await bot.walk_to(drop.global_position)
	return storage.get_stock(id)>=amount

func fight_bosses() -> bool:
	for boss: Node in get_nodes_in_group("map_mechanism_bosses"):
		if not boss.is_dead:
			if not await fight(boss):
				issue("boss_fight_incomplete_%s" % boss.name, "Physical attack loop did not defeat the active Boss within its task budget", {"boss":boss.name,"health":boss.current_health,"position":str(boss.global_position)}, "harness_limitation")
				return false
	return true

func fight(enemy: Node2D) -> bool:
	task_stage("fight_"+String(enemy.name))
	var start: int = bot.simulation_frames
	while is_instance_valid(enemy) and not enemy.is_dead and not terminal() and bot.simulation_frames-start < 60*150:
		if player.is_downed(): await frames(60); continue
		var at: Vector2 = player.get_sort_origin()
		var aim: Vector2 = enemy.global_position-at
		if aim.length() > 150:
			var dest: Vector2 = enemy.global_position - aim.normalized()*100
			if not await bot.walk_to(dest):
				bot.graph_dirty = true
				await frames(15)
		else:
			bot.movement(aim.normalized())
			await frames(1)
			bot.release_movement()
			# Charge and release a real heavy attack. Two-frame taps only deal
			# light damage and make a 24k-health Boss look invulnerable.
			await bot.hold(&"primary_attack",1.05)
			await frames(4)
			await frames(18)
	return not is_instance_valid(enemy) or enemy.is_dead

func checkpoint() -> void:
	if finishing: return
	write_report(false)
	if Time.get_ticks_msec()-started > full_timeout*1000:
		issue("campaign_timeout","Campaign runner exceeded wall-clock timeout",{"task":task},"harness_limitation")
		finish()

func write_report(done: bool) -> void:
	var data := {"runner_finished":done,"victory":campaign_victory,"seed":seed_value,"day":running_day,"task":task,"wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"simulation_frames":bot.simulation_frames,"walk_distance":bot.walk_distance,"days":campaign_days,"boss_kills":boss_kills,"checks":checks,"issues":issues,"runtime_errors":error_capture.errors,"deliveries":deliveries,"trace":bot.trace,"speed":campaign_speed,"method":"Normal title entry; fixed 60Hz; physical key inputs, scene observations; no resource injection, teleport, direct damage/crafting/serving, clock edits or day skipping."}
	if is_instance_valid(player): data["position"]=str(player.global_position); data["held"]=player.get_held_item_id()
	if is_instance_valid(flow): data["state"]=flow.get_current_level_state(); data["remaining"]=flow.day_time_remaining; data["prepare_remaining"]=flow.prepare_time_remaining; data["paused"]=paused
	if is_instance_valid(storage): data["stock"]=storage.fresh_stock
	var file := FileAccess.open(run_report_file,FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(data,"\t"))

func finish() -> void:
	if finishing: return
	finishing = true
	bot.release_all()
	write_report(true)
	print("CAMPAIGN FINISHED: victory=",campaign_victory," days=",campaign_days.size()," deliveries=",deliveries.size()," errors=",error_capture.errors.size())
	OS.remove_logger(error_capture)
	paused = false
	if is_instance_valid(current_scene): current_scene.queue_free()
	quit(0 if campaign_victory and error_capture.errors.is_empty() and not checks.any(func(c:Dictionary)->bool:return not c.ok) else 1)





