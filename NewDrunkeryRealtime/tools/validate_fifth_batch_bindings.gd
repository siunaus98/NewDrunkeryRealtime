extends SceneTree

const Keys = preload("res://Scripts/Input/GameKeys.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var checks := 0
var failures: Array[String] = []
var binding: Node
var original_path: String
var original_events: Dictionary = {}
var main: Node

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message); push_error(message)
func key(code: int, pressed := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	return event
func mouse(code: int) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = code
	event.pressed = true
	return event
func settle(count := 3) -> void:
	for frame in range(count): await process_frame; await physics_frame
func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await settle()
	var up := event.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await settle()
func click(control: Control) -> void:
	var event := mouse(MOUSE_BUTTON_LEFT)
	event.position = control.get_global_rect().get_center()
	event.global_position = event.position
	root.push_input(event, true)
	await settle()
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await settle()
func labels_in(node: Node) -> String:
	var value := String(node.text) + "\n" if node is Label else ""
	if node is Button: value += String(node.text) + "\n"
	for child: Node in node.get_children(): value += labels_in(child)
	return value
func stop_ticks(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child: Node in node.get_children(): stop_ticks(child)
func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await settle(4)
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/batch5"))
	root.get_texture().get_image().save_png("res://../_artifact_work/batch5/" + name + ".png")

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	binding = Keys.manager()
	original_path = binding.save_path
	for row: Array in Keys.ENTRIES: original_events[row[0]] = InputMap.action_get_events(row[0]).duplicate(true)
	binding.save_path = "user://batch5_test_bindings.cfg"
	binding.restore_defaults(false)
	for row: Array in Keys.ENTRIES:
		check(not InputMap.action_get_events(row[0]).is_empty(), "Every configurable action starts bound: " + String(row[0]))
	check(binding.rebind(&"dash", key(KEY_SPACE), false).is_empty(), "Context-specific dash and menu-confirm can share Space")
	check(not binding.rebind(&"dash", key(KEY_J), false).is_empty() and Keys.label(&"dash") == "Space", "Conflicting binding is rejected without losing old key")
	check(not binding.rebind(&"dash", key(KEY_ESCAPE), false).is_empty(), "Escape cannot be stolen by gameplay")
	check(not binding.rebind(&"dash", mouse(MOUSE_BUTTON_WHEEL_UP), false).is_empty(), "Wheel cannot become held movement or attack binding")
	check(not binding.rebind(&"ui_confirm", key(KEY_UP), false).is_empty(), "Fixed menu arrows cannot be assigned to unrelated actions")
	var shift_result: String = binding.rebind(&"dash", key(KEY_SHIFT), false)
	check(shift_result.is_empty(), "Shift can be a standalone dash binding: " + shift_result)
	check(binding.rebind(&"pickup_drop", key(KEY_F), false).is_empty(), "Pickup rebinds to F")
	check(binding.rebind(&"interact", key(KEY_G), false).is_empty(), "Interact rebinds to G")
	check(binding.rebind(&"primary_attack", mouse(MOUSE_BUTTON_RIGHT), false).is_empty(), "Attack can use mouse right button")
	check(binding.rebind(&"move_up", key(KEY_T), false).is_empty(), "Movement can be rebound")
	check(binding.rebind(&"order_next", key(KEY_Y), false).is_empty(), "Order/category next can be rebound")
	check(binding.rebind(&"toggle_orders", key(KEY_B), false).is_empty(), "Order collapse can be rebound")
	check(binding.rebind(&"ui_confirm", key(KEY_P), false).is_empty(), "Menu confirm can be independent of dash")
	check(Keys.text("J 取放 · K 搬运 · L 转向 · BOSS · 10%") == "F 取放 · G 搬运 · 鼠右 转向 · BOSS · 10%", "Prompt substitution leaves prose and numbers intact")
	check(Adapter.decode(key(KEY_G), Context.LevelState.MENU_DISH_SELECT) == Adapter.Action.CANCEL, "Rebound interact returns in dish menu")
	check(Adapter.decode(key(KEY_K), Context.LevelState.MENU_DISH_SELECT) == Adapter.Action.NONE, "Old K no longer returns")
	check(Adapter.decode(mouse(MOUSE_BUTTON_RIGHT), Context.LevelState.BLESSING_SELECT) == Adapter.Action.REFRESH, "Rebound attack refreshes blessings")
	check(Adapter.decode(key(KEY_Y), Context.LevelState.NIGHT_SHOP) == Adapter.Action.NEXT_CATEGORY, "Rebound order-next switches shop category")
	check(Adapter.decode(key(KEY_P), Context.LevelState.MENU_DISH_SELECT) == Adapter.Action.CONFIRM and Adapter.decode(key(KEY_SPACE), Context.LevelState.MENU_DISH_SELECT) == Adapter.Action.NONE, "Dish confirmation obeys new key and rejects old Space")
	check(binding.save_bindings() == OK, "Custom profile saves")
	binding.restore_defaults(false)
	binding.load_bindings()
	check(Keys.label(&"pickup_drop") == "F" and Keys.label(&"primary_attack") == "鼠右" and Keys.label(&"dash") == "Shift", "Keyboard and mouse bindings survive reload")
	var title: Node = load("res://Scenes/Main/game_start.tscn").instantiate()
	root.add_child(title); current_scene = title
	await settle()
	title.selected_title_menu_index = 4
	title._activate_selected_title_menu_item()
	var panel: Node = title.help_settings_panel
	check(panel.visible and paused and panel.settings_tabs.size() == 2, "Title settings exposes sound and key tabs")
	check(title.find_child("TitleConfirmHint", true, false).text.contains("P"), "Title confirm hint uses current binding")
	check(binding.rebind(&"ui_confirm", key(KEY_O), false).is_empty() and title.find_child("TitleConfirmHint", true, false).text.contains("O"), "Title hint updates immediately after another binding change")
	binding.rebind(&"ui_confirm", key(KEY_P), false)
	await send(key(KEY_Y))
	check(panel.settings_tab == 1 and panel.binding_panel.visible, "Rebound category key opens key tab")
	var page: Node = panel.binding_panel
	check(page.buttons.size() == Keys.ENTRIES.size(), "Key page exposes all configurable actions")
	await click(page.buttons[8])
	check(page.capture_action == &"skill_small", "Real mouse click starts capture on the selected row")
	await settle()
	await send(key(KEY_J))
	check(Keys.label(&"skill_small") == "J" and page.capture_action == &"" and panel.visible, "Captured J changes small skill without closing settings")
	page.buttons[9].pressed.emit()
	await settle()
	await send(key(KEY_G))
	check(page.capture_action == &"skill_big" and Keys.label(&"skill_big") == "I" and page.status.text.contains("已用于"), "Conflict remains in capture and identifies occupied action")
	await send(key(KEY_ESCAPE))
	check(page.capture_action == &"" and panel.visible, "Escape cancels capture without closing settings")
	page.buttons[9].pressed.emit(); await settle()
	var repeat_key := key(KEY_Z)
	repeat_key.echo = true
	await send(repeat_key)
	check(page.capture_action == &"skill_big" and Keys.label(&"skill_big") == "I", "Held-key repeats cannot accidentally rebind")
	await send(key(KEY_ESCAPE))
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.content_scale_size = Vector2i(1920,1080)
		root.size = size
		await settle(4)
		check(page.scroll.get_global_rect().encloses(page.buttons[-1].get_global_rect()), "All nineteen bindings fit at window width " + str(size.x))
		check(root.get_visible_rect().encloses(page.defaults_button.get_global_rect()), "Reset button fits at window width " + str(size.x))
	await capture("keys_custom")
	# Mouse click is routed to GUI outside capture; it is not swallowed by
	# settings' raw keyboard navigation handler.
	await click(panel.settings_tabs[0])
	check(panel.settings_tab == 0 and panel.sliders[0].is_visible_in_tree(), "Real mouse click changes to sound tab")
	await capture("audio")
	panel.close()
	panel.open_manual()
	await settle()
	check(labels_in(panel.root).contains("Shift 冲刺") and labels_in(panel.root).contains("F 取放") and not labels_in(panel.root).contains("P 冲刺"), "Manual distinguishes rebound dash from menu confirm")
	panel.close()
	title.free(); await settle()
	set_meta("run_setup", {"tutorial":true})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	await settle(7)
	paused = false; stop_ticks(main)
	var tutorial: Node = main.get_node("TutorialController")
	var player: Node = main.get_node("Player")
	var cabinet: Node2D = main.get_node("StorageCabinetCrispSprout")
	var geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
	player.global_position = cabinet.global_position + Vector2(0, 88) - player.collision_shape.position
	player.aim_direction = Vector2.UP
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	player.set_process(true)
	await send(key(KEY_F))
	player.set_process(false)
	check(player.get_held_item_id() == &"crisp_sprout", "Rebound F picks up real ingredient stock")
	tutorial._update_objectives()
	check(tutorial.lesson_body.text.contains("F") and tutorial.lesson_body.text.contains("切台"), "Tutorial instructions use current pickup key")
	var hud: Node = main.get_node("RunStatusHud")
	hud.sync_skill_states(player)
	check(hud.action_slot_dash.key_label_text == "Shift" and hud.skill_slot_small.key_label_text == "J", "Dash and skill HUD show current keys")
	check(hud.action_slot_dash.skill_icon.texture.resource_path.ends_with("dash.svg"), "Changing key never changes dash artwork into small-skill artwork")
	binding.rebind(&"skill_big", key(KEY_Z), false)
	hud.sync_skill_states(player)
	check(hud.skill_slot_big.key_label_text == "Z", "Big-skill keycap updates even when energy value did not change")
	var view: RefCounted = player.interaction_controller.prompt_view
	view.update_prompt("J 取放 / K 搬起 / L 转向", -154)
	check(labels_in(view.interaction_button_prompt).contains("F") and labels_in(view.interaction_button_prompt).contains("鼠右"), "Interaction keycaps display rebound keyboard and mouse keys")
	await capture("gameplay_rebound")
	main._show_pause_menu()
	main._open_settings_from_pause()
	panel = main.help_settings_panel
	await settle()
	check(panel.visible and panel.settings and paused, "In-game Esc menu reaches same settings")
	panel._select_settings_tab(1)
	page = panel.binding_panel
	page.buttons[8].pressed.emit(); await settle()
	await send(mouse(MOUSE_BUTTON_MIDDLE))
	check(Keys.label(&"skill_small") == "鼠中" and panel.visible and paused, "Mouse binding capture stays inside paused settings")
	check(binding.rebind(&"interact", key(KEY_V), false).is_empty() and labels_in(panel.root).contains("Esc / V"), "Settings return hint updates after rebinding interact")
	panel.close()
	check(not paused, "Closing in-game settings restores existing return-to-game behavior")
	main._hide_pause_menu()
	check(not paused and not player.combat_controller.is_attack_button_held, "Resume does not trigger latent attack")
	player.clear_held_item()
	player.global_position = Vector2(1280, 384)
	player.aim_direction = Vector2.RIGHT
	player.window_input_focused = true
	player.input_gate.blocked_actions.clear()
	player.set_process(true)
	await send(mouse(MOUSE_BUTTON_RIGHT))
	check(player.combat_controller.attack_cooldown_remaining > 0, "Mouse attack binding performs actual player attack")
	player.set_process(false)
	# Direction selection must use the rebound movement action and label.
	tutorial.step = tutorial.FORAGE
	tutorial._reset_practice()
	await settle(); stop_ticks(main)
	var forage: Node = tutorial.forage
	forage.forage_item_ids.append(&"meat_white")
	var slots: Array = forage._get_key_slots(4)
	check(slots.any(func(slot: Dictionary) -> bool: return slot.action == &"move_up" and slot.label == "T" and slot.offset == Vector2(0,-186)), "Forage upper slot uses rebound movement key")
	player.global_position = forage.global_position + Vector2(0,80)
	forage.interact_with_player(player)
	forage._build_options()
	var option: Dictionary
	for candidate: Dictionary in forage.active_options:
		if candidate.action == &"move_up": option = candidate
	# Select a slot containing T; RNG is only about which ingredient goes there.
	if not option.is_empty():
		forage.state = forage.ForageState.SELECTING
		forage._prime_option_key_state()
		var before: int = main.get_node("StorageManager").get_stock(option.item_id)
		forage.set_process(true)
		await send(key(KEY_T))
		check(main.get_node("StorageManager").get_stock(option.item_id) > before, "Rebound T selects actual forage result")
	else: check(false, "Seed produced expected four direction selection")
	# Restore-default confirmation is local to the settings page.
	main.help_settings_panel.open_settings()
	main.help_settings_panel._select_settings_tab(1)
	await settle()
	page = main.help_settings_panel.binding_panel
	await click(page.defaults_button)
	check(Keys.label(&"pickup_drop") == "F" and page.reset_pending, "First reset click does not erase custom profile")
	await click(page.defaults_button)
	check(Keys.label(&"pickup_drop") == "J" and not page.reset_pending, "Second reset click restores defaults")
	main.help_settings_panel.close()
	main.free(); await settle()
	# A malformed profile must not empty actions or make menus inaccessible.
	var config := ConfigFile.new()
	config.set_value("bindings", "pickup_drop", [{"mouse": 4}, {"key":"invalid"}])
	config.set_value("bindings", "interact", [{"key": KEY_SPACE}])
	config.save(binding.save_path)
	binding.load_bindings()
	check(Keys.label(&"pickup_drop") == "J" and Keys.label(&"interact") == "K", "Corrupt/conflicting saved profile safely falls back to defaults")
	binding.restore_defaults(false)
	check(Keys.label(&"pickup_drop") == "J" and InputMap.action_get_events("move_up").size() == 2, "Restore defaults brings back primary and alternate movement keys")
	for action: StringName in original_events: binding._set_events(action, original_events[action])
	binding.save_path = original_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://batch5_test_bindings.cfg"))
	print("FIFTH BATCH BINDINGS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
