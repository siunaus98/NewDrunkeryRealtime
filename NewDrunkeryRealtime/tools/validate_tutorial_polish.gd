extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var main: Node
var tutorial: Node
var actor: Node
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error(text)
func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)
func settle() -> void:
	for frame in range(3):
		await process_frame
		await physics_frame
func hold(id: StringName, state_value: StringName = &"") -> void:
	actor.clear_held_item()
	actor.pick_up_item(id, Items.get_item_texture(id), state_value)
func chapter(index: int) -> void:
	tutorial.step = index
	tutorial._reset_practice()
	await settle()
	stop_ticks(main)
func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	tutorial._update_objectives()
	tutorial._update_tutorial_camera()
	main.get_node("OrderHud")._relayout_cards(true)
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/tutorial_polish"))
	root.get_texture().get_image().save_png("res://../_artifact_work/tutorial_polish/" + name + ".png")
func check_order_card(order: Dictionary) -> void:
	var hud: Node = main.get_node("OrderHud")
	check(hud.order_cards.size() == 1, "Exactly one boss course card is visible")
	var card: Control = hud.order_cards.values()[0]
	var label: Label = card.get_node("CustomerName")
	check(label.is_visible_in_tree() and label.text.contains("小沙的幻影客人") and label.modulate == Color.WHITE, "Boss guest name remains visible and high contrast")
	check(card.get_node("Dishes").get_child_count() == 1, "Accepted current course is displayed")
	var row: Node = card.get_node("Dishes").get_child(0).get_node("RecipeIconsRow")
	check(row.get_child_count() > 0, "Current course has recipe icons")
	for panel: Node in row.get_children():
		check(panel.get_node("IngredientIcon").texture != null, "Recipe ingredient texture resolves")
	if Items.is_barrel_drink(order.dish_item_id):
		check(row.get_child(0).get_node("IngredientIcon").has_node("BrewBadge"), "Basic wine retains its brewing badge")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 6})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop_ticks(main)
	tutorial = main.get_node("TutorialController")
	actor = main.get_node("Player")
	var map: Node = main.get_node("PrototypeMap")
	var merchant: Node2D = main.get_node("NightMerchant")
	check(map.is_point_in_battle_zone(merchant.global_position), "Teaching merchant is in battle region")
	actor.global_position = merchant.global_position + Vector2(-120, 0)
	actor.aim_direction = Vector2.RIGHT
	actor.window_input_focused = true
	actor.set_process(true)
	await settle()
	check(actor.interaction_controller.get_current_interaction_target() == merchant, "Battle-region merchant is focusable from a safe approach")
	Input.action_press(&"interact")
	for frame in range(3): await process_frame
	Input.action_release(&"interact")
	actor.set_process(false)
	check(main.get_node("LevelFlowController").run_context.state == preload("res://Scripts/Core/LevelContext.gd").LevelState.NIGHT_SHOP, "K input opens merchant shop in battle region")
	main.get_node("LevelFlowController")._close_night_shop_overlay()
	paused = false
	var barrel: Node2D = main.get_node("FixedBarrelLeftA")
	var assembly: Node2D = main.get_node("AssemblyStation")
	check(barrel.position == tutorial.CONTINUOUS_LAYOUT.FixedBarrelLeftA, "Barrel uses the compact tutorial home")
	var geometry = preload("res://Scripts/Core/InteractionGeometry.gd")
	var barrel_art: Rect2 = geometry.world_rect(barrel.global_transform, Vector2.ZERO, Vector2(barrel.body_size.x, 144))
	var assembly_art := Rect2()
	for sprite: Sprite2D in [assembly.get_node("TopSprite"), assembly.get_node("LowerSprite")]:
		var rect: Rect2 = sprite.get_rect()
		var bounds: Rect2 = geometry.world_rect(sprite.global_transform, rect.get_center(), rect.size)
		assembly_art = bounds if assembly_art.size == Vector2.ZERO else assembly_art.merge(bounds)
	check(not barrel_art.grow(16).intersects(assembly_art), "Barrel and assembly art bounds have clear separation")
	await capture("merchant_and_corner_barrel")
	tutorial._skip_to_next()
	await settle()
	stop_ticks(main)
	check(not is_instance_valid(merchant) and main.get_node_or_null("NightMerchant") == null, "Completing merchant lesson removes merchant")
	tutorial.previous_button.pressed.emit()
	await settle()
	stop_ticks(main)
	check(main.has_node("NightMerchant"), "Returning to merchant lesson recreates him")
	await chapter(tutorial.SKILLS)
	tutorial.events[&"small"] = true
	tutorial.record_event(&"cut")
	hold(Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
	actor.clear_held_item()
	tutorial._update_objectives()
	check(not tutorial.events.has(&"skill_cut_stored") and tutorial.lesson_body.text.contains("指定备料桌"), "Dropping baseline cut cannot bypass required storage")
	actor.fill_ultimate_energy()
	check(actor.skill_controller.try_activate_big(), "Player can deliberately activate ultimate out of order")
	tutorial.record_event(&"cut")
	tutorial._update_objectives()
	check(not tutorial.events.has(&"skill_cut_after") and not tutorial.ready_to_advance, "Boosted cutting cannot finish tutorial before required storage")
	hold(Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
	check(main.get_node("TutorialPrepTableA").receive_item_from_player(actor), "Wrong table can receive cut for negative test")
	tutorial._update_objectives()
	check(not tutorial.events.has(&"skill_cut_stored"), "Storing on an unspecified table does not satisfy skill tutorial")
	main.get_node("TutorialPrepTableA").reset_state()
	hold(Items.VEG_LEAF_ID)
	check(main.get_node("TestTable").receive_item_from_player(actor), "Specified table accepts raw ingredient for negative test")
	tutorial._update_objectives()
	check(not tutorial.events.has(&"skill_cut_stored"), "Raw ingredient on right table cannot satisfy processed storage")
	main.get_node("TestTable").reset_state()
	hold(Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
	check(main.get_node("TestTable").receive_item_from_player(actor), "Specified table accepts baseline cut")
	check(tutorial.events.has(&"skill_cut_stored"), "Real table receive event records required storage immediately")
	await chapter(tutorial.BOSS)
	var hud: Node = main.get_node("OrderHud")
	hud.set_visibility_mode(false, true)
	tutorial._on_phantom_defeated(tutorial.enemy, Items.SANDWORM_CORE_ID, 1, Vector2(896, 330))
	tutorial.enemy.free()
	await settle()
	check(hud.is_expanded, "Boss arrival expands previously collapsed order HUD")
	var manager: Node = main.get_node("OrderManager")
	check(not manager.get_waiting_orders().is_empty() and hud.order_cards.is_empty(), "Unaccepted tutorial boss stays at the table without revealing its order")
	await capture("boss_waiting_acceptance")
	check(manager.take_order_at_slot(1, actor), "Boss order accepts once")
	check_order_card(manager.get_active_orders()[0])
	tutorial.info_page = 3
	hold(Items.SANDWORM_CORE_ID)
	actor.clear_held_item()
	tutorial._update_objectives()
	check(not tutorial.events.has(&"boss_core_stored") and tutorial.lesson_body.text.contains("取回晶髓"), "Dropping boss core requires recovery and storage")
	hold(Items.SANDWORM_CORE_ID)
	check(main.get_node("TutorialPrepTableA").receive_item_from_player(actor), "Boss core stored through real table receive")
	check(tutorial.events.has(&"boss_core_stored"), "Boss core storage milestone requires the prep table")
	for index in range(3):
		var order: Dictionary = manager.get_active_orders()[0]
		check_order_card(order)
		await capture("boss_course_%d" % index)
		actor.clear_held_item()
		var signature := Items.get_recipe_signature(Items.get_recipe_for_dish(order.dish_item_id))
		actor.pick_up_item(order.dish_item_id, Items.get_item_texture(order.dish_item_id), Items.PROCESS_STATE_NONE, signature, {"uses_plate": not Items.is_drink(order.dish_item_id)})
		var counter: Node = main.get_node("TestServingCounter")
		counter.focused_slot_index = 0
		check(counter.receive_item_from_player(actor), "Boss current course can still be served")
	print("TUTORIAL POLISH: %d checks, %d failures" % [checks, failures.size()])
	main.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
