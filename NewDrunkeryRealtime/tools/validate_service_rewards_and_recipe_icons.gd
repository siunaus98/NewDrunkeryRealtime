extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Recipe = preload("res://Scripts/UI/RecipePresentation.gd")
const Rewards = preload("res://Scripts/UI/ServiceRewardFlyout.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		_stop(child)

func _capture(file_name: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args():
		return
	for frame in range(4):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../_artifact_work/service_ui_20261127/" + file_name + ".png")

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	AudioServer.set_bus_mute(0, true)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	_stop(main)
	paused = false
	var flow: Node = main.get_node("LevelFlowController")
	flow.overlay_controller.set_transition_visible(false)
	flow._set_overlay_visible(false)
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	var player: Node2D = main.get_node("Player")
	# Exact base-payout/token assertions exclude the separately tested dice tip.
	player.set_meta("selected_character_id", &"reward_animation_test")
	var hud: Node = main.get_node("RunStatusHud")
	hud.set_status_visible(true)
	var gold_before: int = flow.progression_state.gold
	flow._apply_served_dish_rewards({"gold_reward": 25, "xp_reward": 30, "reward_world_position": player.global_position})
	_check(flow.progression_state.gold == gold_before + 25, "Serving must credit gold immediately and exactly once")
	var effect: Node2D = hud.service_rewards
	effect.set_process(false)
	_check(effect.active.size() == Rewards.reward_count(25, Rewards.MAX_COINS) + Rewards.reward_count(30, Rewards.MAX_MOTES), "Both actual reward types must create proportional tokens")
	for token: Dictionary in effect.active:
		_check(Vector2(token.source).is_equal_approx(effect.get_global_transform_with_canvas().affine_inverse() * (root.canvas_transform * player.global_position)), "Reward origin must match the serving world point under the camera")
	effect._process(0.35)
	await _capture("reward_float")
	effect._process(0.4)
	await _capture("reward_flight")
	# HUD targets can move after a resize; arrivals must follow the live rect.
	hud.gold_panel.position += Vector2(24, -20)
	for token: Dictionary in effect.active:
		token.age = float(token.hold) + float(token.flight) * 0.999
	effect._process(0)
	for token: Dictionary in effect.active:
		var target: Control = effect.gold_target if bool(token.coin) else effect.xp_target
		var expected := effect.get_global_transform_with_canvas().affine_inverse() * (target.get_global_transform_with_canvas() * (target.size * 0.5))
		_check(Vector2(token.sprite.position).distance_to(expected) < 12, "Reward flight must arrive at the current HUD target after layout changes")
	effect._process(2)
	_check(effect.active.is_empty(), "Reward tokens must free after reaching HUD")
	var credited_gold: int = flow.progression_state.gold
	_check(credited_gold == gold_before + 25, "Reward animation cannot credit gold a second time")
	var existing: int = effect.active.size()
	hud.show_service_rewards(player.global_position, 0, 0)
	_check(effect.active.size() == existing, "Zero income must not generate reward tokens")
	for index in range(15):
		hud.show_service_rewards(player.global_position, 1000000, 1000000)
	_check(effect.active.size() <= Rewards.MAX_ACTIVE, "Repeated huge rewards must obey the global token cap")
	_check(effect.burst_count <= Rewards.MAX_BURSTS, "Repeated serving must cap supporting bursts")
	hud.set_status_visible(false)
	_check(effect.active.is_empty(), "Closing the HUD must discard pending reward tokens")
	hud.set_status_visible(true)
	var manager: Node = main.get_node("OrderManager")
	manager.clear_orders()
	manager.set_orders([{"order_id": "reward_drink", "target_slot": 1, "dish_item_id": Items.DRINK_GOLD_ALE_ID,
		"gold_reward": 12, "xp_reward": 10, "patience_duration": 120.0}])
	manager.take_order_at_slot(1)
	var served_gold: int = flow.progression_state.gold
	manager.complete_current_order(1, true, "reward_drink", {"reward_world_position": player.global_position})
	_check(flow.progression_state.gold > served_gold and not effect.active.is_empty(), "Completing a real accepted order must credit gold and trigger feedback")
	effect.clear_rewards()
	manager.set_orders([{"order_id": "dessert_host", "target_slot": 1, "dish_item_id": Items.DRINK_GOLD_ALE_ID,
		"gold_reward": 12, "xp_reward": 10, "patience_duration": 120.0}])
	manager.take_order_at_slot(1)
	var dessert_id := Items.DISH_QINGMEI_SWEET_BOWL_ID
	var dessert_signature := Items.get_recipe_signature(Items.get_recipe_for_dish(dessert_id))
	served_gold = flow.progression_state.gold
	_check(manager.offer_dessert(1, dessert_id, dessert_signature, {"reward_world_position": player.global_position}), "Dessert fixture must serve successfully")
	_check(flow.progression_state.gold > served_gold and not effect.active.is_empty(), "Dessert rewards must trigger the same feedback")
	effect.clear_rewards()
	var cabinet: Node = get_nodes_in_group("storage_facilities")[0]
	cabinet.storage_manager.add_stock(cabinet.stored_item_id, 5, &"fresh")
	cabinet.storage_manager.add_stock(cabinet.stored_item_id, 7, &"frozen")
	cabinet._refresh_content()
	_check(cabinet.frozen_stock_label.text == str(cabinet.storage_manager.get_stock(cabinet.stored_item_id)), "Cabinet count must sum all stock kinds")
	_check(not cabinet.fresh_stock_label.visible, "Cabinet must hide the legacy second inventory label")
	for turns in range(4):
		cabinet.rotation = turns * PI / 2
		cabinet._process(0)
		_check(cabinet.frozen_stock_label.global_position.is_equal_approx(cabinet.global_position + Vector2(-48, -70)), "Count must remain above the cabinet after rotation")
		_check(is_zero_approx(cabinet.frozen_stock_label.get_global_transform().get_rotation()), "Cabinet number must stay upright")
	cabinet.rotation = 0
	cabinet._process(0)
	if "--capture" in OS.get_cmdline_user_args():
		var camera: Camera2D = main.get_node("Camera2D")
		camera.position_smoothing_enabled = false
		camera.position = cabinet.global_position
		camera.force_update_scroll()
		await _capture("stock_top_count")
	var host := Control.new()
	root.add_child(host)
	host.size = Vector2(560, 400)
	for dish: StringName in Items.get_all_dish_ids():
		var recipe: Control = Recipe.build_recipe(dish)
		host.add_child(recipe)
		recipe.size.x = 540
		var portions := 0
		for entry: Dictionary in Items.get_display_recipe_for_dish(dish):
			portions += maxi(int(entry.get("count", 1)), 1)
		_check(recipe.get_child_count() == portions, "Each recipe portion must get its own icon for " + String(dish))
		for group: Control in recipe.get_children():
			var item := StringName(group.get_meta("item_id"))
			var ingredient_row := group.get_child(0)
			if Items.is_barrel_drink(item):
				_check(ingredient_row.get_child_count() == 4, "Nested drinks must show drink, bracket, raw ingredient, bracket")
		await process_frame
		_check(recipe.get_combined_minimum_size().x < 540, "Recipe groups must wrap within menu width: " + String(dish))
		recipe.free()
	host.free()
	var order_hud: Node = main.get_node("OrderHud")
	var test_row := Control.new()
	test_row.size = Vector2(160, 84)
	test_row.set_meta("dish_id", Items.DRINK_GOLD_ALE_ID)
	root.add_child(test_row)
	order_hud._rebuild_recipe_icons(test_row, [{"item_id": Items.DRINK_GOLD_ALE_ID, "process_state": &"none"}])
	_check(test_row.get_child(0).get_node("IngredientIcon").texture == Items.get_item_texture(Items.get_barrel_input_item_id(Items.DRINK_GOLD_ALE_ID)), "Order drinks must show the raw ingredient")
	_check(test_row.get_child(0).get_node("IngredientIcon").has_node("BrewBadge"), "Order drinks must have a lower-right brew badge")
	test_row.free()
	var manual: Node = preload("res://Scripts/UI/HelpSettingsPanel.gd").new()
	main.add_child(manual)
	manual.open_manual()
	for page_index in range(manual.PAGES.size()):
		manual.page = page_index
		manual._refresh_page()
		await process_frame
		for data: Dictionary in manual._page_entries():
			_check(data.icon == "downed_player" or ResourceLoader.exists(data.icon), "Manual icon must exist: " + String(data.icon))
		if page_index in [1, 4, 6]:
			await _capture("manual_" + str(page_index))
	manual.close()
	manual.free()
	if "--capture" in OS.get_cmdline_user_args():
		var gallery := CanvasLayer.new()
		gallery.layer = 101
		main.add_child(gallery)
		var background := ColorRect.new()
		background.color = Color("182428")
		background.size = Vector2(1920, 1080)
		gallery.add_child(background)
		var menu: Node = flow.menu_dish_select_controller
		var list := VBoxContainer.new()
		list.position = Vector2(100, 80)
		list.size = Vector2(740, 850)
		gallery.add_child(list)
		for dish: StringName in [Items.DRINK_GOLD_ALE_ID, Items.DISH_CAMEL_DOUBLE_ROAST_ID, Items.DISH_SPICED_LAMB_ID, Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID]:
			menu._build_dish_row(list, dish, false, "")
		await _capture("recipe_gallery")
		gallery.free()
	await create_timer(1.5).timeout
	main.queue_free()
	await process_frame
	print("Service rewards and recipe icons: %d failures" % failures.size())
	quit(0 if failures.is_empty() else 1)
