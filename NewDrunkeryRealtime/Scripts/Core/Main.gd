extends Node2D

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

const LevelRefs = preload("res://Scripts/Core/LevelRefs.gd")
const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const CodexController = preload("res://Scripts/UI/CodexController.gd")
const LevelFlowInputAdapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const PauseMenu = preload("res://Scripts/UI/PauseMenuController.gd")
const HelpSettingsPanel = preload("res://Scripts/UI/HelpSettingsPanel.gd")

var level_refs: LevelRefs
var prototype_map: Node2D
var player: CharacterBody2D
var order_hud: CanvasLayer
var run_setup: Dictionary = {}
var _toggle_orders_tab_was_down: bool = false
var _toggle_orders_last_frame: int = -1
var codex_controller: CodexController
var pause_menu: CanvasLayer
var pause_menu_visible: bool = false
var level_flow_controller: Node
var help_settings_panel: CanvasLayer
var start_day_button: Button
var start_day_keycap: PanelContainer
var run_effects_panel: CanvasLayer
var abandon_confirmation: CanvasLayer
var pause_hint_label: Label

func _ready() -> void:
	print("NewDrunkeryRealtime prototype booted.")
	_resolve_scene_refs()
	_build_pause_and_codex_ui()
	_build_start_day_button()
	help_settings_panel = HelpSettingsPanel.new()
	help_settings_panel.layer = 100
	help_settings_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(help_settings_panel)
	run_effects_panel = preload("res://Scripts/UI/RunEffectsPanel.gd").new()
	add_child(run_effects_panel)
	abandon_confirmation = preload("res://Scripts/UI/AbandonRunDialog.gd").new()
	abandon_confirmation.confirmed.connect(_abandon_run)
	abandon_confirmation.canceled.connect(func() -> void:
		pause_menu.input_blocked = false
		pause_menu.visible = true)
	add_child(abandon_confirmation)
	if level_flow_controller != null and level_flow_controller.progression_state != null:
		level_flow_controller.progression_state.blessings_changed.connect(_sync_codex_blessings)
		_sync_codex_blessings()
	_consume_run_setup()
	var geometry := preload("res://Scripts/Facilities/FacilityGeometry.gd").new()
	geometry.name = "FacilityGeometry"
	add_child(geometry)
	if prototype_map.has_method("get_world_bounds"):
		var world_bounds: Rect2 = prototype_map.get_world_bounds()
		player.movement_bounds = world_bounds
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.has_method("set_movement_bounds"):
				enemy.set_movement_bounds(world_bounds)
	if bool(run_setup.get("tutorial", false)):
		var tutorial := preload("res://Scripts/Tutorial/TutorialController.gd").new()
		tutorial.name = "TutorialController"
		add_child(tutorial)
		tutorial.call_deferred("setup", self)

func _input(event: InputEvent) -> void:
	if (run_effects_panel != null and run_effects_panel.visible) or (abandon_confirmation != null and abandon_confirmation.visible):
		return
	if help_settings_panel != null and help_settings_panel.visible:
		return
	# Q/E move the single-row order window by exactly one customer when the
	# current order set cannot fit. Keep this before gameplay input so the keys
	# never trigger an unrelated action while the strip is being browsed.
	if is_instance_valid(order_hud) and order_hud.has_method("handle_scroll_input") and order_hud.handle_scroll_input(event):
		get_viewport().set_input_as_handled()
		return
	if level_flow_controller != null and is_instance_valid(level_flow_controller.day_briefing) and level_flow_controller.day_briefing.visible:
		return
	if pause_menu_visible and event.is_action_pressed("interact"):
		_hide_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if codex_controller != null and codex_controller.is_open():
			return
		if _can_open_pause_menu():
			_toggle_pause_menu()
			get_viewport().set_input_as_handled()
			return
	if not get_tree().paused and LevelFlowInputAdapter.should_toggle_orders(event):
		_trigger_toggle_orders()

func _is_key_pressed(event: InputEvent, keycode: Key) -> bool:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed:
		return false
	return key_event.keycode == keycode or key_event.physical_keycode == keycode

func _process(_delta: float) -> void:
	if get_tree().paused: return
	# Tab is also used by Godot's UI focus system, so keep a narrow fallback for
	# the prototype when the action mapping does not surface as a normal press.
	var tab_is_down: bool = LevelFlowInputAdapter.is_toggle_orders_key_down()
	if tab_is_down and not _toggle_orders_tab_was_down:
		_trigger_toggle_orders()
	_toggle_orders_tab_was_down = tab_is_down

func _build_start_day_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 65
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	start_day_button = Button.new()
	start_day_button.tooltip_text = "L 开始营业"
	start_day_button.text = ""
	start_day_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	start_day_button.position = Vector2(-294, 22)
	start_day_button.size = Vector2(270, 68)
	start_day_button.add_theme_font_size_override("font_size", 30)
	start_day_button.add_theme_stylebox_override("normal", preload("res://Scripts/UI/AtelierStyle.gd").panel(true))
	start_day_button.focus_mode = Control.FOCUS_NONE
	start_day_button.pressed.connect(func() -> void:
		if _can_show_start_day_button():
			level_flow_controller._enter_order_group_select())
	start_day_button.hide()
	layer.add_child(start_day_button)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_day_button.add_child(row)
	var caption := Label.new()
	caption.text = "开始营业"
	caption.add_theme_font_size_override("font_size", 30)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(caption)
	start_day_keycap = PanelContainer.new()
	start_day_keycap.name = "StartDayKeycap"
	start_day_keycap.custom_minimum_size = Vector2(42, 38)
	start_day_keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	start_day_keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_day_keycap.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	row.add_child(start_day_keycap)
	var key := Label.new()
	key.text = "L"
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.add_theme_font_size_override("font_size", 23)
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_day_keycap.add_child(key)
	# The assembly menu pauses the scene. Sync UI independently of gameplay.
	get_tree().process_frame.connect(_sync_start_day_button)

func _can_show_start_day_button() -> bool:
	if level_flow_controller == null or bool(run_setup.get("tutorial", false)): return false
	var flow: Node = level_flow_controller
	if flow.get_current_level_state() != LevelContext.LevelState.MENU_DISH_SELECT or flow.menu_update_is_mandatory: return false
	if flow.progression_state.pending_menu_offer_kind == &"event": return false
	var menu: Node = flow.menu_dish_select_controller
	return menu != null and not menu.has_pending_selection() and not pause_menu_visible and not (help_settings_panel != null and help_settings_panel.visible)

func _sync_start_day_button() -> void:
	if start_day_button == null: return
	start_day_button.visible = _can_show_start_day_button()
	if is_instance_valid(level_flow_controller) and is_instance_valid(level_flow_controller.get("daily_menu_planner")) and level_flow_controller.daily_menu_planner.visible:
		var planner: Control = level_flow_controller.daily_menu_planner
		start_day_button.global_position = Vector2(planner.get_global_rect().end.x - start_day_button.size.x, planner.global_position.y - 4)
		start_day_button.disabled = not planner.can_start_business()
	else:
		start_day_button.position = Vector2(-294, 22)
		start_day_button.disabled = false
	(start_day_keycap.get_child(0) as Label).text = preload("res://Scripts/Input/GameKeys.gd").label(&"primary_attack")
	start_day_button.tooltip_text = preload("res://Scripts/Input/GameKeys.gd").text("L 开始营业")

func _trigger_toggle_orders() -> void:
	var current_frame: int = Engine.get_process_frames()
	if _toggle_orders_last_frame == current_frame:
		return
	_toggle_orders_last_frame = current_frame
	_try_toggle_orders()

func _try_toggle_orders() -> void:
	if player != null and player.input_gate.is_blocked(&"toggle_orders"):
		return
	if is_instance_valid(order_hud) and order_hud.has_method("can_toggle_visibility_mode") and not order_hud.can_toggle_visibility_mode():
		return
	if is_instance_valid(order_hud) and order_hud.has_method("toggle_visibility_mode"):
		order_hud.toggle_visibility_mode()
		AudioCue.play_ui(&"ui_tab")

func _resolve_scene_refs() -> void:
	level_refs = LevelRefs.find_from(self)
	if level_refs == null:
		push_warning("Main requires a LevelRefs node in the scene.")
		return
	prototype_map = level_refs.get_prototype_map() as Node2D
	player = level_refs.get_player() as CharacterBody2D
	order_hud = level_refs.get_order_hud() as CanvasLayer
	level_flow_controller = level_refs.get_level_flow_controller()

func _build_pause_and_codex_ui() -> void:
	codex_controller = CodexController.new()
	add_child(codex_controller)

	pause_menu = PauseMenu.new()
	pause_menu.layer = 80
	pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_menu.visible = false
	add_child(pause_menu)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_menu.add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.02, 0.025, 0.72)
	root.add_child(shade)

	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.size = Vector2(460, 560)
	panel.size.y = 640
	panel.position = Vector2(-230, -320)
	panel.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	root.add_child(panel)

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 28
	column.offset_top = 26
	column.offset_right = -28
	column.offset_bottom = -26
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)

	var title := Label.new()
	title.text = "暂停"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	column.add_child(title)

	var resume_button := Button.new()
	resume_button.text = "继续"
	resume_button.custom_minimum_size = Vector2(220, 52)
	resume_button.pressed.connect(_hide_pause_menu)
	column.add_child(resume_button)

	var codex_button := Button.new()
	codex_button.text = "图鉴"
	codex_button.custom_minimum_size = Vector2(220, 52)
	codex_button.pressed.connect(_open_codex_from_pause)
	column.add_child(codex_button)
	var manual_button := Button.new()
	manual_button.text = "说明书"
	manual_button.custom_minimum_size = Vector2(220, 52)
	manual_button.pressed.connect(_open_manual_from_pause)
	column.add_child(manual_button)

	var blessing_button := Button.new()
	blessing_button.text = "祝福&强化"
	blessing_button.custom_minimum_size = Vector2(220, 52)
	blessing_button.pressed.connect(_open_blessings_from_pause)
	column.add_child(blessing_button)
	var buttons: Array[Button] = [resume_button, codex_button, manual_button, blessing_button]
	var settings_button := Button.new()
	settings_button.text = "设置 · 声音与按键"
	settings_button.custom_minimum_size = Vector2(220, 52)
	settings_button.pressed.connect(_open_settings_from_pause)
	column.add_child(settings_button)
	buttons.append(settings_button)
	var abandon_button := Button.new()
	abandon_button.text = "放弃本局 · 返回主界面"
	abandon_button.custom_minimum_size = Vector2(220, 52)
	abandon_button.pressed.connect(func() -> void:
		pause_menu.input_blocked = true
		pause_menu.visible = false
		abandon_confirmation.popup_centered())
	column.add_child(abandon_button)
	buttons.append(abandon_button)
	for button: Button in buttons:
		button.add_theme_font_size_override("font_size", 24)
	pause_menu.setup(buttons)
	pause_menu.cancelled.connect(_hide_pause_menu)
	var hint := Label.new()
	pause_hint_label = hint
	hint.text = preload("res://Scripts/Input/GameKeys.gd").text("空格 / J：确认　ESC / K：返回")
	preload("res://Scripts/Input/GameKeys.gd").manager().bindings_changed.connect(_refresh_pause_keys)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	column.add_child(hint)

func _can_open_pause_menu() -> bool:
	if pause_menu_visible:
		return true
	if level_flow_controller == null or not level_flow_controller.has_method("get_current_level_state"):
		return true
	var state_value: int = int(level_flow_controller.get_current_level_state())
	return state_value in [
		LevelContext.LevelState.NIGHT_REST,
		LevelContext.LevelState.PREPARE_PHASE,
		LevelContext.LevelState.WAVE_ACTIVE,
		LevelContext.LevelState.WAVE_BREAK
	]

func _refresh_pause_keys() -> void:
	if is_instance_valid(pause_hint_label): pause_hint_label.text = preload("res://Scripts/Input/GameKeys.gd").text("空格 / J：确认　ESC / K：返回")

func _toggle_pause_menu() -> void:
	if pause_menu_visible:
		_hide_pause_menu()
	else:
		_show_pause_menu()

func _show_pause_menu() -> void:
	AudioCue.play_ui()
	if level_flow_controller != null:
		level_flow_controller.input_release_guard_active = false
	pause_menu_visible = true
	pause_menu.input_blocked = false
	if pause_menu != null:
		pause_menu.visible = true
		pause_menu.select(0)
	get_tree().paused = true

func _hide_pause_menu() -> void:
	AudioCue.play_ui(&"ui_cancel")
	pause_menu_visible = false
	if pause_menu != null:
		pause_menu.visible = false
	get_tree().paused = false
	if is_instance_valid(player):
		player.suppress_action_inputs_until_release()

func _open_codex_from_pause() -> void:
	pause_menu_visible = false
	if pause_menu != null:
		pause_menu.visible = false
	get_tree().paused = false
	if codex_controller != null:
		_sync_codex_blessings()
		codex_controller.open_codex()

func _open_blessings_from_pause() -> void:
	pause_menu_visible = false
	if pause_menu != null:
		pause_menu.visible = false
	get_tree().paused = false
	if run_effects_panel != null:
		run_effects_panel.open_effects(self)

func _abandon_run() -> void:
	get_tree().paused = false
	if get_tree().has_meta("run_setup"):
		get_tree().remove_meta("run_setup")
	get_tree().change_scene_to_file("res://Scenes/Main/game_start.tscn")

func _open_manual_from_pause() -> void:
	pause_menu_visible = false
	if pause_menu != null:
		pause_menu.visible = false
	if help_settings_panel != null:
		get_tree().paused = false
		help_settings_panel.open_manual()

func _open_settings_from_pause() -> void:
	pause_menu_visible = false
	if pause_menu != null:
		pause_menu.visible = false
	get_tree().paused = false
	if help_settings_panel != null:
		help_settings_panel.open_settings()

func _sync_codex_blessings() -> void:
	if codex_controller == null:
		return
	if level_flow_controller != null and level_flow_controller.has_method("get_owned_blessing_ids"):
		codex_controller.set_owned_blessings(level_flow_controller.get_owned_blessing_ids())
	else:
		codex_controller.set_owned_blessings([])

func _consume_run_setup() -> void:
	if get_tree() == null or not get_tree().has_meta("run_setup"):
		return
	var setup_meta: Variant = get_tree().get_meta("run_setup", {})
	get_tree().remove_meta("run_setup")
	run_setup = setup_meta if setup_meta is Dictionary else {}
	if player == null or run_setup.is_empty():
		return
	player.set_meta("run_setup", run_setup.duplicate(true))
	if run_setup.has("character_id"):
		player.select_character(StringName(run_setup.character_id))
		if StringName(run_setup.character_id) == &"vanilla":
			level_flow_controller.progression_state.small_skill_variant = &"vanilla_revelation"
			level_flow_controller.progression_state.big_skill_variant = &"vanilla_feast"
		elif StringName(run_setup.character_id) == &"nefertiti":
			level_flow_controller.progression_state.small_skill_variant = &"nefertiti_hunt"
			level_flow_controller.progression_state.big_skill_variant = &"nefertiti_slash"
	if run_setup.has("small_skill_variant"):
		player.set_small_skill_variant(StringName(run_setup.small_skill_variant))
	if run_setup.has("big_skill_variant"):
		player.set_big_skill_variant(StringName(run_setup.big_skill_variant))
	if bool(run_setup.get("start_ultimate_full", false)) and player.has_method("fill_ultimate_energy"):
		player.fill_ultimate_energy()
	if run_setup.has("character_id"):
		player.set_meta("selected_character_id", StringName(run_setup.get("character_id", &"")))
	if run_setup.has("innate_passive_id"):
		player.set_meta("innate_passive_id", StringName(run_setup.get("innate_passive_id", &"")))
