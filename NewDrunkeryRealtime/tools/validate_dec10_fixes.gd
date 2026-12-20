extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const State = preload("res://Scripts/Core/RunProgressionState.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const Forge = preload("res://Scripts/Progression/AttributeForgeDefs.gd")
const Spawn = preload("res://Scripts/Facilities/FacilitySpawnQuery.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var flow: Node
var player: Node2D

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): stop(child)

func settle() -> void:
	for frame in range(10): await process_frame

func hold(id: StringName) -> void:
	player.clear_held_item()
	check(player.pick_up_item(id, Items.get_item_texture(id)), "Fixture can be picked up")

func capture(name_value: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--capture"): return
	flow.overlay_controller.set_transition_visible(false)
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://_artifact_work/dec10_" + name_value + ".png")

func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	player = flow.player
	flow.overlay_controller.set_transition_visible(false)
	flow.input_release_guard_active = false
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	paused = false
	flow.magic_current = flow.magic_max
	player.blessing_controller.tick(.01)
	check(not player.blessing_controller.timers.has("full_magic"), "Unowned full-magic blessing never starts a timer")
	player.blessing_controller.timers["full_magic"] = 3.0
	main.run_effects_panel.open_effects(main)
	check(not main.run_effects_panel.entries(2).any(func(row: Dictionary) -> bool: return row.title == "厚积薄发"), "Stale unowned blessing timer cannot leak into effects")
	check(not main.run_effects_panel.entries(0).any(func(row: Dictionary) -> bool: return row.title == "技能属性"), "Skills page displays abilities without attribute summary")
	main.run_effects_panel.close()
	check(not Forge.ATTRIBUTE_NAMES.has(&"skill_power") and not Forge.SILVER_VALUES.has(&"skill_power") and not Forge.GOLD_VALUES.has(&"skill_power"), "Skill power removed from every forge tier")
	check(not Forge.DIAMOND_OPTIONS.any(func(option: Dictionary) -> bool: return option.attribute_id == &"skill_power"), "Diamond forge cannot roll skill power")
	var old: Dictionary = flow.progression_state.get_snapshot()
	old.forged_attributes = {&"skill_power": {"fixed": 80, "count": 2}}
	var restored := State.new()
	restored.apply_snapshot(old)
	check(not restored.forged_attributes.has(&"skill_power"), "Legacy skill power is removed on load")
	var manager: Node = flow.order_manager
	manager.set_orders([{"order_id":"open_a", "target_slot":1, "dish_item_id":Items.DISH_CRISP_PLATE_ID}, {"order_id":"open_b", "target_slot":2, "dish_item_id":Items.DISH_CRISP_PLATE_ID}])
	manager.take_order_at_slot(1, player)
	var expired: Array = []
	manager.order_expired.connect(func(order: Dictionary) -> void: expired.append(order))
	manager.begin_closing()
	check(manager.customers.size() == 1 and manager.customers.has("slot:1") and manager.get_waiting_order_for_slot(2).is_empty(), "Closing removes unaccepted seated guests and retains accepted guests")
	check(expired.is_empty(), "Closing departure is not a failed order")
	manager.clear_orders()
	flow.run_context.state = Context.LevelState.NIGHT_REST
	var culture: Node2D = Catalog.create(&"culture")
	main.add_child(culture)
	culture.position = Vector2(1100, 1400)
	stop(culture)
	hold(Items.VEG_LEAF_ID)
	check(culture.receive_item_from_player(player), "Culture accepts first seed")
	culture.growth = 12.0
	check(culture.take_item_to_player(player) and player.get_held_item_id() == Items.VEG_LEAF_ID and culture.seed == &"" and culture.growth == 0, "J retrieves zero-stock seed and resets growth")
	hold(Items.RICE_ID)
	check(culture.receive_item_from_player(player), "Different seed can replace the retrieved seed")
	culture.stock = 1
	check(not culture.can_take_item(player), "Growing harvest cannot be deleted by retrieving seed")
	culture.free()
	player.clear_held_item()
	var inventory: Node = flow.storage_manager
	var before: int = inventory.get_stock(Items.RICE_ID)
	var loose_before := get_nodes_in_group("loose_items").size()
	var cargo: Array[StringName] = [Items.RICE_ID, Items.RICE_ID, Items.VEG_LEAF_ID]
	main.get_node("ScarabMechanismController")._spawn_stolen_items(cargo, player.global_position)
	check(inventory.get_stock(Items.RICE_ID) == before + 2, "Scarab cargo is atomically restored to inventory")
	check(get_nodes_in_group("loose_items").size() == loose_before and get_nodes_in_group("ingredient_return_flyouts").size() == 2, "Return uses nonphysical grouped flyouts and never spawns overlapping food")
	var cabinet: Node2D
	for candidate in get_nodes_in_group("storage_facilities"):
		if candidate.stored_item_id == Items.RICE_ID: cabinet = candidate; break
	var sync: Node = flow.get_node("CabinetRevealController")
	var needed: Array[StringName] = [Items.VEG_LEAF_ID]
	sync.sync(flow, needed)
	needed.append(Items.RICE_ID)
	sync.sync(flow, needed)
	check(cabinet.visible and not sync.pending.has(cabinet.get_instance_id()), "New box resolves during paused planner update without waiting for gameplay")
	var map: Node2D = flow.level_refs.get_prototype_map()
	check(Spawn.is_clear(cabinet, map, cabinet.global_position), "Immediate cabinet placement respects occupied grid cells")
	flow._open_night_shop_overlay()
	var shop: Node = flow.night_shop_controller
	shop.selected_shop_category_index = 3
	shop.selected_shop_index = -1
	shop._refresh_night_shop_overlay()
	await settle()
	for index in shop._get_shop_item_indices_for_category(3):
		var item: Dictionary = shop.merchant_shop_items[index]
		var panel: Control = shop.shop_item_panel_by_index[index]
		var stock_label: Label = panel.find_child("FrozenStock", true, false)
		check(is_instance_valid(stock_label) and stock_label.text == "库存 %d" % inventory.get_stock(item.item_id), "Ingredient shop shows live inventory below the ingredient icon")
	flow._close_night_shop_overlay()
	paused = false
	var barrel: Node2D = main.get_node("FixedBarrelLeftA")
	player.global_position = barrel.global_position + Vector2(0, 100)
	hold(Items.DRINK_OASIS_WINE_ID)
	var interaction: RefCounted = player.interaction_controller
	interaction.floor_interaction_position = barrel.global_position + Vector2(0, -110)
	interaction._drop_held_item_on_ground(Vector2.UP)
	check(player.get_held_item_id() == Items.DRINK_OASIS_WINE_ID, "Drink stays in hand when barrel blocks desired ground drop")
	player.global_position = Vector2(2304, 0)
	interaction.floor_interaction_position = player.global_position + Vector2(80, 0)
	interaction._drop_held_item_on_ground(Vector2.RIGHT)
	check(not player.is_holding_item(), "Unobstructed ground drop still works")
	var belt: Node2D = load("res://Scenes/Restaurant/support_facility.tscn").instantiate()
	belt.facility_type = &"conveyor"
	main.add_child(belt)
	stop(belt)
	var counter: Node2D = main.get_node("TestServingCounter3")
	var front: Vector2i = map.get_cell_for_point(counter.global_position) + Vector2i(0, -1)
	check(map.is_cell_editable_for_facility(front, belt), "Front cell adjacent to serving table accepts conveyor")
	check(not map.is_cell_editable_for_facility(map.get_cell_for_point(counter.global_position), belt), "Serving table body remains reserved")
	var rect := Rect2(map.to_global(Vector2(front) * map.get_tile_size()), map.get_tile_size())
	check(preload("res://Scripts/Player/FacilityPlacementQuery.gd")._is_facility_placement_clear(player, belt, rect), "Real collision placement permits the front-cell conveyor")
	belt.free()
	var enemy: Node2D = load("res://Scenes/Enemies/pig_enemy.tscn").instantiate()
	main.add_child(enemy)
	stop(enemy)
	enemy.global_position = Vector2(2200, 220)
	enemy.current_health = 10000
	player.combat_controller.add_shop_attack_damage_bonus(10.0)
	preload("res://Scripts/Facilities/FacilityDamage.gd").hit(enemy, 300, Vector2.RIGHT, &"ballista")
	check(enemy.current_health == 9700, "Facility damage ignores player attack stat")
	preload("res://Scripts/Facilities/FacilityControlEffect.gd").attach(enemy, 0, 5, 1, 0, false, 1.25)
	preload("res://Scripts/Facilities/FacilityDamage.gd").hit(enemy, 300, Vector2.RIGHT, &"trap")
	check(enemy.current_health == 9325, "Enemy-local vulnerability still applies to fixed trap damage")
	enemy.free()
	flow.progression_state.reset(50, 3, 913)
	flow.progression_state.unlock_dishes(Items.get_all_dish_ids())
	var illegal: Array[StringName] = Rules.INITIAL.duplicate()
	illegal[0] = Items.DRINK_DOUBLE_FERMENT_ID
	illegal[3] = Items.DISH_DILL_SAND_POTATO_CUP_ID
	# A known beginner-only menu must never bypass the authoritative gate.
	flow.progression_state.commit_menu_plan(Rules.INITIAL)
	flow.progression_state.modifiers.resolved_global_day = 7
	flow._enter_order_group_select()
	check(flow.run_context.state == Context.LevelState.MENU_DISH_SELECT and not flow.daily_menu_planner.can_start_business(), "Fourth-day beginner menu is blocked even via direct opening route")
	flow.daily_menu_planner.request_save(true)
	check(not flow.daily_menu_planner.confirm_open, "Keyboard/mouse Start cannot bypass tier requirements")
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = resolution
		root.content_scale_size = resolution
		flow.progression_state.reset(50, 6, 913)
		var ids: Array[StringName] = [Items.DRINK_ROYAL_AGED_ID, Items.DISH_DILL_WINE_CUP_ID, Items.DISH_CAMEL_DOUBLE_ROAST_ID]
		flow._set_overlay_layout_mode(true)
		flow._set_overlay_visible(true)
		flow.overlay_controller.overlay_panel.hide()
		var panel: Control = flow.overlay_controller.recipe_reward_panel
		panel.set_process(true)
		panel.present(ids)
		await settle()
		check(panel.cards.get_child_count() == 3, "Dedicated rewards panel displays all three learned recipes")
		for card: Control in panel.cards.get_children():
			check(card.recipe_icons.get_child_count() > 0 and card.content.has_node("DishBaseRewards"), "New recipe card includes full recipe and base rewards")
			check(root.get_visible_rect().encloses(card.get_global_rect()), "Reward card fits viewport at %s" % resolution)
		await capture("recipes_%d" % resolution.x)
		panel.hide()
		flow.run_context.selected_order_group = {"day_index":5}
		flow.overlay_controller.show_result(true, "营业完成", flow.run_context, flow.progression_state)
		check(flow.overlay_controller.settlement_panel.heading.text.contains("6"), "Day-six settlement uses zero-based completed day plus one")
		flow.overlay_controller.settlement_panel.entrance_tween.kill()
		flow.overlay_controller.settlement_panel.hide()
	main.queue_free()
	paused = false
	await process_frame
	print("DEC10 FIXES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
