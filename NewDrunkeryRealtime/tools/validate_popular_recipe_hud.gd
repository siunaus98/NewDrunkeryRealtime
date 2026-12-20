extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(8): await process_frame

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func capture(value: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var path := "res://../artifacts/popular_recipe_hud"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	root.get_texture().get_image().save_png(path + "/" + value + ".png")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	var flow: Node = main.get_node("LevelFlowController")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	flow.run_context.initialize(flow._build_order_group_for_current_menu(flow.order_groups[0]))
	flow._enter_prepare_phase()
	flow._update_run_status_hud()
	stop(main)
	var hud: Node = flow.run_status_hud
	var strip: Control = hud.popular_strip
	check(strip.intro_elapsed >= 0.0 and strip.current_ids == flow.progression_state.get_popular_dishes(), "Night-to-day production flow announces the frozen popular list")
	var rich_ids: Array[StringName] = [Items.DRINK_ROYAL_AGED_ID]
	for category: StringName in [&"small_plate", &"main_dish"]:
		for id: StringName in Items.get_all_dish_ids():
			if Items.get_item_category(id) == category and Items.get_dish_difficulty(id) == 3 and not Items.is_boss_dish(id):
				rich_ids.append(id)
				break
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = extent
		root.content_scale_size = extent
		for ids: Array[StringName] in [flow.progression_state.get_popular_dishes(), rich_ids]:
			strip.present(ids)
			strip.set_process(false)
			hud._layout_ui()
			await settle()
			strip._process(1.95)
			check(strip.get_global_rect().get_center().distance_to(Vector2(extent) * 0.5) < 1.0, "Cards remain centred for the two-second announcement")
			check(root.get_visible_rect().encloses(strip.get_global_rect()), "Expanded popular recipes fit viewport")
			check(strip.row.get_child_count() == ids.size(), "Every popular dish has its own recipe card")
			check(strip.title_label.text == "今日热门 · 提前备菜" and strip.dish_names.all(func(label: Label) -> bool: return label.visible), "Opening cards preserve the full title and dish names")
			var recipe_views: Array[Node] = []
			for card: Node in strip.row.get_children():
				var recipe: Control = card.find_child("PopularRecipeIcons", true, false)
				recipe_views.append(recipe)
				var portions := 0
				for entry: Dictionary in Items.get_display_recipe_for_dish(card.get_meta("dish_id")):
					portions += maxi(int(entry.get("count", 1)), 1)
				check(recipe.get_child_count() == portions, "Popular card shows all ingredients including recipe portions")
			if ids.size() == 3: await capture("announcement_" + str(extent.y))
			var before: float = strip.intro_elapsed
			paused = true
			strip._process(5.0)
			check(is_equal_approx(strip.intro_elapsed, before), "Opening pause does not consume announcement time")
			paused = false
			strip._process(0.35)
			check(strip.intro_elapsed > strip.HOLD_SECONDS and strip.intro_elapsed < strip.HOLD_SECONDS + strip.TRAVEL_SECONDS, "Cards animate from centre toward HUD after holding")
			strip._process(0.5)
			await settle()
			check(strip.intro_elapsed < 0.0 and not strip.is_processing(), "Announcement ends in a stable persistent recipe HUD")
			check(strip.title_label.text == "今日热菜" and strip.dish_names.all(func(label: Label) -> bool: return not label.visible), "Dock shows only the short title and no dish names")
			check(root.get_visible_rect().encloses(strip.get_global_rect()), "Docked recipes fit viewport")
			for slot: Control in [hud.action_slot_dash, hud.skill_slot_small, hud.skill_slot_big, hud.gold_panel]:
				check(not strip.get_global_rect().intersects(slot.get_global_rect()), "Docked popular recipes leave resource and skill HUD clear")
			for recipe: Control in recipe_views:
				check(is_instance_valid(recipe) and strip.get_global_rect().encloses(recipe.get_global_rect()), "Full recipe survives shrinking without rebuilding or clipping")
				for portion: Node in recipe.get_children():
					var ingredient: Control = portion.get_child(0).get_child(0)
					check(ingredient.get_global_rect().size.x >= 37.0, "Docked ingredient icons stay readable at each tested resolution")
					for process_icon: Control in portion.get_child(1).get_children():
						check(process_icon.get_global_rect().size.x >= 22.0, "Docked processing and maturity icons are enlarged independently")
			if ids.size() == 3: await capture("docked_" + str(extent.y))
	main.queue_free()
	await process_frame
	paused = false
	print("POPULAR RECIPE HUD: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
