extends "res://tools/validate_conveyor_serving.gd"

const Dice = preload("res://Scripts/Player/LuckyDiceDefs.gd")
var roll_count := 0

func seed_for(face: int) -> int:
	var rng := RandomNumberGenerator.new()
	for value in range(1000):
		rng.seed = value
		if rng.randi_range(1, 6) == face: return value
	return -1

func screenshot(file: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await settle()
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("res://outputs/lucky_dice")
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join(file))

func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	title._show_prepare()
	await settle()
	var card: Control = title.prepare_root.find_child("LuckyDicePassive", true, false)
	check(card != null and card.find_child("DiceEffect6", true, false) != null, "Selection shows passive and all six results")
	check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(card.get_global_rect()), "Passive fits character selection viewport")
	var start_button: Control = title.prepare_start_button
	check(start_button.get_global_rect().end.y <= root.get_visible_rect().size.y, "Selection start button remains onscreen: %s / %s" % [start_button.get_global_rect(), root.get_visible_rect()])
	await screenshot("character_selection.png")
	title.free()
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	manager = main.get_node("OrderManager")
	player = main.get_node("Player")
	flow.progression_state.day_index = 0
	flow._refresh_order_groups_for_current_day()
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	clear()
	player.lucky_dice.rolled.connect(func(_face: int) -> void: roll_count += 1)
	var base_speed: float = player.get_current_move_speed()
	for face in range(1, 7):
		player.lucky_dice.reset()
		player.lucky_dice_hud.clear()
		flow.magic_current = 0
		player.skill_controller.ultimate_energy = 0
		player.lucky_dice.rng.seed = seed_for(face)
		var gold_before: int = flow.progression_state.gold
		var xp_before: int = flow.progression_state.xp
		flow._apply_served_dish_rewards({"gold_reward": 100, "xp_reward": 0, "customer_completed": true})
		check(player.lucky_dice.last_face == face, "Fair RNG can produce face %d" % face)
		check(flow.magic_current == (2 if face in [2, 6] else 0), "Face %d magic is exact, six never doubles" % face)
		check(is_equal_approx(player.skill_controller.ultimate_energy, 16 if face in [4, 6] else 0), "Face %d energy uses four percent of capacity 400" % face)
		check(flow.progression_state.gold - gold_before == (105 if face in [5, 6] else 100), "Face %d modifies this payment before team gold settlement" % face)
		check(flow.progression_state.xp == xp_before, "Face %d leaves XP unchanged" % face)
		check(is_equal_approx(player.get_current_move_speed(), base_speed * (1.09 if face in [3, 6] else 1)), "Face %d movement is exact" % face)
	check(roll_count == 6, "One roll per accepted payment")
	player.lucky_dice.rng.seed = seed_for(3)
	player.lucky_dice.tick(2)
	flow._apply_served_dish_rewards({"gold_reward": 100, "customer_completed": true})
	check(is_equal_approx(player.get_current_move_speed(), base_speed * 1.09) and player.lucky_dice.move_remaining == 3, "Speed refreshes for three seconds without stacking")
	player.lucky_dice.tick(3.01)
	check(is_equal_approx(player.get_current_move_speed(), base_speed), "Speed expires to baseline")
	player.lucky_dice.rng.seed = seed_for(6)
	flow.magic_current = flow.magic_max
	player.skill_controller.ultimate_energy = 399
	flow._apply_served_dish_rewards({"gold_reward": 100, "customer_completed": true})
	check(flow.magic_current == flow.magic_max and player.skill_controller.ultimate_energy == 400, "Magic and energy cannot overflow")
	player.lucky_dice_hud._process(.63)
	check(player.lucky_dice_hud.die.face == 6 and player.lucky_dice_hud.outcomes.get_child_count() == 4, "Roll finishes under one second and displays four effects for six")
	var before := roll_count
	paused = true
	flow._apply_served_dish_rewards({"gold_reward": 100})
	check(roll_count == before, "Pause cannot trigger passive")
	paused = false
	player.set_meta("selected_character_id", &"another_character")
	flow._apply_served_dish_rewards({"gold_reward": 100})
	check(roll_count == before, "Other characters do not inherit Chi Baobao passive")
	player.set_meta("selected_character_id", &"chi_baobao")
	flow._apply_served_dish_rewards({"gold_reward": 100, "serving_player_id": 0})
	check(roll_count == before, "Anonymous automated cargo cannot inherit primary player's passive")
	# Real table acceptance: failed delivery, manual service, dessert and auto
	# service all go through their actual production callbacks.
	clear()
	var counter: Node = main.get_node("TestServingCounter3")
	counter.show()
	counter.focused_slot_index = 0
	order(3)
	manager.take_order_at_slot(3)
	player.pick_up_item(Items.VEG_LEAF_ID, Items.get_item_texture(Items.VEG_LEAF_ID))
	check(not counter.receive_item_from_player(player) and roll_count == before, "Rejected ingredient never rolls")
	player.clear_held_item()
	var active: Dictionary = manager.get_active_orders()[0]
	player.lucky_dice.rng.seed = seed_for(5)
	player.pick_up_item(Items.DISH_CRISP_PLATE_ID, Items.get_item_texture(Items.DISH_CRISP_PLATE_ID), Items.PROCESS_STATE_NONE, Items.get_recipe_signature(active.recipe_items), {"uses_plate": true})
	check(counter.receive_item_from_player(player) and roll_count == before + 1, "Accepted manual dish rolls exactly once")
	clear()
	order(3)
	manager.take_order_at_slot(3)
	player.lucky_dice.rng.seed = seed_for(6)
	var dessert := Items.DISH_QINGMEI_SWEET_BOWL_ID
	player.pick_up_item(dessert, Items.get_item_texture(dessert), Items.PROCESS_STATE_NONE, Items.get_recipe_signature(Items.get_recipe_for_dish(dessert)), {"uses_plate": true})
	check(counter.receive_item_from_player(player) and roll_count == before + 1, "Optional dessert does not complete a regular customer")
	clear()
	order(3)
	manager.take_order_at_slot(3)
	active = manager.get_active_orders()[0]
	var cargo := dish(counter.position, Items.DISH_CRISP_PLATE_ID, Items.get_recipe_signature(active.recipe_items))
	check(counter.receive_conveyor_item(cargo, counter.get_conveyor_input_rect_global().get_center()) and roll_count == before + 1, "Anonymous test cargo does not attribute a dice roll")
	clear()
	order(3)
	manager.take_order_at_slot(3)
	active = manager.get_active_orders()[0]
	cargo = dish(counter.position, Items.DISH_CRISP_PLATE_ID, Items.get_recipe_signature(active.recipe_items))
	cargo.item_payload["serving_player_id"] = 0
	check(counter.receive_conveyor_item(cargo, counter.get_conveyor_input_rect_global().get_center()) and roll_count == before + 1, "Anonymous automatic serving pays team but does not roll")
	clear()
	var count_before := roll_count
	var boss_counter: Node = main.get_node("TestServingCounter")
	manager.add_orders(Groups.get_boss_special_orders(&"scarab"))
	manager.take_order_at_slot(1)
	for course in range(3):
		active = manager.get_active_order_for_slot(1)
		cargo = dish(boss_counter.position, active.dish_item_id, Items.get_recipe_signature(active.recipe_items), not Items.is_drink(active.dish_item_id))
		var expected_rolls := count_before + (1 if course == 2 else 0)
		check(boss_counter.receive_conveyor_item(cargo, boss_counter.position + Vector2(62, 0)) and roll_count == expected_rolls, "BOSS rolls once after the complete order: %d" % course)
	clear()
	# Duplicate the actual player scene, allowing each _ready to install a
	# fresh passive and independent RNG rather than faking a second player.
	var second: Node = player.duplicate()
	main.add_child(second)
	stop(second)
	second.position = Vector2(2800, 1450)
	second.set_meta("selected_character_id", &"chi_baobao")
	fixture_nodes.append(second)
	order(3)
	manager.take_order_at_slot(3)
	active = manager.get_active_orders()[0]
	cargo = dish(counter.position, active.dish_item_id, Items.get_recipe_signature(active.recipe_items))
	cargo.item_payload["serving_player_id"] = second.get_instance_id()
	second.lucky_dice.rng.seed = seed_for(3)
	player.lucky_dice.reset()
	count_before = roll_count
	check(counter.receive_conveyor_item(cargo, counter.get_conveyor_input_rect_global().get_center()), "Second player's automatic delivery accepted")
	check(roll_count == count_before and second.lucky_dice.move_remaining == 3 and player.lucky_dice.move_remaining == 0, "Only attributed player receives roll and personal movement buff")
	clear()
	count_before = roll_count
	var water_order: Dictionary = order(3)
	manager.take_order_at_slot(3)
	player.pick_up_item(&"ice_water", Items.get_item_texture(&"ice_water"))
	check(counter.receive_item_from_player(player) and roll_count == count_before, "Serving ice water never rolls the dish passive")
	player.clear_held_item()
	manager.complete_current_order(3, true, String(water_order.order_id), {"quality_mismatch": true, "serving_player_id": player.get_instance_id()})
	check(roll_count == count_before + 1, "Accepted maturity mismatch still rolls")
	clear()
	count_before = roll_count
	var elite: Array[Dictionary] = []
	for course in range(2):
		var entry := Groups._order("dice_elite_%d" % course, 3, Items.DISH_CRISP_PLATE_ID, 200)
		entry["elite_customer"] = true
		entry["customer_order_index"] = course
		entry["customer_order_total"] = 2
		elite.append(entry)
	manager.add_orders(elite)
	manager.take_order_at_slot(3)
	for course in range(2):
		active = manager.get_active_order_for_slot(3)
		cargo = dish(counter.position, active.dish_item_id, Items.get_recipe_signature(active.recipe_items))
		var expected_elite_rolls := count_before + (1 if course == 1 else 0)
		check(counter.receive_conveyor_item(cargo, counter.get_conveyor_input_rect_global().get_center()) and roll_count == expected_elite_rolls, "Elite customer rolls once after the complete order: %d" % course)
	player.lucky_dice_hud.clear()
	player.lucky_dice_hud.show_roll(6)
	player.lucky_dice_hud._process(.63)
	flow.overlay_controller.set_transition_visible(false)
	flow.overlay_controller.set_overlay_visible(false)
	flow.overlay_controller.hide_toast()
	main.get_node("Camera2D").position = player.position
	await screenshot("dice_six.png")
	player.reset_temporary_state()
	check(player.lucky_dice.move_remaining == 0 and not player.lucky_dice_hud.panel.visible and player.lucky_dice_hud.pending.is_empty(), "Day reset clears speed and stale animations")
	main.queue_free()
	await process_frame
	print("LUCKY DICE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
