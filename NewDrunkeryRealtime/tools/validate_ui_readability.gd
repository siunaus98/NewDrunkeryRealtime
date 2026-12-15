extends SceneTree

const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
const Upgrades = preload("res://Scripts/Player/SkillUpgradeDefs.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
const Prompt = preload("res://Scripts/UI/InteractionPromptView.gd")
var failures: Array[String] = []
var checks := 0
var main: Node
var flow: Node

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(6):
		await process_frame

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func tab() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await settle()

func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless":
		return
	await settle()
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work/ui_readability"))
	check(root.get_texture().get_image().save_png("res://_artifact_work/ui_readability/%s.png" % label) == OK, "Capture " + label)

func inspect_skill_cards(selector: Node, mode: String) -> void:
	var expected := Vector2.ZERO
	for panel: Panel in selector.card_panels:
		if not panel.visible:
			continue
		if expected == Vector2.ZERO:
			expected = panel.size
		check(panel.size == expected, mode + ": all skill cards have equal sizes")
		check(flow.overlay_controller.cards_scroll.get_global_rect().encloses(panel.get_global_rect()), mode + ": card fits visible selection area")
		var description: Label = panel.find_child("SkillDescription", true, false)
		check(description != null and not description.text.is_empty(), mode + ": readable skill effect is present")
		var scroll: ScrollContainer = panel.find_child("SkillDescriptionScroll", true, false)
		check(panel.get_global_rect().encloses(scroll.get_global_rect()), mode + ": long descriptions remain inside card")
		check(panel.find_child("UpgradeCost", true, false) != null, mode + ": upgraded cost remains visible")

func _run() -> void:
	var digit := RegEx.new()
	digit.compile("[0-9%+]")
	check(Blessings.PLAIN_SUMMARIES.size() == Blessings.create_default_blessings().size(), "Every blessing has an authored plain-language summary")
	for blessing: Dictionary in Blessings.create_default_blessings():
		var text := Blessings.get_description(blessing)
		check(not text.is_empty() and digit.search(text) == null, "Blessing brief omits numeric details: " + String(blessing.title))
		check(not Blessings.get_description(blessing, true).is_empty(), "Blessing details retained")
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	stop_ticks(main)
	flow = main.get_node("LevelFlowController")
	flow.input_release_guard_active = false
	flow.day_transition_active = false
	flow.overlay_controller.set_transition_visible(false)
	check(not main.get_node("PrototypeLabel").visible, "Old world-space movement instructions are hidden")
	for node: Node in get_nodes_in_group("movable_facilities"):
		if node.get_script() == load("res://Scripts/Kitchen/TrashBin.gd"):
			check(node.find_children("*", "Label", true, false).is_empty(), "Trash bin has no overhead label")
	check(flow.run_status_hud.magic_panel.get_node("ManaIcon").texture == load("res://ArtResource/UI/mana_cost.svg"), "Mana bar uses the same icon as facility costs")
	for kind: StringName in [&"small", &"big"]:
		flow.progression_state.pending_small_skill_upgrade = false
		flow.progression_state.pending_big_skill_upgrade = false
		flow.progression_state.queue_skill_upgrade_for_completed_day(1 if kind == &"small" else 3)
		flow._enter_skill_upgrade_select(kind)
		var selector: Node = flow.skill_upgrade_select_controller
		# Deliberately combine the shortest and longest descriptions.
		selector.options = Upgrades.get_pool(kind, &"").slice(0, 3)
		selector.detailed_descriptions = false
		selector.refresh_cards()
		await settle()
		inspect_skill_cards(selector, String(kind) + " brief")
		for option: Dictionary in selector.options:
			check(digit.search(Upgrades.get_description(option)) == null, "Skill brief uses plain words without numerical clutter")
		var original: Array = selector.options.duplicate(true)
		var refreshes: int = flow.progression_state.get_skill_refreshes()
		await capture(String(kind) + "_brief")
		await tab()
		check(selector.detailed_descriptions and selector.options == original, "Actual TAB switches skill descriptions without rerolling: " + String(kind))
		check(flow.progression_state.get_skill_refreshes() == refreshes, "TAB consumes no refreshes")
		inspect_skill_cards(selector, String(kind) + " detailed")
		await capture(String(kind) + "_detailed")
		selector.options = Upgrades.get_pool(kind, &"").slice(3, 6)
		selector.refresh_cards()
		await settle()
		inspect_skill_cards(selector, String(kind) + " remaining variants")
		await capture(String(kind) + "_remaining_detailed")
		selector.description_toggle.pressed.emit()
		await settle()
		check(not selector.detailed_descriptions, "Mouse toggles back to skill brief")
		flow._close_blessing_select()
		check(not selector.description_toggle.visible, "Skill description switch is hidden after closing")
	flow._open_night_shop_overlay()
	var shop: Node = flow.night_shop_controller
	shop.move_category_selection(2)
	await settle()
	for index: int in shop._get_shop_item_indices_for_category(2):
		var item: Dictionary = shop.merchant_shop_items[index]
		if item.get("facility_group", &"") != &"magic":
			continue
		var cost: Node = shop.shop_item_panel_by_index[index].find_child("FacilityManaCost", true, false)
		check(cost != null and cost.get_node("Amount").text == str(Catalog.magic_cost(item.facility_type)), "Shop shows actual magic cost: " + String(item.title))
		var card: Panel = shop.shop_item_panel_by_index[index]
		check(card.get_global_rect().encloses(card.find_child("ProductBottom", true, false).get_global_rect()), "Cost and ownership footer fit card: " + String(item.title))
	await capture("shop_costs")
	shop.shop_scroll.scroll_vertical = roundi(shop.shop_item_list.get_node("FacilitySection_magic").position.y)
	await settle()
	await capture("shop_magic_costs")
	flow._close_night_shop_overlay()
	paused = false
	var player: Node = main.get_node("Player")
	var view: RefCounted = Prompt.new()
	view.setup(player)
	for id: StringName in [&"flyer", &"fire_furnace", &"water_dispenser", &"net_rack", &"healing_spring", &"portal", &"duplicator"]:
		var facility: Node = Catalog.create(id)
		main.add_child(facility)
		view.update_prompt(facility.get_interaction_button_prompt(player), -150, facility.get_interaction_magic_costs())
		check(view.last_prompt_actions[0].label.length() == 2, "Facility action is exactly two characters: " + String(id))
		check(view.interaction_button_prompt.get_node("ManaAmount_J").text == str(Catalog.magic_cost(id)), "Prompt cost agrees with shop and gameplay: " + String(id))
		check(view.interaction_button_prompt.get_node("ManaIcon_J").texture != null, "Prompt has a real mana icon")
		if id == &"portal":
			player.interaction_controller._set_current_interaction_target(facility)
			check(player.interaction_controller.prompt_view.last_prompt_actions[0].magic_cost == 1, "Real player interaction forwards facility costs to prompt view")
			await capture("portal_prompt")
		if id in [&"fire_furnace", &"duplicator"]:
			facility.stored = {"item_id": &"sand_potato", "payload": {}}
			view.update_prompt(facility.get_interaction_button_prompt(player), -150, facility.get_interaction_magic_costs())
			check(not view.last_prompt_actions[0].has("magic_cost") and view.last_prompt_actions[0].label == "取出", "Retrieval does not advertise a second mana payment")
		facility.queue_free()
	main.queue_free()
	await process_frame
	print("UI READABILITY: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
