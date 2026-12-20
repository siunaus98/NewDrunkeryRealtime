extends SceneTree

const MenuFlow = preload("res://Scripts/Progression/PostResultMenuFlow.gd")
const State = preload("res://Scripts/Core/RunProgressionState.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children(): stop(child)

func settle() -> void:
	for frame in range(12): await process_frame

func run() -> void:
	var sequence := MenuFlow.new()
	check(sequence.advance(null, 3) == MenuFlow.Next.DONE, "Missing state is safe")
	var state := State.new()
	state.reset(50, 1, 912)
	state.restore_menu_offer([Items.DISH_GOLDEN_FLATBREAD_ID], &"non_drink")
	sequence.begin()
	check(sequence.advance(state, 3) != MenuFlow.Next.MENU and not state.has_pending_menu_offer(), "Stale daily choices are replaced with automatic rewards")
	check(not sequence.return_to_drink(state, 3), "Automatic rewards cannot rewind into old drink selection")
	state.reset(50, 1, 912)
	check(state.create_event_menu_offer(Items.DISH_CRISP_PLATE_ID, &"same"), "Event exchange can still offer new recipes")
	sequence.begin()
	check(sequence.advance(state, 3) == MenuFlow.Next.MENU and state.pending_menu_offer_kind == &"event", "Explicit event exchange remains selectable")
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.overlay_controller.settlement_panel.set_process(true)
	flow.overlay_controller.set_transition_visible(false)
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = resolution
		root.content_scale_size = resolution
		flow.progression_state.reset(50, 0, 913)
		for completed in range(1, 7):
			var before: Array = flow.progression_state.get_unlocked_dish_ids()
			flow.run_context.state = Context.LevelState.WAVE_ACTIVE
			flow.run_context.selected_order_group = {"day_index": completed}
			flow._enter_result(true, "今日营业完成")
			var expected_count := 3
			check(flow.progression_state.day_index == completed, "Result advances exactly one day")
			check(flow.progression_state.get_unlocked_dish_ids().size() == before.size() + expected_count, "Result grants scheduled recipes before presentation")
			check(not flow.progression_state.has_pending_menu_offer(), "Success never creates daily recipe choices")
			await flow.overlay_controller.settlement_panel.entrance_tween.finished
			await settle()
			var panel: Control = flow.overlay_controller.settlement_panel
			check(not panel.summary.find_children("*", "Control", true, false).any(func(child: Control) -> bool: return String(child.name) == "AwardedRecipes"), "Recipe awards are separated from the business settlement")
			if completed == 1 and OS.get_cmdline_user_args().has("--capture"):
				flow.overlay_controller.set_transition_visible(false)
				RenderingServer.force_draw(false)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://_artifact_work/daily_recipe_rewards_%d.png" % resolution.x)
			flow.input_release_guard_active = false
			check(panel.can_continue(), "Settlement animation and release guard finish before Continue")
			flow._handle_flow_input_action(Adapter.Action.CONFIRM)
			check(flow.run_context.state != Context.LevelState.MENU_DISH_SELECT, "Continue skips old new-dish selection")
			check(flow.run_context.state == Context.LevelState.RECIPE_REWARDS, "Daily recipes open as a dedicated post-settlement screen")
			var reward_panel: Control = flow.overlay_controller.recipe_reward_panel
			reward_panel.set_process(true)
			await settle()
			check(reward_panel.cards.get_child_count() == 3, "Dedicated screen displays all three newly unlocked recipes")
			for recipe_card: Control in reward_panel.cards.get_children():
				check(recipe_card.recipe_icons.get_child_count() > 0 and recipe_card.content.has_node("DishBaseRewards"), "Recipe screen includes formula and base coin/experience rewards")
				check(reward_panel.get_global_rect().encloses(recipe_card.get_global_rect()), "Dedicated recipe card fits screen at %s" % resolution)
			reward_panel.advance()
			if flow.run_context.state == Context.LevelState.GLOBAL_MODIFIER_SELECT:
				flow._handle_flow_input_action(Adapter.Action.RIGHT)
				flow._confirm_global_modifier()
				await settle()
				flow._confirm_global_modifier()
			check(flow.is_night_rest_active(), "Continue/global choice returns to the playable kitchen")
			check(flow.progression_state.get_unlocked_dish_ids().size() == before.size() + expected_count, "Continue cannot grant a second reward batch")
		flow.run_context.state = Context.LevelState.WAVE_ACTIVE
		flow.run_context.selected_order_group = {"day_index": 7, "final_boss": true}
		flow._enter_result(true, "通关")
		check(flow.progression_state.get_unlocked_dish_ids().size() == 25, "Final victory gives no new recipes")
		flow.progression_state.reset(50, 0, 913)
		flow.run_context.state = Context.LevelState.WAVE_ACTIVE
		flow.run_context.selected_order_group = {"day_index": 1}
		flow._enter_result(false, "营业失败")
		check(flow.progression_state.get_unlocked_dish_ids().size() == 7 and flow.progression_state.daily_recipe_rewards.is_empty(), "Failure gives no daily recipes")
		await settle()
	main.queue_free()
	paused = false
	await process_frame
	print("POST RESULT MENU FLOW: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
