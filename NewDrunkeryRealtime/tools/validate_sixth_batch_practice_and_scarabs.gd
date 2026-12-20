extends SceneTree

const Context = preload("res://Scripts/Core/LevelContext.gd")
const Small = preload("res://Scripts/Player/SmallSkillDefs.gd")
const Big = preload("res://Scripts/Player/BigSkillDefs.gd")
const Energy = preload("res://Scripts/Player/UltimateEnergyRules.gd")
const Boost = preload("res://Scripts/Player/UltimateFacilityBoost.gd")
const ControlEffect = preload("res://Scripts/Facilities/FacilityControlEffect.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Scarab = preload("res://Scripts/Enemies/ScarabEnemy.gd")
var main: Node
var player: CharacterBody2D
var flow: Node
var skill: RefCounted
var checks := 0
var failures: Array[String] = []
var defeated_count := 0
var recovered: Array = []

func _initialize() -> void: call_deferred("run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok: failures.append(text); push_error(text)
func stop_ticks(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)
func settle(count := 3) -> void:
	for frame in range(count): await process_frame; await physics_frame
func tap(action: StringName) -> void:
	player.input_gate.blocked_actions.clear()
	player.window_input_focused = true
	player.set_process(true)
	Input.action_press(action)
	await settle(2)
	Input.action_release(action)
	await settle(2)
	player.set_process(false)
func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await settle(4)
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	var out := "res://../_artifact_work/batch6/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.get_texture().get_image().save_png(out + name + ".png")
func face_station() -> void:
	var station: Node2D = main.get_node("CuttingStation")
	player.global_position = station.global_position + Vector2(0, 88) - player.collision_shape.position
	player.aim_direction = Vector2.UP
func new_scarab(at: Vector2) -> Node2D:
	var scarab: Node2D = Scarab.new()
	main.add_child(scarab)
	scarab.global_position = at
	scarab.set_process(false); scarab.set_physics_process(false)
	scarab.defeated.connect(func(_scarab, stolen, _at) -> void: defeated_count += 1; recovered = stolen)
	return scarab
func hit(scarab: Node2D, ratio := 0.0) -> void:
	player.global_position = scarab.global_position - Vector2(100, 0) - player.combat_controller.attack_origin_offset
	player.aim_direction = Vector2.RIGHT
	player.combat_controller.attack_cooldown_remaining = 0
	check(player.combat_controller.try_attack(Vector2.RIGHT, Callable(player, "_can_damage_target_across_zones"), ratio), "Real attack starts")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	await settle(6)
	paused = false; stop_ticks(main)
	player = main.get_node("Player")
	flow = main.get_node("LevelFlowController")
	skill = player.skill_controller
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow._set_overlay_visible(false)
	flow.run_context.state = Context.LevelState.NIGHT_REST
	flow.magic_current = 0
	skill.ultimate_energy = 137
	face_station()
	player.combat_controller.downed_remaining = 1
	check(not skill.try_activate_small() and not skill.try_activate_big(), "Downed players cannot use nighttime trial")
	player.combat_controller.downed_remaining = 0
	for definition: Dictionary in Small.get_options():
		player.set_small_skill_variant(definition.id)
		check(skill.try_activate_small(), "Night zero-mana activation: " + String(definition.id))
		check(skill.try_activate_small() and skill.small.cooldown_remaining == 0, "Night can immediately repeat: " + String(definition.id))
		check(skill.ultimate_energy == 137, "Night small cast preserves stored daytime energy")
		flow._update_magic(.3)
		check(flow.magic_current == flow.magic_max, "Night supply replenishes real small-skill expenditure")
		check(player.get_small_skill_display_cost() == int(definition.cost) and skill.get_small_skill_progress() == 1, "Night small HUD reports actual cost and ready state")
		skill.tick(.5)
		check(skill.small.buff_remaining < skill.small.buff_duration or definition.id == Small.FIELD, "Night buff duration ticks normally")
		if definition.id == Small.FIELD:
			var field: Node = skill.small.field
			var time: float = field.remaining
			field._process(.5)
			check(field.remaining < time, "Night field lifetime progresses")
		player.reset_temporary_state()
		await settle()
	player.set_small_skill_variant(Small.FIELD)
	player.global_position = Vector2(2304, 128)
	flow.magic_current = 0
	check(not skill.try_activate_small() and flow.magic_current == 0, "Kitchen-only field keeps its region restriction at night")
	face_station()
	flow.magic_current = 0
	for definition: Dictionary in Big.get_options():
		face_station()
		player.set_big_skill_variant(definition.id)
		skill.ultimate_energy = 137
		check(skill.try_activate_big(), "Night ultimate ignores empty charge requirement: " + String(definition.id))
		check(skill.try_activate_big(), "Night ultimate refreshes while active: " + String(definition.id))
		check(skill.ultimate_energy == 137 and flow.magic_current == 0, "Night ultimate preserves stored daytime energy and magic")
		if definition.id == Big.INSTANT:
			skill.big.charges = 0
			check(skill.try_activate_big() and skill.big.charges == int(definition.instant_work_charges), "Night instant-work recast replenishes charges")
		if definition.id in [Big.AURA, Big.SIGNATURE]:
			check(not skill.big.boosted_facilities.is_empty(), "Night facility-target ultimate has real effect")
			for station_effect: Node in skill.big.boosted_facilities:
				var live_count := 0
				for effect: Node in station_effect.get_parent().get_children():
					if effect.is_in_group("ultimate_facility_boosts") and not effect.is_queued_for_deletion(): live_count += 1
				check(live_count == 1, "Recasting does not stack station boosts")
		var remaining: float = skill.big.remaining
		skill.tick(.5)
		check(skill.big.remaining < remaining and skill.ultimate_energy == 137, "Night ultimate expires normally without passively filling actual energy")
		player.reset_temporary_state(); await settle()
	# Aimed skills retain target requirements, and failed recasts keep old effects.
	player.set_big_skill_variant(Big.SIGNATURE)
	face_station()
	check(skill.try_activate_big(), "Signature has valid station")
	player.global_position = Vector2(2304,1664); player.aim_direction = Vector2.DOWN
	check(not skill.try_activate_big() and skill.big.remaining > 0 and not skill.big.boosted_facilities.is_empty(), "Missing signature target neither casts nor erases prior valid buff")
	player.reset_temporary_state()
	face_station()
	skill.ultimate_energy = 0
	check(skill.try_activate_big() and skill.ultimate_energy == 0, "Completely empty ultimate gauge also supports night trial")
	player.reset_temporary_state()
	player.set_big_skill_variant(Big.INSTANT)
	check(skill.try_activate_big(), "Night instant-work trial starts without charge")
	var cutter: Node = main.get_node("CuttingStation")
	cutter.reset_state()
	player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	check(cutter.receive_item_from_player(player) and cutter.interact_with_player(player), "Night trial can operate an actual cooking station")
	check(cutter.item_process_state == Items.PROCESS_STATE_CUT and not cutter.processing_active and skill.big.charges == 5, "Night instant-work really cuts food and spends its effect charge")
	check(skill.ultimate_energy == 0, "Night cooking cannot inflate stored ultimate energy")
	cutter.reset_state()
	player.reset_temporary_state()
	# Changing variant after drawing a trail must not leave an older night
	# trial field alive when the next day starts.
	player.set_small_skill_variant(Small.TRAIL)
	check(skill.try_activate_small(), "Night trail trial activates")
	var old_trail: Node = skill.small.field
	old_trail.add_motion(player.global_position, player.global_position + Vector2(160,0))
	skill.small._end_buff()
	check(old_trail.active, "Ending night trail makes its real path active")
	player.set_small_skill_variant(Small.BASE)
	skill.finish_night_practice()
	check(old_trail.is_queued_for_deletion() and old_trail.remaining == 0, "Leaving practice clears even older trail after changing variant")
	await settle()
	player.set_small_skill_variant(Small.BASE)
	player.set_big_skill_variant(Big.BASE)
	flow.magic_current = 0
	skill.ultimate_energy = 137
	await tap(&"skill_small"); await tap(&"skill_big")
	check(skill.small.buff_remaining > 0 and skill.big.remaining > 0 and skill.ultimate_energy == 137, "Real U/I inputs activate both skills with night supply")
	var hud: Node = main.get_node("RunStatusHud")
	hud.set_status_visible(true)
	hud.update_run_status(flow.run_context, flow.progression_state, player, flow.magic_current, flow.magic_max)
	hud.sync_skill_states(player)
	check(hud.skill_bar_root.visible and hud.skill_slot_small.cooldown_label.text != "∞" and hud.skill_slot_big.cooldown_label.text != "∞" and hud.skill_slot_small.magic_cost == player.get_small_skill_display_cost(), "Night HUD keeps actual cost and normal skill states")
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position = Vector2(2304,1152); camera.zoom = Vector2.ONE * .7; camera.reset_smoothing(); camera.force_update_scroll()
	await capture("night_practice")
	paused = true
	var small_time: float = skill.small.buff_remaining
	var big_time: float = skill.big.remaining
	check(not skill.try_activate_small() and not skill.try_activate_big(), "Pause prevents even free nighttime casts")
	skill.tick(30)
	check(skill.small.buff_remaining == small_time and skill.big.remaining == big_time and skill.ultimate_energy == 137, "Pause freezes nighttime buffs and stored energy")
	paused = false
	for state in [Context.LevelState.NIGHT_SHOP, Context.LevelState.MENU_DISH_SELECT, Context.LevelState.NIGHT_EVENT, Context.LevelState.LEVEL_SUCCESS, Context.LevelState.LEVEL_FAILED]:
		flow.run_context.state = state
		check(not skill.try_activate_small() and not skill.try_activate_big(), "Menus and results never allow skill activation: " + str(state))
		skill.tick(10)
		check(skill.big.remaining == big_time and skill.small.buff_remaining == small_time, "Menu state does not erase or advance night trial effects")
	flow.run_context.state = Context.LevelState.NIGHT_REST
	player.reset_temporary_state()
	player.set_small_skill_variant(Small.FIELD)
	face_station(); check(skill.try_activate_small(), "Prepare night field for dawn cleanup")
	player.set_big_skill_variant(Big.AURA)
	check(skill.try_activate_big(), "Prepare night station boosts for dawn cleanup")
	var template: Node = load("res://Scenes/Main/main.tscn").instantiate()
	var teammate: Node = template.get_node("Player")
	template.remove_child(teammate); template.free()
	teammate.name = "NightPracticeTeammate"
	main.add_child(teammate)
	stop_ticks(teammate)
	teammate.global_position = player.global_position + Vector2(400,0)
	teammate.skill_controller.ultimate_energy = 43
	check(teammate.skill_controller.try_activate_small() and teammate.skill_controller.try_activate_big(), "A second player can freely test both skills too")
	skill.ultimate_energy = 137
	flow._enter_prepare_phase()
	stop_ticks(main)
	check(not skill.night_practice_used and skill.small.buff_remaining == 0 and skill.big.remaining == 0, "Actual business start removes night personal buffs")
	check(get_nodes_in_group("small_skill_fields").all(func(node) -> bool: return node.is_queued_for_deletion()) and get_nodes_in_group("ultimate_facility_boosts").all(func(node) -> bool: return node.is_queued_for_deletion()), "Actual business start clears night fields and facility boosts")
	check(skill.ultimate_energy == 0, "Starting business clears the prior day personal ultimate energy")
	check(teammate.skill_controller.small.buff_remaining == 0 and teammate.skill_controller.big.remaining == 0 and teammate.skill_controller.ultimate_energy == 0, "Starting business also clears the teammate ultimate gauge")
	teammate.free()
	flow.magic_current = 0
	check(not skill.try_activate_small() and not skill.try_activate_big(), "Daytime restores mana and energy requirements")
	flow.magic_current = flow.magic_max
	check(skill.try_activate_small() and flow.magic_current == flow.magic_max - int(skill.small.definition.cost), "Daytime small skill charges original magic cost")
	check(not skill.try_activate_small(), "Daytime small skill cooldown remains enforced")
	skill.ultimate_energy = Energy.CAPACITY
	check(skill.try_activate_big() and skill.ultimate_energy == 0 and not skill.try_activate_big(), "Daytime ultimate consumes charge and cannot overlap")
	hud.sync_skill_states(player)
	check(hud.skill_slot_small.cooldown_label.text != "∞" and hud.skill_slot_big.cooldown_label.text != "∞" and hud.skill_slot_small.magic_cost > 0, "Daytime HUD restores normal cooldown and cost")
	player.reset_temporary_state(); await settle()
	# Combat uses the real player geometry/attack path for three-hit health.
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	var positions := [Vector2(2304,1664), Vector2(2624,1664), Vector2(2944,1664)]
	for index in range(3):
		var scarab := new_scarab(positions[index])
		scarab.light_hits = index
		scarab._update_health_bar()
		check(scarab.health_bar.remaining == 3-index and scarab.health_bar.visible, "Scarab shows %d remaining segments" % (3-index))
	await capture("scarab_health_stages")
	for node: Node in get_nodes_in_group("scarab_enemies"): node.free()
	var scarab := new_scarab(positions[1])
	scarab.add_stolen_item(Items.VEG_LEAF_ID)
	var defeats_before := defeated_count
	for count in range(1,4):
		hit(scarab)
		check(scarab.get_remaining_health_hits() == 3-count and scarab.health_bar.remaining == 3-count, "Player light hit removes one health segment")
		check(scarab.is_dead == (count == 3), "Scarab lives until third light hit")
	check(defeated_count == defeats_before + 1 and recovered == [Items.VEG_LEAF_ID] and not scarab.health_bar.visible, "Death hides bar and returns stolen loot once")
	scarab.receive_hit(100); scarab.receive_charged_hit(100)
	check(defeated_count == defeats_before + 1, "Further hits cannot duplicate death or loot")
	await settle()
	for state in range(4):
		scarab = new_scarab(positions[1])
		scarab.state = state
		hit(scarab)
		check(not scarab.is_dead and scarab.get_remaining_health_hits() == 2, "Light hit remains effective in scarab state " + str(state))
		hit(scarab, 1.0)
		check(scarab.is_dead and scarab.get_remaining_health_hits() == 0 and not scarab.health_bar.visible, "Real heavy attack clears three segments in scarab state " + str(state))
		await settle()
	scarab = new_scarab(positions[1])
	ControlEffect.attach(scarab, 0, 10, 1, 0, false, 2)
	hit(scarab)
	check(scarab.get_remaining_health_hits() == 1 and scarab.health_bar.remaining == 1, "Existing magic-net vulnerability still removes two segments")
	scarab.free()
	# Stolen-food and escape timers have their own higher row, so neither can
	# be mistaken for the three discrete health blocks below it.
	scarab = new_scarab(positions[0])
	scarab.state = scarab.State.STEALING
	scarab.action_duration = 2; scarab.action_remaining = 1
	scarab.receive_hit(10)
	var escaping := new_scarab(positions[1])
	escaping.state = escaping.State.ESCAPING
	escaping.escape_remaining = 3
	check(scarab.health_bar.get_rect().end.y < -40 and scarab.health_bar.position.y > -68, "Health blocks clear sprite and theft/escape progress bars")
	await capture("scarab_casts")
	scarab.free(); escaping.free()
	# The production controller builds its actors directly; verify the exact
	# runtime spawn path also attaches the health display.
	var controller: Node = main.get_node("ScarabMechanismController")
	controller._resolve_scene_refs()
	check(controller._spawn_scarab(), "Production controller spawns scarab")
	for actor: Node in get_nodes_in_group("scarab_enemies"):
		check(actor.health_bar != null and actor.health_bar.visible and actor.health_bar.remaining == 3, "Production-spawned scarab starts with three visible blocks")
		# A visually close view confirms the actual actor's bar at gameplay scale.
		camera.position = actor.global_position
		camera.zoom = Vector2.ONE * 1.3
		camera.reset_smoothing(); camera.force_update_scroll()
	await capture("scarab_runtime_closeup")
	controller.stop_business()
	main.free(); await settle()
	print("SIXTH BATCH PRACTICE AND SCARABS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
