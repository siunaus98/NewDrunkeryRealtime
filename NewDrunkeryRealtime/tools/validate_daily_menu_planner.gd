extends SceneTree

const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const OUT := "res://_artifact_work/menu_inline_recipes_20261207/"
var checks := 0
var failures: Array[String] = []
var main: Node
var flow: Node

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
	for child in node.get_children(): stop(child)

func settle(frames: int = 5) -> void:
	for i in range(frames): await process_frame

func key(code: Key, down: bool = true, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	root.push_input(event, true)
	await settle(2)

func tap(code: Key) -> void:
	await key(code)
	await key(code, false)

func click(button: Control) -> void:
	var ancestor: Node = button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
			await settle()
			break
		ancestor = ancestor.get_parent()
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await settle()

func open_planner(state: Progression) -> Node:
	flow.progression_state = state
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.menu_return_state = Context.LevelState.NIGHT_REST
	flow._open_menu_dish_overlay()
	flow.overlay_controller.transition_layer.hide()
	await settle()
	return flow.daily_menu_planner

func capture(name_value: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--capture"): return
	for frame in range(3):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + name_value + ".png") == OK, "Preview saved")

func check_recipe_card(card: Button) -> void:
	var id := StringName(card.get_meta("dish_id", &""))
	var recipe: Control = card.get("recipe_icons")
	check(recipe != null, "Recipe is embedded in its own card: %s" % id)
	if recipe == null: return
	var expected: Array[StringName] = []
	for entry: Dictionary in Items.get_display_recipe_for_dish(id):
		for portion in range(int(entry.get("count", 1))): expected.append(entry.item_id)
	var actual: Array[StringName] = []
	for portion in recipe.get_children(): actual.append(StringName(portion.get_meta("item_id", &"")))
	check(actual == expected, "Every ingredient portion is shown, with repeated ingredients kept separate: %s" % id)
	var escaped: Array[String] = []
	for child: Node in card.find_children("*", "Control", true, false):
		if child is Control and not card.get_global_rect().grow(1).encloses(child.get_global_rect()): escaped.append(String(child.name))
	check(escaped.is_empty(), "Recipe, wine brackets, brewing badges and process icons fit card %s: %s" % [id, escaped])

func validate_inline_recipes(state: Progression, resolution: Vector2i) -> void:
	var planner: Node = await open_planner(state)
	await settle(12)
	var available_width: float = planner.library_column.size.x + planner.side_panel.size.x
	check(planner.side_panel.size.x / available_width >= .44, "Selected recipes receive at least forty-four percent of dish content width")
	for category in range(4):
		planner._category_pressed(category)
		await settle(12)
		for card: Button in planner.card_buttons: check_recipe_card(card)
	# Worst-case ordinary menu: three high wines (including two-wine recipes),
	# wine-based advanced food, and dessert. The right side must retain all recipes.
	var complex: Array[StringName] = [Items.DRINK_ROYAL_AGED_ID, Items.DRINK_MOON_DEW_ID, Items.DRINK_SCORCH_DOUBLE_FERMENT_ID, Items.DISH_DILL_WINE_CUP_ID, Items.DISH_QINGMEI_SEARED_CUP_ID, Items.DISH_CAMEL_DOUBLE_ROAST_ID, Items.DISH_WINE_PLATTER_ID, Items.DISH_SUNRISE_BANQUET_ID]
	check(state.commit_menu_plan(complex), "Eight complex dishes can populate the selected recipe view")
	planner = await open_planner(state)
	planner._category_pressed(2)
	await settle(12)
	for card: Button in planner.slot_buttons:
		if card.has_meta("dish_id"): check_recipe_card(card)
	check(planner.slot_ids.size() == 8 and planner.selected_scroll.get_h_scroll_bar().max_value <= planner.selected_scroll.size.x + 1, "Eight selected recipes fit horizontally, using vertical scrolling when needed")
	await capture("complex_menu_%d" % resolution.x)
	planner.selected_scroll.ensure_control_visible(planner.slot_buttons.back())
	await settle()
	await capture("complex_menu_bottom_%d" % resolution.x)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	AudioServer.set_bus_mute(0, true)
	var state := Progression.new()
	state.reset(50, 0, 67)
	check(state.get_menu_dish_ids() == Rules.INITIAL and state.get_menu_dish_ids().size() == 7, "Initial menu has exactly three drinks, two small plates and two mains")
	check(state.get_menu_plan_report().valid, "Initial menu passes the fixed first-day rules")
	for day in range(7):
		var needed := Rules.requirements(day)
		check(needed.mixed == [0,0,2,3,3,3,4][day] and needed.high == [0,0,0,0,1,2,2][day], "Daily targets increase progressively")
	var two_wines: Array[StringName] = [Items.DRINK_GOLD_ALE_ID, Items.DRINK_QINGMEI_WINE_ID]
	var raw := Rules.collect_raw_ingredients(two_wines)
	check(raw.size() == 2 and Items.RICE_ID in raw and Items.EGG_ID in raw, "Standalone wine counts its brewing raw material")
	var nested: Array[StringName] = [Items.DRINK_ROYAL_AGED_ID]
	check(Rules.collect_raw_ingredients(nested).size() == 3, "Complex wine includes underlying raw ingredients without drink duplicates")
	var initial_flavor := Rules.flavor(Rules.INITIAL)
	var with_dessert := Rules.INITIAL.duplicate()
	with_dessert.append(Items.DISH_SUNRISE_BANQUET_ID)
	check(Rules.flavor(with_dessert) == initial_flavor, "Unordered dessert cannot grant raw-variety or tier bonuses")
	var tier_probe: Array[StringName] = [Items.DRINK_DOUBLE_FERMENT_ID, Items.DRINK_MOON_DEW_ID]
	check(Rules.flavor(tier_probe).tier_percent == 5, "Medium and high tier bonuses add two and three percentage points")
	var all_ids := Items.get_all_dish_ids()
	state.unlock_dishes(all_ids)
	check(state.get_unlocked_dish_ids().size() == 41, "BOSS dishes never enter the configurable menu library")
	state.day_index = 1
	var changed := Rules.INITIAL.duplicate()
	changed[0] = Items.DRINK_DOUBLE_FERMENT_ID
	check(state.commit_menu_plan(changed) and state.get_menu_drink_ids().size() == 3, "An unlocked wine replaces one of the three drink slots")
	check(Items.DRINK_OASIS_WINE_ID in state.unlocked_dish_ids, "Replacing a dish does not forget its recipe")
	var snapshot := state.get_snapshot()
	var restored := Progression.new()
	restored.reset(50)
	restored.apply_snapshot(snapshot)
	check(restored.get_menu_dish_ids() == state.get_menu_dish_ids() and restored.unlocked_dish_ids == state.unlocked_dish_ids, "Snapshot independently preserves unlocked recipes and active menu")
	var invalid := changed.duplicate()
	invalid[0] = Items.DRINK_GOLD_ALE_ID
	check(not state.commit_menu_plan(invalid) and state.get_menu_dish_ids() == changed, "Duplicate recipe is rejected atomically")
	invalid = changed.duplicate()
	invalid.pop_back()
	check(not state.commit_menu_plan(invalid), "Missing required main slot cannot be saved")
	state.day_index = 6
	check(not state.commit_menu_plan(changed, true), "Strict seventh-day rule rejects a beginner-heavy menu")
	check(state.commit_menu_plan(changed, false), "Preview-stage targets do not block current release pools")
	# Real UI integration and input events, at both supported viewport sizes.
	root.size = Vector2i(1920, 1080)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop(main)
	flow = main.get_node("LevelFlowController")
	flow.set_process_input(true)
	flow.overlay_controller.transition_layer.hide()
	flow.overlay_controller.hide_toast()
	for resolution in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		print("MENU RESOLUTION: ", resolution)
		root.size = resolution
		root.content_scale_size = resolution
		state.reset(50, 0, 67)
		var planner: Node = await open_planner(state)
		check(planner.visible and planner.draft == Rules.INITIAL, "First-day planner opens the fixed menu")
		await click(planner.card_buttons[0])
		check(planner.draft == Rules.INITIAL, "First-day recipe cannot be toggled off")
		await capture("day1_%d" % resolution.x)
		state.day_index = 4
		state.unlock_dishes(all_ids)
		planner = await open_planner(state)
		var bounds: Rect2 = flow.overlay_controller.overlay_panel.get_global_rect()
		check(root.get_visible_rect().encloses(bounds), "Planner overlay stays inside viewport")
		check(bounds.encloses(planner.footer.get_global_rect()) and bounds.encloses(planner.side_panel.get_global_rect()), "Footer and selected menu fit overlay")
		check(planner.cards.columns == 2, "Library leaves room for the recipe inside every card")
		var ids: Array = planner._visible_ids()
		var offer_index: int = ids.find(Items.DRINK_DOUBLE_FERMENT_ID)
		check(offer_index >= 0, "Unlocked recipe appears in correct category")
		await click(planner.card_buttons[offer_index])
		check(planner.pending_dish == Items.DRINK_DOUBLE_FERMENT_ID and state.get_menu_dish_ids() == Rules.INITIAL, "Click asks which drink to replace, without mutating saved menu")
		await capture("replace_%d" % resolution.x)
		await tap(KEY_K)
		check(planner.pending_dish == &"" and planner.draft == Rules.INITIAL, "K cancels replacement without losing draft")
		planner.area = 1
		planner.cursor = offer_index
		await tap(KEY_SPACE)
		check(planner.pending_dish == Items.DRINK_DOUBLE_FERMENT_ID, "Space selects a recipe")
		await tap(KEY_SPACE)
		check(Items.DRINK_DOUBLE_FERMENT_ID in planner.draft and planner.draft.size() == 7, "Space confirms a same-category replacement")
		check(state.get_menu_dish_ids() == planner.draft and planner.visible, "A complete replacement is saved immediately without closing the planner")
		for slot in range(planner.slot_ids.size()):
			planner.area = 2
			planner.cursor = slot
			await tap(KEY_D)
			check(planner.area == 2, "D stays in the current menu at every slot")
		check(planner.footer.get_child_count() == 2, "Footer contains only hints and Back, without a menu confirmation button")
		planner.area = 2
		planner.cursor = 0
		await tap(KEY_D)
		check(planner.cursor == (0 if planner.compact else 1), "Right follows visible slot columns and stops at the edge")
		await tap(KEY_S)
		check(planner.cursor == 1 if planner.compact else planner.cursor == 2, "Down follows the next actual slot row")
		await click(planner.category_buttons[3])
		check(planner.category_index == 3 and planner.card_buttons.size() == 5, "Dessert category is independently selectable")
		await click(planner.card_buttons[0])
		check(planner.draft.size() == 8, "Optional dessert fills the eighth slot")
		var flavor_with: Dictionary = Rules.flavor(planner.draft)
		await click(planner.card_buttons[0])
		check(planner.draft.size() == 7 and Rules.flavor(planner.draft) == flavor_with, "Removing dessert preserves both flavor bonus components")
		await click(planner.category_buttons[1])
		await capture("day5_%d" % resolution.x)
		check(not planner.confirm_open, "Editing needs no final menu confirmation")
		await tap(KEY_K)
		check(Items.DRINK_DOUBLE_FERMENT_ID in state.get_menu_dish_ids() and state.get_menu_drink_ids().size() == 3, "K keeps the automatically saved menu")
		var group: Dictionary = preload("res://Scripts/Orders/OrderGroupDefs.gd").build_group_for_menu({"day_index": state.day_index}, state.get_menu_dish_ids(), 74)
		check(group.regular_menu_dish_ids == state.get_menu_dish_ids() and group.regular_menu_dish_ids.size() == 7, "Order generator uses the seven saved dishes rather than the unlocked library")
		check(flow.run_context.state == Context.LevelState.NIGHT_REST and not planner.visible, "K returns to playable kitchen")
		flow.input_release_guard_active = false
		planner = await open_planner(state)
		await click(planner.category_buttons[0])
		ids = planner._visible_ids()
		await click(planner.card_buttons[ids.find(Items.DRINK_DOUBLE_FERMENT_ID)])
		check(not Rules.inspect(planner.draft, planner.available, state.day_index).composition_valid, "Removing a required drink leaves an incomplete edit")
		var saved_before: Array = state.get_menu_dish_ids()
		await tap(KEY_K)
		check(state.get_menu_dish_ids() == saved_before and planner.visible, "Incomplete edit preserves the last valid menu and asks player to fill the slot")
		await click(planner.card_buttons[ids.find(Items.DRINK_DOUBLE_FERMENT_ID)])
		await tap(KEY_K)
		check(not planner.visible, "Restoring the required slot allows returning without confirmation")
		# Opening another overlay cannot retain hidden planner controls/layout.
		flow.input_release_guard_active = false
		flow._open_global_modifier_overlay(true)
		await settle()
		check(not planner.visible and flow.overlay_controller.overlay_title_label.visible and flow.overlay_controller.cards_scroll.visible, "Other overlays restore their own header and content")
		await validate_inline_recipes(state, resolution)
		flow._enter_night_rest()
		await settle()
	# Keyboard and mouse Start both require confirmation and commit the draft.
	state.reset(50, 1, 67)
	state.events.resolved = true
	state.modifiers.resolved_global_day = 7
	var planner: Node = await open_planner(state)
	await tap(KEY_L)
	check(planner.confirm_open and planner.start_after_save, "L opens menu confirmation before starting business")
	await tap(KEY_K)
	check(not planner.confirm_open and not planner.start_after_save, "Cancelling Start also clears its pending start flag")
	await click(main.start_day_button)
	check(planner.confirm_open and planner.start_after_save, "Mouse Start follows the same confirmation path")
	await tap(KEY_SPACE)
	check(not planner.visible and flow.run_context.state == Context.LevelState.ORDER_GROUP_SELECT, "Confirming Start opens difficulty selection with the saved menu")
	main.queue_free()
	await process_frame
	print("DAILY MENU PLANNER: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
