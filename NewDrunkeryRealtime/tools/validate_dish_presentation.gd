extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const View = preload("res://Scripts/Kitchen/DishPresentation.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	paused = false
	stop_ticks(main)
	main.get_node("LevelFlowController").run_context.state = Context.LevelState.PREPARE_PHASE
	var station: Node2D = main.get_node("AssemblyStation")
	var actor: Node2D = main.get_node("Player")
	var table: Node2D = main.get_node("PrepTableA")
	var loose: Node2D = load("res://Scenes/Restaurant/loose_item.tscn").instantiate()
	main.add_child(loose)
	stop_ticks(loose)
	var found: Dictionary = {}
	for id: StringName in Items.DISH_IDS:
		var grade: int = View.tier(id)
		found[grade] = true
		check(grade >= 1 and grade <= 4, "Every finished dish has a tier")
		for plated: bool in [false, true]:
			var texture: Texture2D = Items.get_world_item_texture(id, {"uses_plate": plated})
			check(texture != null and texture.get_image().get_used_rect().size != Vector2i.ZERO, "Dish art exists for both plate states")
	for id: StringName in Items.INGREDIENT_IDS + [Items.PLATE_ID, Items.DIRTY_PLATE_ID, Items.TRASH_ID, Items.SEASONING_BOX_ID]:
		check(View.tier(id) == 0, "Raw/prepared ingredients and empty/failed plates have no dish halo")
	check(found.size() == 4, "All four highlight grades are represented")
	check(View.COLORS[1].b > View.COLORS[1].g and View.COLORS[1].b > View.COLORS[1].r, "Second grade is blue")
	var ids: Array[StringName] = [Items.DISH_RED_ROLL_ID, Items.DISH_HARE_SKEWER_ID, Items.DISH_SPICED_LAMB_ID, Items.DISH_MONITOR_ROYAL_BANQUET_ID]
	for id: StringName in ids:
		station.reset_state()
		actor.clear_held_item()
		var portions: Array[Dictionary] = []
		for entry: Dictionary in Items.get_recipe_for_dish(id):
			for amount: int in range(int(entry.get("count", 1))):
				portions.append({"item_id": entry.item_id, "process_state": entry.get("process_state", &"")})
		station.stored_items.assign(portions)
		check(station.interact_with_player(actor), "Actual recipe completes")
		await create_timer(0.34).timeout
		var sprite: Sprite2D = station.item_sprites.get_child(0)
		check(station.to_local(sprite.global_position).is_equal_approx(station.visual_local_position(station.FINISHED_DISH_CENTER)), "Completed dish sits in its dedicated central bay")
		check(sprite.global_scale.is_equal_approx(Vector2.ONE * 0.7 * station.FOOD_VISUAL_SCALE), "Completed dish remains 25 percent larger than prep portions")
		check(sprite.material.get_shader_parameter("tier_color") == View.color_for(id), "Assembly halo matches grade")
		actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
		check(station.take_item_to_player(actor), "Centered finished dish can be plated")
		var signature: String = actor.get_held_item_recipe_signature()
		check(Items.signature_matches_recipe(signature, Items.get_recipe_for_dish(id)), "Real recipe signature survives")
		check(actor.interaction_controller.held_item_sprite.material.get_shader_parameter("tier_color") == View.color_for(id), "Held dish retains halo")
		table.reset_state()
		check(table.receive_item_from_player(actor), "Plated dish transfers to table")
		check(table.meat_sprite.material.get_shader_parameter("tier_color") == View.color_for(id), "Table retains halo")
		check(table.take_item_to_player(actor), "Table dish retrieval works")
		loose.setup_item(id, Items.get_item_texture(id), &"", signature, {"uses_plate": true})
		check(loose.sprite.material.get_shader_parameter("tier_color") == View.color_for(id), "Ground dish retains halo")
		actor.clear_held_item()
		check(actor.interaction_controller.held_item_sprite.material == null, "Empty hands clear material")
		loose.setup_item(Items.MEAT_RED_ID, Items.get_item_texture(Items.MEAT_RED_ID))
		check(loose.sprite.material == null, "Replacing ground dish with ingredient clears halo")
		station.stored_items.assign([{"item_id": id}, {"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_CUT}])
		station._update_item_visual()
		check(station.item_sprites.get_child(0).global_position.distance_to(station.item_sprites.get_child(1).global_position) > 95.0, "Refund ingredient stays separate from central dish")
		station.set_pickup_drop_highlight(true)
		check(not station.item_sprites.get_child(0).has_node("DishCompletionSparkles"), "Highlight/placement refresh does not replay particle burst")
	var barrel: Node = main.get_node("FixedBarrelLeftA")
	barrel.current_drink_item_id = Items.DRINK_GOLD_ALE_ID
	barrel.serving_count = 0
	barrel.queued_fill_count = 1
	barrel._advance_fill(10.0)
	check(barrel.serving_count > 0 and barrel.drink_sprite.visible, "Brewing reveals the finished drink")
	check(barrel.drink_sprite.material.get_shader_parameter("tier_color") == View.COLORS[0], "Basic brewed drink has first-grade halo")
	check(barrel.drink_sprite.has_node("DishCompletionSparkles"), "Brewing completion plays its one-shot burst")
	barrel.reset_state()
	barrel._process(0.0)
	check(not barrel.drink_sprite.visible and barrel.drink_sprite.material == null, "Empty barrel clears finished drink visual")
	main.queue_free()
	await process_frame
	print("DISH PRESENTATION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
