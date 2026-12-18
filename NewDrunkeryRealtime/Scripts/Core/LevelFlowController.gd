extends Node

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

const LevelFlowInputAdapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const OrderGroupDefs = preload("res://Scripts/Orders/OrderGroupDefs.gd")
const NightShopController = preload("res://Scripts/Progression/NightShopController.gd")
const OrderGroupSelectController = preload("res://Scripts/UI/OrderGroupSelectController.gd")
const BlessingSelectController = preload("res://Scripts/UI/BlessingSelectController.gd")
const SkillUpgradeSelectController = preload("res://Scripts/UI/SkillUpgradeSelectController.gd")
const RunOverlayController = preload("res://Scripts/UI/RunOverlayController.gd")
const RunHudSync = preload("res://Scripts/UI/RunHudSync.gd")
const RunSetupController = preload("res://Scripts/Core/RunSetupController.gd")
const MenuDishSelectController = preload("res://Scripts/UI/MenuDishSelectController.gd")
const NightPlanningController = preload("res://Scripts/UI/NightPlanningController.gd")
const GlobalModifierSelectController = preload("res://Scripts/UI/GlobalModifierSelectController.gd")
const NightEventController = preload("res://Scripts/Progression/NightEventController.gd")
const LevelRefs = preload("res://Scripts/Core/LevelRefs.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")
const TestItemDefs = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const MenuRequirementsQuery = preload("res://Scripts/Core/MenuRequirementsQuery.gd")
const MapMechanismDefs = preload("res://Scripts/Core/MapMechanismDefs.gd")
const SandSpiritAid = preload("res://Scripts/Enemies/SandSpiritAid.gd")
const FacilityPurchase = preload("res://Scripts/Facilities/FacilityPurchase.gd")
const CustomerArrivalController = preload("res://Scripts/Orders/CustomerArrivalController.gd")
const CustomerArrivalSchedule = preload("res://Scripts/Orders/CustomerArrivalSchedule.gd")
const CustomerArrivalTraffic = preload("res://Scripts/Orders/CustomerArrivalTraffic.gd")
const PostResultMenuFlow = preload("res://Scripts/Progression/PostResultMenuFlow.gd")
const BlessingSelectionFlow = preload("res://Scripts/Progression/BlessingSelectionFlow.gd")
const TEST_DAY_ARGUMENT_PREFIX: String = "--test-day="
const MONITOR_PLAYTEST_ARGUMENT: String = "--test-monitor"

# Temporary short days for reviewing pre-business mechanism and boss cards.
# Disable this switch to restore the normal preparation and service durations.
const BRIEFING_PREVIEW_SHORT_DAYS: bool = false
const BRIEFING_PREVIEW_PREPARE_DURATION: float = 5.0
const BRIEFING_PREVIEW_SERVICE_DURATION: float = 20.0

# Short service window for the current demo verification pass. This only
# changes the runtime copy of a selected order group; authored order data and
# the normal production duration remain unchanged.
const FAST_BUSINESS_TEST: bool = false
const FAST_BUSINESS_PREPARE_DURATION: float = 2.0
const FAST_BUSINESS_SERVICE_DURATION: float = 30.0
const FIRST_DAY_BOSS_DISABLED_PLAYTEST: bool = false
const PATIENCE_SPEED_PLAYTEST: float = 1.0
const SKILL_UPGRADE_PLAYTEST_XP: int = 1000
const SKILL_UPGRADE_PLAYTEST_TAKE_DURATION: float = 30.0

## Give the player a short planning window before the first customers arrive.
## Preparation is 60s; service is 180s, followed by the independent Boss guest.
@export var prepare_phase_duration: float = 60.0
@export var service_phase_duration: float = 180.0
@export var regular_service_duration: float = 180.0
@export var danger_threshold: int = 30
@export var danger_duration: float = 18.0
@export var wave_break_duration_default: float = 4.0
@export var blessing_select_duration: float = 30.0
# Normal new-run starting funds.
@export var starting_gold: int = 100
@export var night_starting_stock_per_item: int = 5
@export var customers_per_minute: float = 2.5
@export var magic_max: int = 10
@export var magic_regen_interval: float = 10.0
@export var support_facility_spawn_origin: Vector2 = Vector2(3136, 1664)
@export var support_facility_spawn_search_cells: int = 8
@export var menu_max_size: int = 8
@export var menu_offer_count: int = 3
@export var base_serving_counter_count: int = 3
@export var day_transition_min_duration: float = 0.3

var run_context: LevelContext
var order_groups: Array[Dictionary] = []
var prepare_time_remaining: float = 0.0
var day_time_remaining: float = 0.0
var wave_break_time_remaining: float = 0.0
var magic_current: int = 0
var magic_regen_remaining: float = 0.0
var night_magic_supply_remaining: float = 0.0
var barrel_serving_bonus: int = 0
var support_facility_aura_multiplier: float = 1.0
var magic_regen_speed_multiplier: float = 1.0

var level_refs: LevelRefs
var progression_state: RunProgressionState
var order_hud: CanvasLayer
var run_status_hud: CanvasLayer
var order_manager: Node
var storage_manager: Node
var serving_counter: Node
var battle_manager: Node
var scarab_mechanism_controller: Node
var quicksand_mechanism_controller: Node
var wind_sand_mechanism_controller: Node
var player: Node
var overlay_controller: Node
var hud_sync: RunHudSync = RunHudSync.new()
var run_setup_controller: Node
var night_shop_controller: Node
var night_planning_controller: Node
var order_group_select_controller: Node
var menu_dish_select_controller: Node
var daily_menu_planner: Control
var blessing_select_controller: Node
var skill_upgrade_select_controller: Node
var global_modifier_select_controller: Node
var night_event_controller: Node
var sand_spirit_aid: Node
var blessing_selection_flow: BlessingSelectionFlow = BlessingSelectionFlow.new()
var active_skill_upgrade_kind: StringName:
	get:
		return blessing_selection_flow.active_skill_upgrade_kind
	set(value):
		blessing_selection_flow.active_skill_upgrade_kind = value
var menu_return_state: int = LevelContext.LevelState.NIGHT_REST
var menu_update_is_mandatory: bool = false
var post_result_menu_flow: PostResultMenuFlow = PostResultMenuFlow.new()
var post_result_menu_update_step: int:
	get:
		return post_result_menu_flow.step
	set(value):
		post_result_menu_flow.step = value
var menu_previous_committed_drink: StringName:
	get:
		return post_result_menu_flow.committed_drink
	set(value):
		post_result_menu_flow.committed_drink = value
var day_transition_active: bool = false
var banquet_transition_active := false
var boss_arrival_countdown_remaining: float = -1.0
var day_transition_time_remaining: float = 0.0
var input_release_guard_active: bool = false
var test_start_day_index: int = -1
var customer_arrival_controller: CustomerArrivalController = CustomerArrivalController.new()
var customer_arrivals: CustomerArrivalSchedule:
	get:
		return customer_arrival_controller.schedule
	set(value):
		customer_arrival_controller.schedule = value
var customer_traffic: CustomerArrivalTraffic:
	get:
		return customer_arrival_controller.traffic
	set(value):
		customer_arrival_controller.traffic = value
var customer_queue_hud: CanvasLayer
var service_started: bool = false
var customer_visit: int:
	get:
		return customer_arrival_controller.visits
	set(value):
		customer_arrival_controller.visits = value
var previous_customer_dish: StringName:
	get:
		return customer_arrival_controller.previous_dish
	set(value):
		customer_arrival_controller.previous_dish = value
var tutorial_mode: bool = false
var day_briefing: CanvasLayer

func _ready() -> void:
	tutorial_mode = bool(Dictionary(get_tree().get_meta("run_setup", {})).get("tutorial", false))
	process_mode = Node.PROCESS_MODE_ALWAYS
	_resolve_scene_nodes()
	_cache_initial_loot_slots()
	_build_overlay()
	customer_queue_hud = preload("res://Scripts/UI/CustomerQueueHud.gd").new()
	add_child(customer_queue_hud)
	_connect_existing_signals()
	_initialize_persistent_progression()
	night_event_controller = NightEventController.new()
	add_child(night_event_controller)
	night_event_controller.setup(self)
	_refresh_order_groups_for_current_day()
	_enter_night_rest()

func _input(event: InputEvent) -> void:
	if is_instance_valid(day_briefing) and day_briefing.visible:
		return
	if input_release_guard_active or day_transition_active or banquet_transition_active:
		get_viewport().set_input_as_handled()
		return
	var state: int = _get_state()
	if state == LevelContext.LevelState.MENU_DISH_SELECT and event.is_action_released("ui_confirm"):
		menu_dish_select_controller.note_confirm_release()
		if is_instance_valid(daily_menu_planner): daily_menu_planner.release_confirm()
	var forge_pending: bool = state == LevelContext.LevelState.NIGHT_SHOP and night_shop_controller != null and night_shop_controller.has_method("has_pending_forge") and bool(night_shop_controller.has_pending_forge())
	var menu_read_only: bool = state == LevelContext.LevelState.MENU_DISH_SELECT and not menu_update_is_mandatory and progression_state.pending_menu_offer_ids.is_empty()
	var action: LevelFlowInputAdapter.Action = LevelFlowInputAdapter.decode(event, state, forge_pending, menu_read_only)
	if action == LevelFlowInputAdapter.Action.NONE:
		return
	match action:
		LevelFlowInputAdapter.Action.CONFIRM:
			AudioCue.play_ui(&"ui_confirm")
		LevelFlowInputAdapter.Action.CANCEL:
			AudioCue.play_ui(&"ui_cancel")
		LevelFlowInputAdapter.Action.LEFT, LevelFlowInputAdapter.Action.RIGHT, LevelFlowInputAdapter.Action.UP, LevelFlowInputAdapter.Action.DOWN:
			AudioCue.play_ui(&"ui_move")
		LevelFlowInputAdapter.Action.REFRESH:
			AudioCue.play_ui(&"ui_refresh")
		LevelFlowInputAdapter.Action.PREVIOUS_CATEGORY, LevelFlowInputAdapter.Action.NEXT_CATEGORY, LevelFlowInputAdapter.Action.TOGGLE_MENU, LevelFlowInputAdapter.Action.TOGGLE_DETAILS:
			AudioCue.play_ui(&"ui_tab")
		_:
			pass
	if LevelFlowInputAdapter.should_suppress_player_interaction(event, state):
		if player != null and player.has_method("suppress_interaction_input_for_current_frame"):
			player.suppress_interaction_input_for_current_frame()
	get_viewport().set_input_as_handled()
	_handle_flow_input_action(action)

func _handle_flow_input_action(action: LevelFlowInputAdapter.Action) -> void:
	if _get_state() == LevelContext.LevelState.RECIPE_REWARDS:
		if action == LevelFlowInputAdapter.Action.CONFIRM: overlay_controller.recipe_reward_panel.advance()
		return
	if _get_state() == LevelContext.LevelState.NIGHT_EVENT:
		night_event_controller.handle_action(action)
		return
	if _get_state() == LevelContext.LevelState.GLOBAL_MODIFIER_SELECT:
		if action == LevelFlowInputAdapter.Action.LEFT:
			global_modifier_select_controller.move_selection(-1)
		elif action == LevelFlowInputAdapter.Action.RIGHT:
			global_modifier_select_controller.move_selection(1)
		elif action == LevelFlowInputAdapter.Action.CONFIRM:
			_confirm_global_modifier()
		elif action == LevelFlowInputAdapter.Action.CANCEL and global_modifier_select_controller.mode != &"offer":
			_close_global_modifier_overlay()
		return
	if _get_state() == LevelContext.LevelState.NIGHT_SHOP:
		if action == LevelFlowInputAdapter.Action.CANCEL:
			if night_shop_controller != null and night_shop_controller.has_method("has_pending_forge") and bool(night_shop_controller.has_pending_forge()):
				return
			_close_night_shop_overlay()
			return
		if night_shop_controller != null and night_shop_controller.has_method("has_pending_forge") and bool(night_shop_controller.has_pending_forge()):
			if action == LevelFlowInputAdapter.Action.LEFT:
				night_shop_controller.move_forge_selection(-1)
				return
			if action == LevelFlowInputAdapter.Action.RIGHT:
				night_shop_controller.move_forge_selection(1)
				return
			if action == LevelFlowInputAdapter.Action.CONFIRM:
				night_shop_controller.confirm_forge_selection()
				return
			return
		if action == LevelFlowInputAdapter.Action.PREVIOUS_CATEGORY:
			if night_shop_controller != null and night_shop_controller.has_method("move_category_selection"):
				night_shop_controller.move_category_selection(-1)
			return
		if action == LevelFlowInputAdapter.Action.NEXT_CATEGORY:
			if night_shop_controller != null and night_shop_controller.has_method("move_category_selection"):
				night_shop_controller.move_category_selection(1)
			return
		if action == LevelFlowInputAdapter.Action.LEFT:
			if night_shop_controller != null and night_shop_controller.has_method("move_selection_2d"):
				night_shop_controller.move_selection_2d(-1, 0)
			return
		if action == LevelFlowInputAdapter.Action.RIGHT:
			if night_shop_controller != null and night_shop_controller.has_method("move_selection_2d"):
				night_shop_controller.move_selection_2d(1, 0)
			return
		if action == LevelFlowInputAdapter.Action.UP:
			if night_shop_controller != null and night_shop_controller.has_method("move_selection_2d"):
				night_shop_controller.move_selection_2d(0, -1)
			return
		if action == LevelFlowInputAdapter.Action.DOWN:
			if night_shop_controller != null and night_shop_controller.has_method("move_selection_2d"):
				night_shop_controller.move_selection_2d(0, 1)
			return
		if action == LevelFlowInputAdapter.Action.CONFIRM:
			if night_shop_controller != null and night_shop_controller.has_method("purchase_selected"):
				night_shop_controller.purchase_selected()
			return
		if action in [LevelFlowInputAdapter.Action.SCROLL_UP, LevelFlowInputAdapter.Action.SCROLL_DOWN]:
			if night_shop_controller != null and night_shop_controller.has_method("scroll_list"):
				night_shop_controller.scroll_list(-120 if action == LevelFlowInputAdapter.Action.SCROLL_UP else 120)
			return

	if _get_state() == LevelContext.LevelState.NIGHT_PLANNING:
		if action == LevelFlowInputAdapter.Action.CANCEL:
			_enter_night_rest()
			return
		if action == LevelFlowInputAdapter.Action.LEFT:
			if night_planning_controller != null and night_planning_controller.has_method("move_selection"):
				night_planning_controller.move_selection(-1)
			return
		if action == LevelFlowInputAdapter.Action.RIGHT:
			if night_planning_controller != null and night_planning_controller.has_method("move_selection"):
				night_planning_controller.move_selection(1)
			return
		if action == LevelFlowInputAdapter.Action.CONFIRM:
			_confirm_night_planning_action()
			return

	if _get_state() == LevelContext.LevelState.ORDER_GROUP_SELECT:
		if action == LevelFlowInputAdapter.Action.CANCEL:
			_enter_night_rest()
			return
		if action == LevelFlowInputAdapter.Action.TOGGLE_MENU:
			menu_return_state = LevelContext.LevelState.NIGHT_REST
			_open_menu_dish_overlay()
			return
		if action == LevelFlowInputAdapter.Action.LEFT:
			if order_group_select_controller != null and order_group_select_controller.has_method("move_selection"):
				order_group_select_controller.move_selection(-1)
			return
		if action == LevelFlowInputAdapter.Action.RIGHT:
			if order_group_select_controller != null and order_group_select_controller.has_method("move_selection"):
				order_group_select_controller.move_selection(1)
			return
		if action == LevelFlowInputAdapter.Action.CONFIRM:
			_confirm_selected_group()
			return

	if _get_state() == LevelContext.LevelState.MENU_DISH_SELECT:
		if is_instance_valid(daily_menu_planner) and daily_menu_planner.visible:
			if action == LevelFlowInputAdapter.Action.TOGGLE_MENU:
				daily_menu_planner.request_save(true)
				return
			daily_menu_planner.handle_action(action)
			return
		if action == LevelFlowInputAdapter.Action.PRESELECT:
			if menu_dish_select_controller != null and menu_dish_select_controller.has_method("handle_primary_action"):
				menu_dish_select_controller.handle_primary_action()
			return
		if action == LevelFlowInputAdapter.Action.REFRESH:
			return
		if action == LevelFlowInputAdapter.Action.CANCEL:
			if menu_dish_select_controller != null and menu_dish_select_controller.has_method("has_pending_selection") and bool(menu_dish_select_controller.has_pending_selection()):
				menu_dish_select_controller.cancel_pending_selection()
				return
			if menu_update_is_mandatory:
				if post_result_menu_flow.return_to_drink(progression_state, menu_offer_count):
					_open_menu_dish_overlay(true, _get_pending_menu_update_title(), _get_pending_menu_offer_header())
					return
				return
			_skip_menu_dish_offer()
			return
		if action == LevelFlowInputAdapter.Action.TOGGLE_MENU:
			if not menu_update_is_mandatory and (menu_dish_select_controller == null or not menu_dish_select_controller.has_method("has_pending_selection") or not bool(menu_dish_select_controller.has_pending_selection())):
				if progression_state != null and progression_state.has_pending_skill_upgrade():
					_enter_night_rest()
					_show_skill_upgrade_required_notice()
				else:
					_enter_order_group_select()
			return
		if action == LevelFlowInputAdapter.Action.LEFT:
			if menu_dish_select_controller != null and menu_dish_select_controller.has_method("move_selection"):
				menu_dish_select_controller.move_selection(-1)
			return
		if action == LevelFlowInputAdapter.Action.RIGHT:
			if menu_dish_select_controller != null and menu_dish_select_controller.has_method("move_selection"):
				menu_dish_select_controller.move_selection(1)
			return
		if action == LevelFlowInputAdapter.Action.UP:
			if menu_dish_select_controller != null and menu_dish_select_controller.has_method("move_replace_selection"):
				menu_dish_select_controller.move_replace_selection(-1)
			return
		if action == LevelFlowInputAdapter.Action.DOWN:
			if menu_dish_select_controller != null and menu_dish_select_controller.has_method("move_replace_selection"):
				menu_dish_select_controller.move_replace_selection(1)
			return
		if action == LevelFlowInputAdapter.Action.CONFIRM:
			_confirm_selected_menu_dish()
			return

	if _get_state() == LevelContext.LevelState.BLESSING_SELECT:
		if action == LevelFlowInputAdapter.Action.TOGGLE_DETAILS:
			if active_skill_upgrade_kind == &"":
				blessing_select_controller.toggle_description_mode()
			elif skill_upgrade_select_controller != null:
				skill_upgrade_select_controller.toggle_description_mode()
			return
		if action == LevelFlowInputAdapter.Action.CANCEL:
			_close_blessing_select()
			return
		if action == LevelFlowInputAdapter.Action.REFRESH:
			if active_skill_upgrade_kind != &"" and skill_upgrade_select_controller != null and skill_upgrade_select_controller.has_method("refresh_selected"):
				skill_upgrade_select_controller.refresh_selected()
			elif blessing_select_controller != null and blessing_select_controller.has_method("refresh_selected"):
				blessing_select_controller.refresh_selected()
			return
		if action == LevelFlowInputAdapter.Action.LEFT:
			if active_skill_upgrade_kind != &"" and skill_upgrade_select_controller != null:
				skill_upgrade_select_controller.move_selection(-1)
			elif blessing_select_controller != null and blessing_select_controller.has_method("move_selection"):
				blessing_select_controller.move_selection(-1)
			return
		if action == LevelFlowInputAdapter.Action.RIGHT:
			if active_skill_upgrade_kind != &"" and skill_upgrade_select_controller != null:
				skill_upgrade_select_controller.move_selection(1)
			elif blessing_select_controller != null and blessing_select_controller.has_method("move_selection"):
				blessing_select_controller.move_selection(1)
			return
		if action == LevelFlowInputAdapter.Action.CONFIRM:
			if active_skill_upgrade_kind != &"":
				_confirm_selected_skill_upgrade()
			else:
				_confirm_selected_blessing()
			return

	if _get_state() in [LevelContext.LevelState.LEVEL_SUCCESS, LevelContext.LevelState.LEVEL_FAILED]:
		if overlay_controller != null and overlay_controller.has_method("is_result_ready") and not overlay_controller.is_result_ready():
			return
		if action == LevelFlowInputAdapter.Action.CONFIRM:
			if run_context != null and run_context.state == LevelContext.LevelState.LEVEL_SUCCESS:
				if bool(run_context.selected_order_group.get("final_boss", false)):
					_restart_run_after_failure()
				else:
					_begin_post_result_menu_updates()
			else:
				_restart_run_after_failure()

func _process(delta: float) -> void:
	if is_instance_valid(day_briefing) and day_briefing.visible:
		return
	if night_event_controller != null and not tutorial_mode:
		night_event_controller.sync_presence()
	if input_release_guard_active:
		var runtime: Node = level_refs.get_runtime_root() if level_refs != null else null
		if runtime != null and (runtime.get("pause_menu_visible") == true or (is_instance_valid(runtime.get("help_settings_panel")) and runtime.help_settings_panel.visible) or (is_instance_valid(runtime.get("run_effects_panel")) and runtime.run_effects_panel.visible)):
			return
		input_release_guard_active = false
		get_tree().paused = false
		if overlay_controller != null and overlay_controller.has_method("set_transition_visible"):
			overlay_controller.set_transition_visible(false)
	if tutorial_mode:
		if not get_tree().paused:
			_update_magic(delta)
		_update_run_status_hud()
		return
	if day_transition_active:
		_update_day_transition(delta)
		_update_run_status_hud()
		_update_debug_label()
		return
	if run_context == null:
		_update_run_status_hud()
		_update_debug_label()
		return
	# This controller also drives paused menus. Service clocks, including
	# arrivals and queue penalties, must still pause with gameplay.
	if get_tree().paused and run_context.state in [LevelContext.LevelState.PREPARE_PHASE, LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK]:
		return
	_update_magic(delta)

	match run_context.state:
		LevelContext.LevelState.PREPARE_PHASE:
			prepare_time_remaining = maxf(prepare_time_remaining - delta, 0.0)
			day_time_remaining = maxf(day_time_remaining - delta, 0.0)
			if prepare_time_remaining <= 0.0:
				_start_wave_phase()
		LevelContext.LevelState.WAVE_ACTIVE:
			if boss_arrival_countdown_remaining >= 0.0:
				boss_arrival_countdown_remaining = maxf(boss_arrival_countdown_remaining - delta, 0.0)
				run_context.boss_arrival_countdown_remaining = boss_arrival_countdown_remaining
				if boss_arrival_countdown_remaining <= 0.0:
					boss_arrival_countdown_remaining = -1.0
					run_context.boss_arrival_countdown_remaining = -1.0
					_arrive_special_guest()
				_update_run_status_hud()
				_update_debug_label()
				return
			day_time_remaining = maxf(day_time_remaining - delta, 0.0)
			if day_time_remaining <= 0.0:
				_begin_service_closing()
				_handle_wave_order_resolution()
				if _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
					return
			if customer_arrival_controller.is_accepting_customers(order_manager, run_context, day_time_remaining):
				_tick_customer_arrivals(delta)
			# Low reputation is a warning, not a second hidden failure timer.
			# Reputation reaching zero still fails through the expiry handler.
		LevelContext.LevelState.WAVE_BREAK:
			wave_break_time_remaining = maxf(wave_break_time_remaining - delta, 0.0)
			day_time_remaining = maxf(day_time_remaining - delta, 0.0)
			if day_time_remaining <= 0.0:
				run_context.state = LevelContext.LevelState.WAVE_ACTIVE
				_begin_service_closing()
				_handle_wave_order_resolution()
				return
			if wave_break_time_remaining <= 0.0:
				_start_wave_phase()

	_update_run_status_hud()
	_update_debug_label()

func _resolve_scene_nodes() -> void:
	level_refs = LevelRefs.find_from(self)
	if level_refs == null:
		push_warning("LevelFlowController requires a LevelRefs node in the scene.")
		return
	var scene_root: Node = level_refs.get_scene_root()
	order_hud = level_refs.get_order_hud() as CanvasLayer
	order_manager = level_refs.get_order_manager()
	storage_manager = level_refs.get_storage_manager()
	serving_counter = level_refs.get_serving_counter()
	battle_manager = level_refs.get_battle_manager()
	scarab_mechanism_controller = level_refs.get_scarab_mechanism_controller()
	quicksand_mechanism_controller = level_refs.get_quicksand_mechanism_controller()
	wind_sand_mechanism_controller = level_refs.get_wind_sand_mechanism_controller()
	player = level_refs.get_player()
	run_status_hud = level_refs.get_run_status_hud() as CanvasLayer
	if run_setup_controller == null:
		run_setup_controller = RunSetupController.new()
		add_child(run_setup_controller)
	if run_setup_controller != null and run_setup_controller.has_method("set_scene_refs"):
		var station_nodes: Array[Node] = level_refs.get_station_nodes()
		run_setup_controller.set_scene_refs(scene_root, player, storage_manager, battle_manager, station_nodes)
	_apply_scene_refs_to_runtime_controllers()

func _cache_initial_loot_slots() -> void:
	if run_setup_controller != null and run_setup_controller.has_method("cache_initial_loot_slots"):
		run_setup_controller.cache_initial_loot_slots()

func _connect_existing_signals() -> void:
	if battle_manager != null and not battle_manager.boss_defeated.is_connected(_on_boss_defeated):
		battle_manager.boss_defeated.connect(_on_boss_defeated)
	if order_manager != null:
		if order_manager.has_signal("order_completed") and not order_manager.order_completed.is_connected(_on_order_completed):
			order_manager.order_completed.connect(_on_order_completed)
		if order_manager.has_signal("dessert_served") and not order_manager.dessert_served.is_connected(_on_dessert_served):
			order_manager.dessert_served.connect(_on_dessert_served)
		if order_manager.has_signal("order_expired") and not order_manager.order_expired.is_connected(_on_order_expired):
			order_manager.order_expired.connect(_on_order_expired)
		if order_manager.has_signal("orders_changed") and not order_manager.orders_changed.is_connected(_on_orders_changed):
			order_manager.orders_changed.connect(_on_orders_changed)
		if order_manager.has_signal("waiting_orders_changed") and not order_manager.waiting_orders_changed.is_connected(_on_waiting_orders_changed):
			order_manager.waiting_orders_changed.connect(_on_waiting_orders_changed)
		if order_manager.has_signal("special_guest_penalty_tick") and not order_manager.special_guest_penalty_tick.is_connected(_on_special_guest_penalty_tick):
			order_manager.special_guest_penalty_tick.connect(_on_special_guest_penalty_tick)
		if order_manager.has_signal("special_guest_completed") and not order_manager.special_guest_completed.is_connected(_on_special_guest_completed):
			order_manager.special_guest_completed.connect(_on_special_guest_completed)
	if progression_state != null and progression_state.has_signal("level_up_reached") and not progression_state.level_up_reached.is_connected(_on_level_up_reached):
		progression_state.level_up_reached.connect(_on_level_up_reached)

func _build_overlay() -> void:
	overlay_controller = RunOverlayController.new()
	add_child(overlay_controller)
	overlay_controller.build_overlay(
		Callable(self, "_on_blessing_card_mouse_entered"),
		Callable(self, "_on_blessing_card_mouse_exited"),
		Callable(self, "_on_blessing_card_gui_input"),
		5
	)

	order_group_select_controller = OrderGroupSelectController.new()
	add_child(order_group_select_controller)
	order_group_select_controller.configure_ui(
		overlay_controller.get_title_label(),
		overlay_controller.get_body_label(),
		overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_timer_label(),
		overlay_controller.get_blessing_timer_bar_frame(),
		overlay_controller.get_blessing_cards_root(),
		overlay_controller.get_blessing_card_panels(),
		overlay_controller.cards_scroll
	)
	order_group_select_controller.set_order_groups(order_groups)
	global_modifier_select_controller = GlobalModifierSelectController.new()
	add_child(global_modifier_select_controller)
	global_modifier_select_controller.configure_ui(
		overlay_controller.get_title_label(), overlay_controller.get_body_label(), overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_timer_label(), overlay_controller.get_blessing_timer_bar_frame(),
		overlay_controller.get_blessing_cards_root(), overlay_controller.get_blessing_card_panels(), overlay_controller.cards_scroll)

	menu_dish_select_controller = MenuDishSelectController.new()
	menu_dish_select_controller.confirmation_requested.connect(_confirm_selected_menu_dish)
	add_child(menu_dish_select_controller)
	menu_dish_select_controller.configure_ui(
		overlay_controller.get_title_label(),
		overlay_controller.get_body_label(),
		overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_timer_label(),
		overlay_controller.get_blessing_timer_bar_frame(),
		overlay_controller.get_blessing_cards_root(),
		overlay_controller.get_blessing_card_panels()
	)

	night_planning_controller = NightPlanningController.new()
	add_child(night_planning_controller)
	night_planning_controller.configure_ui(
		overlay_controller.get_title_label(),
		overlay_controller.get_body_label(),
		overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_timer_label(),
		overlay_controller.get_blessing_timer_bar_frame(),
		overlay_controller.get_blessing_cards_root(),
		overlay_controller.get_blessing_card_panels()
	)

	blessing_select_controller = BlessingSelectController.new()
	blessing_select_controller.refresh_permission = Callable(self, "_can_refresh_goddess_selection").bind(&"")
	add_child(blessing_select_controller)
	blessing_select_controller.configure_ui(
		overlay_controller.get_title_label(),
		overlay_controller.get_body_label(),
		overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_timer_label(),
		overlay_controller.get_blessing_timer_bar_frame(),
		overlay_controller.get_blessing_timer_bar_fill(),
		overlay_controller.get_blessing_cards_root(),
		overlay_controller.get_blessing_card_panels()
	)
	blessing_select_controller.set_duration(blessing_select_duration)
	skill_upgrade_select_controller = SkillUpgradeSelectController.new()
	skill_upgrade_select_controller.refresh_permission = Callable(self, "_can_refresh_goddess_selection")
	add_child(skill_upgrade_select_controller)
	skill_upgrade_select_controller.configure_ui(
		overlay_controller.get_title_label(),
		overlay_controller.get_body_label(),
		overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_cards_root(),
		overlay_controller.get_blessing_card_panels()
	)

	night_shop_controller = NightShopController.new()
	add_child(night_shop_controller)
	night_shop_controller.configure_ui(
		overlay_controller.get_title_label(),
		overlay_controller.get_body_label(),
		overlay_controller.get_hint_label(),
		overlay_controller.get_blessing_timer_label(),
		overlay_controller.get_blessing_timer_bar_frame(),
		overlay_controller.get_blessing_cards_root(),
		overlay_controller.get_shop_root(),
		overlay_controller.get_shop_category_tabs(),
		overlay_controller.get_shop_scroll(),
		overlay_controller.get_shop_item_list()
	)
	if night_shop_controller.has_signal("purchase_completed") and not night_shop_controller.purchase_completed.is_connected(_on_night_shop_purchase_completed):
		night_shop_controller.purchase_completed.connect(_on_night_shop_purchase_completed)
	_apply_scene_refs_to_runtime_controllers()

func _apply_scene_refs_to_runtime_controllers() -> void:
	if night_shop_controller != null and night_shop_controller.has_method("set_scene_refs"):
		night_shop_controller.set_scene_refs(player, storage_manager)
	if night_shop_controller != null and night_shop_controller.has_method("set_facility_purchase_callback"):
		night_shop_controller.set_facility_purchase_callback(Callable(self, "purchase_support_facility"))
	if night_shop_controller != null and night_shop_controller.has_method("set_kitchen_upgrade_callback"):
		night_shop_controller.set_kitchen_upgrade_callback(Callable(self, "purchase_kitchen_upgrade"))
	if night_shop_controller != null and night_shop_controller.has_method("set_attribute_forge_callback"):
		night_shop_controller.set_attribute_forge_callback(Callable(self, "apply_attribute_forge"))
	if blessing_select_controller != null and blessing_select_controller.has_method("set_progression_state"):
		blessing_select_controller.set_progression_state(progression_state)
	if skill_upgrade_select_controller != null and skill_upgrade_select_controller.has_method("set_progression_state"):
		skill_upgrade_select_controller.set_progression_state(progression_state)

func _initialize_persistent_progression() -> void:
	if progression_state == null:
		progression_state = RunProgressionState.new()
	test_start_day_index = _read_test_start_day_index()
	progression_state.reset(starting_gold, test_start_day_index if test_start_day_index >= 0 else 0)
	if is_instance_valid(player) and player.get("blessing_controller") != null: player.blessing_controller.reset_run()
	progression_state.set_menu_max_size(menu_max_size)
	if progression_state.has_signal("level_up_reached") and not progression_state.level_up_reached.is_connected(_on_level_up_reached):
		progression_state.level_up_reached.connect(_on_level_up_reached)
	if night_shop_controller != null and night_shop_controller.has_method("reset_persistent_state"):
		night_shop_controller.reset_persistent_state(progression_state)
	if blessing_select_controller != null and blessing_select_controller.has_method("set_progression_state"):
		blessing_select_controller.set_progression_state(progression_state)
	if skill_upgrade_select_controller != null and skill_upgrade_select_controller.has_method("set_progression_state"):
		skill_upgrade_select_controller.set_progression_state(progression_state)
	# Temporary second-batch event test: provide real owned blessings to trade,
	# plus XP-driven level-ups so the normal goddess selection can be tested.
	if progression_state.events.SECOND_NIGHT_PLAYTEST or progression_state.events.ALL_EVENTS_PLAYTEST:
		progression_state.add_blessing(&"blessing_001")
		progression_state.add_blessing(&"blessing_002")
		progression_state.add_xp(120)
	_sync_owned_blessings_to_player()
	_sync_skill_variants_to_player()

func _read_test_start_day_index() -> int:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		arguments = OS.get_cmdline_args()
	for argument in arguments:
		if not String(argument).begins_with(TEST_DAY_ARGUMENT_PREFIX):
			continue
		var value_text := String(argument).trim_prefix(TEST_DAY_ARGUMENT_PREFIX)
		if value_text.is_valid_int():
			# The command-line switch uses the player-facing day number (1-based),
			# while RunProgressionState stores a zero-based day index.
			return clampi(value_text.to_int() - 1, 0, 6)
	return -1

func _enter_night_rest() -> void:
	if is_instance_valid(player) and player.get("blessing_controller") != null: player.blessing_controller.end_day()
	customer_traffic.reset()
	if is_instance_valid(customer_queue_hud):
		customer_queue_hud.clear_notice()
	if run_context == null:
		run_context = LevelContext.new()
	AudioCue.play_music(&"night")
	_refresh_order_groups_for_current_day()
	run_context.state = LevelContext.LevelState.NIGHT_REST
	run_context.selected_order_group.clear()
	run_context.current_wave_index = 0
	run_context.completed_orders = 0
	run_context.failed_orders = 0
	run_context.reputation_max = 100
	run_context.reputation = 100
	run_context.danger_active = false
	run_context.danger_time_remaining = 0.0
	_refill_magic()
	prepare_time_remaining = 0.0
	wave_break_time_remaining = 0.0
	if night_shop_controller != null and night_shop_controller.has_method("clear_runtime_selection"):
		night_shop_controller.clear_runtime_selection()
	menu_return_state = LevelContext.LevelState.NIGHT_REST
	menu_update_is_mandatory = false
	post_result_menu_flow.reset()
	blessing_selection_flow.clear()
	input_release_guard_active = true
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(false)
	_set_overlay_visible(false)
	get_tree().paused = true
	if overlay_controller != null and overlay_controller.has_method("set_transition_visible"):
		overlay_controller.set_transition_visible(true)
	if order_manager != null and order_manager.has_method("clear_orders"):
		order_manager.clear_orders()
	if order_manager != null and order_manager.has_method("reset_day_tracking"):
		order_manager.reset_day_tracking()
	elif order_hud != null and order_hud.has_method("clear_current_order"):
		order_hud.clear_current_order()
	if battle_manager != null and battle_manager.has_method("reset_runtime_state"):
		battle_manager.reset_runtime_state()
	_stop_map_mechanisms()
	if run_setup_controller != null and run_setup_controller.has_method("reset_for_night"):
		var starting_stock: int = 30 if (progression_state.events.SECOND_NIGHT_PLAYTEST or progression_state.events.ALL_EVENTS_PLAYTEST) else night_starting_stock_per_item
		run_setup_controller.reset_for_night(progression_state.day_index, starting_stock)
	_sync_storage_cabinets_to_current_menu()
	_sync_kitchen_unlocks_to_current_menu()
	_sync_barrel_serving_bonus()
	_sync_support_facility_bonuses()
	var map_node := level_refs.get_prototype_map() if level_refs != null else null
	if map_node != null and map_node.has_method("refresh_environment"):
		var map_seed := int(progression_state.modifiers.run_seed) if progression_state != null else 0
		map_node.refresh_environment(map_seed, int(progression_state.day_index) if progression_state != null else 0)
	if night_event_controller != null and not tutorial_mode:
		night_event_controller.refresh_night()
	if run_status_hud != null and run_status_hud.has_method("set_status_visible"):
		run_status_hud.set_status_visible(true)
	_update_debug_label()
	if not tutorial_mode and progression_state != null and progression_state.day_index == 0 and overlay_controller != null:
		overlay_controller.show_toast("小沙：第一晚先整理厨房吧！空手 K 搬起、L 转向、K 放下。准备好后面对组合台按 K 打开菜单，再按 L 开始营业。", 12.0)

func _enter_order_group_select() -> void:
	if tutorial_mode:
		return
	if _get_state() == LevelContext.LevelState.MENU_DISH_SELECT and is_instance_valid(daily_menu_planner) and daily_menu_planner.visible:
		daily_menu_planner.request_save(true)
		return
	if night_event_controller != null and night_event_controller.blocks_next_day():
		if progression_state.pending_menu_offer_kind == &"event":
			_open_menu_dish_overlay(true, "刻碑师：选择新菜", "已付款 · 不可刷新")
		else:
			_return_from_menu_overlay()
			overlay_controller.show_toast("游商已在酒馆内等候，请先与他交谈取回本息。", 4.0)
		return
	if progression_state != null and progression_state.has_pending_skill_upgrade():
		_enter_night_rest()
		_show_skill_upgrade_required_notice()
		return
	if progression_state != null and progression_state.modifiers.needs_global_choice(progression_state.day_index):
		_open_global_modifier_overlay()
		return
	if not _validate_menu_for_business(): return
	if run_context == null:
		run_context = LevelContext.new()
	_refresh_order_groups_for_current_day()
	run_context.state = LevelContext.LevelState.ORDER_GROUP_SELECT
	run_context.selected_order_group.clear()
	run_context.completed_orders = 0
	run_context.failed_orders = 0
	run_context.current_wave_index = 0
	run_context.reputation = run_context.reputation_max
	run_context.danger_active = false
	run_context.danger_time_remaining = 0.0
	prepare_time_remaining = 0.0
	wave_break_time_remaining = 0.0
	if blessing_select_controller != null and blessing_select_controller.has_method("clear_state"):
		blessing_select_controller.clear_state()
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(true)
	get_tree().paused = true
	if order_manager != null and order_manager.has_method("clear_orders"):
		order_manager.clear_orders()
	elif order_hud != null and order_hud.has_method("clear_current_order"):
		order_hud.clear_current_order()
	if battle_manager != null and battle_manager.has_method("reset_runtime_state"):
		battle_manager.reset_runtime_state()
	if run_status_hud != null and run_status_hud.has_method("set_status_visible"):
		run_status_hud.set_status_visible(true)
	_set_overlay_visible(true)
	if order_group_select_controller != null and order_group_select_controller.has_method("prepare_for_open"):
		order_group_select_controller.prepare_for_open()
	_update_debug_label()

func _confirm_selected_group() -> void:
	if not _validate_menu_for_business(): return
	if order_group_select_controller != null and order_group_select_controller.has_method("mark_confirmed_this_frame"):
		if not bool(order_group_select_controller.mark_confirmed_this_frame()):
			return
	var active_group_index: int = _get_active_order_group_index()
	if order_groups.is_empty() or active_group_index < 0 or active_group_index >= order_groups.size():
		return

	run_context = LevelContext.new()
	progression_state.modifiers.choose_day(active_group_index, progression_state.day_index)
	var menu_group := _build_order_group_for_current_menu(order_groups[active_group_index])
	run_context.initialize(menu_group, 100)
	if run_setup_controller != null and run_setup_controller.has_method("reset_for_selected_group"):
		run_setup_controller.reset_for_selected_group(run_context)
	_sync_storage_cabinets_to_current_menu()
	_sync_kitchen_unlocks_to_current_menu()
	_sync_barrel_serving_bonus()
	_sync_support_facility_bonuses()
	_start_day_transition()

func _start_day_transition() -> void:
	day_transition_active = true
	day_transition_time_remaining = maxf(day_transition_min_duration, 0.0)
	get_tree().paused = true
	_set_blessing_overlay_visible(false)
	_set_overlay_visible(false)
	if overlay_controller != null and overlay_controller.has_method("set_transition_visible"):
		overlay_controller.set_transition_visible(true)

func _update_day_transition(delta: float) -> void:
	day_transition_time_remaining = maxf(day_transition_time_remaining - delta, 0.0)
	if day_transition_time_remaining > 0.0:
		return
	day_transition_active = false
	if overlay_controller != null and overlay_controller.has_method("set_transition_visible"):
		overlay_controller.set_transition_visible(false)
	var cards := preload("res://Scripts/Tutorial/DayBriefingDefs.gd").cards_for_day(run_context.selected_order_group, progression_state.seen_mechanism_briefings)
	if cards.is_empty():
		_enter_prepare_phase()
	else:
		day_briefing = preload("res://Scripts/UI/ReadinessCards.gd").new()
		add_child(day_briefing)
		day_briefing.card_read.connect(_on_briefing_card_read)
		day_briefing.finished.connect(_enter_prepare_phase, CONNECT_ONE_SHOT)
		day_briefing.open(cards)

func _on_briefing_card_read(card: Dictionary) -> void:
	var mechanism_id := StringName(card.get("mechanism_id", &""))
	if progression_state != null and mechanism_id != &"":
		progression_state.seen_mechanism_briefings[mechanism_id] = true

func _start_map_mechanisms(start_business: bool) -> void:
	_ensure_sand_spirit_aid()
	if start_business and scarab_mechanism_controller != null and scarab_mechanism_controller.has_method("start_business"):
		scarab_mechanism_controller.start_business()
	if quicksand_mechanism_controller != null and quicksand_mechanism_controller.has_method("start_gameplay"):
		quicksand_mechanism_controller.start_gameplay()
	if wind_sand_mechanism_controller != null and wind_sand_mechanism_controller.has_method("start_gameplay"):
		wind_sand_mechanism_controller.start_gameplay()

func _on_boss_defeated(mechanism_id: StringName) -> void:
	# Controllers stay inactive until the next day's configure_for_level().
	# Starting another wave must not undo the reward for defeating this boss.
	match mechanism_id:
		MapMechanismDefs.QUICKSAND:
			if quicksand_mechanism_controller != null:
				quicksand_mechanism_controller.stop_gameplay()
		MapMechanismDefs.SCARAB:
			if scarab_mechanism_controller != null:
				scarab_mechanism_controller.stop_business(true)
		MapMechanismDefs.SANDSTORM:
			if wind_sand_mechanism_controller != null:
				wind_sand_mechanism_controller.stop_gameplay()

func _stop_map_mechanisms() -> void:
	if is_instance_valid(sand_spirit_aid):
		sand_spirit_aid.queue_free()
	sand_spirit_aid = null
	if scarab_mechanism_controller != null and scarab_mechanism_controller.has_method("stop_business"):
		scarab_mechanism_controller.stop_business()
	if quicksand_mechanism_controller != null and quicksand_mechanism_controller.has_method("stop_gameplay"):
		quicksand_mechanism_controller.stop_gameplay()
	if wind_sand_mechanism_controller != null and wind_sand_mechanism_controller.has_method("stop_gameplay"):
		wind_sand_mechanism_controller.stop_gameplay()

func _get_prepare_duration() -> float:
	if run_context != null:
		return float(run_context.selected_order_group.get("prepare_duration", prepare_phase_duration))
	return prepare_phase_duration

func _ensure_sand_spirit_aid() -> void:
	if progression_state == null or not progression_state.events.sand_spirit_aid or not is_instance_valid(player):
		return
	if is_instance_valid(sand_spirit_aid):
		return
	sand_spirit_aid = SandSpiritAid.new()
	var runtime_root: Node = level_refs.get_runtime_root() if level_refs != null else self
	runtime_root.add_child(sand_spirit_aid)
	sand_spirit_aid.setup(player)

func _get_service_duration() -> float:
	if run_context != null:
		return float(run_context.selected_order_group.get("service_duration", service_phase_duration))
	return service_phase_duration

func _enter_prepare_phase() -> void:
	if run_context == null:
		return
	boss_arrival_countdown_remaining = -1.0
	run_context.boss_arrival_countdown_remaining = -1.0
	if not tutorial_mode and progression_state != null and progression_state.day_index == 6:
		progression_state.record_final_menu(run_context.selected_order_group.get("regular_menu_dish_ids", progression_state.get_menu_dish_ids()))
	for actor: Node in get_tree().get_nodes_in_group("player"):
		actor.skill_controller.finish_night_practice()
	AudioCue.play_music(&"boss" if bool(run_context.selected_order_group.get("final_boss", false)) or StringName(run_context.selected_order_group.get("boss_enhanced_map_mechanism_id", &"")) != &"" else &"day")
	run_context.state = LevelContext.LevelState.PREPARE_PHASE
	if not tutorial_mode:
		var popular := progression_state.freeze_popular_dishes()
		run_context.selected_order_group["popular_dish_ids"] = popular
		if is_instance_valid(run_status_hud) and is_instance_valid(run_status_hud.popular_strip):
			run_status_hud.popular_strip.present(popular)
	var cabinet_reveal := get_node_or_null("CabinetRevealController")
	if cabinet_reveal != null:
		cabinet_reveal.clear_new_cabinet_highlights()
	magic_current = maxi(int(floor(float(magic_max) * 0.5)), 0)
	magic_regen_remaining = get_effective_magic_regen_interval()
	for actor: Node in get_tree().get_nodes_in_group("player"):
		if actor.skill_controller != null:
			actor.skill_controller.ultimate_energy = 0.0
	run_context.special_guest_arrived = false
	run_context.service_closing = false
	service_started = false
	customer_arrival_controller.reset_day(float(run_context.selected_order_group.get("customers_per_minute", customers_per_minute)))
	if is_instance_valid(customer_queue_hud):
		customer_queue_hud.clear_notice()
	prepare_time_remaining = _get_prepare_duration()
	day_time_remaining = prepare_time_remaining + _get_service_duration()
	if player != null and player.has_method("begin_blessing_day"):
		player.begin_blessing_day()
	wave_break_time_remaining = 0.0
	get_tree().paused = false
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(false)
	_set_overlay_visible(false)
	if order_manager != null and order_manager.has_method("clear_orders"):
		order_manager.clear_orders()
	elif order_hud != null and order_hud.has_method("clear_current_order"):
		order_hud.clear_current_order()
	if battle_manager != null and battle_manager.has_method("enter_prepare_phase"):
		battle_manager.configure_for_order_group(run_context.selected_order_group)
		battle_manager.enter_prepare_phase()
		battle_manager.spawn_scheduled_boss()
	_start_map_mechanisms(false)
	if run_status_hud != null and run_status_hud.has_method("set_status_visible"):
		run_status_hud.set_status_visible(true)
	_update_day_clock()
	_update_debug_label()

func _start_wave_phase() -> void:
	if run_context == null:
		return
	run_context.state = LevelContext.LevelState.WAVE_ACTIVE
	if service_started:
		return
	service_started = true
	_start_map_mechanisms(true)
	if battle_manager != null and battle_manager.has_method("start_wave"):
		battle_manager.start_wave(0, {}, run_context.selected_order_group)
	_tick_customer_arrivals(0.0)

func _tick_customer_arrivals(delta: float) -> void:
	if not customer_arrival_controller.is_accepting_customers(order_manager, run_context, day_time_remaining):
		customer_traffic.close()
		return
	var events: Array[Dictionary] = customer_arrival_controller.tick(delta, order_manager, run_context, progression_state, _get_unlocked_serving_counter_count(), day_time_remaining, get_run_modifier_multiplier(&"patience"), get_run_modifier_multiplier(&"patience_decay"))
	for event: Dictionary in events:
		if event.type == &"waiting":
			AudioCue.play_sfx(&"event", -2.0)
			if is_instance_valid(customer_queue_hud):
				customer_queue_hud.announce_arrival()
		else:
			_on_customer_queue_lost(int(event.visit))
			if _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
				return
	_update_customer_queue_hud()

func _can_seat_arriving_customer() -> bool:
	return _get_flyer_slot() > 0

func _seat_arriving_customer(guest: Dictionary) -> int:
	return customer_arrival_controller.seat_customer(guest, order_manager, run_context, progression_state, _get_unlocked_serving_counter_count())

func _on_customer_queue_lost(visit: int) -> void:
	var penalty: int = ceili(preload("res://Scripts/Orders/CustomerArrivalTraffic.gd").LOST_REPUTATION * get_run_modifier_multiplier(&"reputation"))
	var protected: bool = progression_state.events.on_customer_expired(progression_state.day_index, "queue:%d:%d" % [progression_state.day_index, visit])
	if protected:
		penalty = 0
	run_context.record_order_failed({"reputation_penalty": penalty})
	AudioCue.play_sfx(&"failure", -7.0)
	if is_instance_valid(customer_queue_hud):
		customer_queue_hud.announce_loss(penalty, protected)
	if run_context.reputation <= danger_threshold:
		run_context.danger_active = true
		run_context.danger_time_remaining = danger_duration
	if run_context.reputation <= 0:
		_enter_result(false, "等位客人不断离开，声望已降到 0。")

func _update_customer_queue_hud() -> void:
	var accepting: bool = customer_arrival_controller.is_accepting_customers(order_manager, run_context, day_time_remaining)
	hud_sync.update_queue(customer_queue_hud, customer_traffic, _get_state(), day_time_remaining, tutorial_mode, accepting)

func _begin_service_closing() -> void:
	if run_context.service_closing:
		return
	if bool(run_context.selected_order_group.get("boss_special_guest", false)):
		if bool(run_context.selected_order_group.get("boss_banquet", false)):
			run_context.service_closing = true
			boss_arrival_countdown_remaining = 30.0
			run_context.boss_arrival_countdown_remaining = boss_arrival_countdown_remaining
			customer_traffic.close()
			if is_instance_valid(customer_queue_hud): customer_queue_hud.clear_notice()
			if order_manager != null: order_manager.begin_closing()
			if overlay_controller != null: overlay_controller.show_toast("营业结束 · BOSS客人将在30秒后到来，请完成现有订单", 6.0)
			_update_run_status_hud()
			return
		else:
			_arrive_special_guest()
			if order_manager != null and order_manager.special_guest_active:
				return
	if run_context.service_closing:
		return
	run_context.service_closing = true
	customer_traffic.close()
	if is_instance_valid(customer_queue_hud):
		customer_queue_hud.clear_notice()
	if order_manager != null:
		order_manager.begin_closing()
	if overlay_controller != null:
		overlay_controller.show_toast("停止迎客 · 请服务余下客人，耐心流失正在加快", 5.0)

func _arrive_special_guest() -> void:
	if run_context.special_guest_arrived or banquet_transition_active or order_manager == null:
		return
	var orders: Array = run_context.selected_order_group.get("boss_special_orders", [])
	if orders.is_empty():
		return
	if bool(run_context.selected_order_group.get("boss_banquet", false)):
		banquet_transition_active = true
		run_context.special_guest_arrived = true
		customer_traffic.close()
		var transition := preload("res://Scripts/UI/BossBanquetArrival.gd").new()
		add_child(transition)
		transition.finished.connect(_finish_banquet_arrival, CONNECT_ONE_SHOT)
		transition.present(int(orders[0].get("banquet_members", 3)), orders.size())
		return
	order_manager.add_orders(orders)
	run_context.special_guest_arrived = true

func _finish_banquet_arrival() -> void:
	banquet_transition_active = false
	order_manager.begin_banquet(run_context.selected_order_group.get("boss_special_orders", []), _get_unlocked_serving_counter_count())
	run_context.special_guest_arrived = true
	for actor: Node in get_tree().get_nodes_in_group("player"):
		if actor.has_method("suppress_action_inputs_until_release"): actor.suppress_action_inputs_until_release()
	AudioCue.play_sfx(&"boss_alert", -5.0)
	_update_day_clock()

func _on_order_completed(order_data: Dictionary) -> void:
	if run_context == null or _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
		return
	_apply_served_dish_rewards(order_data)
	run_context.record_order_completed(order_data)
	_handle_wave_order_resolution()

func _on_dessert_served(dish_data: Dictionary) -> void:
	if run_context == null or _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
		return
	_apply_served_dish_rewards(dish_data)

func _apply_served_dish_rewards(order_data: Dictionary) -> void:
	var rewarded_order := order_data.duplicate(true)
	var serving_player: Node = player
	if order_data.has("serving_player_id"):
		var actor_id := int(order_data.serving_player_id)
		serving_player = instance_from_id(actor_id) if actor_id > 0 and is_instance_id_valid(actor_id) else null
	var blessing_runtime: RefCounted = serving_player.get_blessing_controller() if is_instance_valid(serving_player) and serving_player.has_method("get_blessing_controller") else null
	if blessing_runtime != null:
		rewarded_order = blessing_runtime.on_order_completed(rewarded_order)
		if bool(order_data.get("customer_completed", true)):
			blessing_runtime.on_other_customer_completed()
	if is_instance_valid(serving_player) and serving_player.get("lucky_dice") != null and bool(order_data.get("customer_completed", false)):
		rewarded_order = serving_player.lucky_dice.on_customer_completed(rewarded_order)
	if progression_state != null:
		if bool(rewarded_order.get("flame_blessed", false)) or bool(order_data.get("flame_blessed", false)):
			if overlay_controller != null:
				overlay_controller.show_toast("火神炉 · 赐福收益生效", 1.5)
		for reward_key: StringName in [&"gold", &"xp"]:
			var reward_field := "%s_reward" % reward_key
			rewarded_order[reward_field] = roundi(float(rewarded_order.get(reward_field, 0)) * get_run_modifier_multiplier(reward_key))
		progression_state.apply_order_rewards(rewarded_order)
		if tutorial_mode:
			var tutorial := level_refs.get_runtime_root().get_node_or_null("TutorialController")
			if tutorial != null:
				tutorial.events[&"reward_gold"] = int(rewarded_order.get("gold_reward", 0))
				tutorial.events[&"reward_xp"] = int(rewarded_order.get("xp_reward", 0))
		progression_state.events.record_income(progression_state.day_index, int(rewarded_order.get("gold_reward", 0)))
		_update_run_status_hud()
		if run_status_hud != null and run_status_hud.has_method("show_service_rewards"):
			var origin: Vector2 = rewarded_order.get("reward_world_position", player.global_position + Vector2(0, -48) if is_instance_valid(player) else Vector2.ZERO)
			run_status_hud.show_service_rewards(origin, int(rewarded_order.get("gold_reward", 0)), int(rewarded_order.get("xp_reward", 0)))

func _on_orders_changed(order_list: Array) -> void:
	_update_serving_counter_target_from_orders(order_list, "get_waiting_orders")

func _on_waiting_orders_changed(order_list: Array) -> void:
	_update_serving_counter_target_from_orders(order_list, "get_active_orders")

func _update_serving_counter_target_from_orders(order_list: Array, fallback_method: StringName) -> void:
	var effective_orders: Array = order_list
	if effective_orders.is_empty():
		if order_manager == null or not order_manager.has_method(fallback_method):
			_set_order_target_slot_for_serving_counters(-1)
			return
		effective_orders = order_manager.call(fallback_method)
	if effective_orders.is_empty():
		_set_order_target_slot_for_serving_counters(-1)
		return
	var next_order: Dictionary = effective_orders[0] if effective_orders[0] is Dictionary else {}
	_set_order_target_slot_for_serving_counters(int(next_order.get("target_slot", 1)) - 1)

func _set_order_target_slot_for_serving_counters(slot_index: int) -> void:
	for counter in get_tree().get_nodes_in_group("serving_counters"):
		if counter != null and counter.has_method("set_order_target_slot"):
			counter.set_order_target_slot(slot_index)

func _on_order_expired(order_data: Dictionary) -> void:
	if run_context == null or _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
		return

	var penalized_order := order_data.duplicate(true)
	penalized_order["reputation_penalty"] = ceili(float(order_data.get("reputation_penalty", 0)) * get_run_modifier_multiplier(&"reputation"))
	# Windows are reused by different customers; the visit index distinguishes
	# them while keeping all dishes of a single visit under one protection.
	var customer_key := "%s:%s" % [order_data.get("customer_id", ""), order_data.get("day_customer_index", order_data.get("order_id", ""))]
	if not bool(order_data.get("special_guest", false)) and progression_state.events.on_customer_expired(progression_state.day_index, customer_key):
		penalized_order["reputation_penalty"] = 0
	run_context.record_order_failed(penalized_order)
	if run_context.reputation <= danger_threshold and not run_context.danger_active:
		run_context.danger_active = true
		run_context.danger_time_remaining = danger_duration

	if run_context.reputation <= 0:
		_enter_result(false, "声望已降到 0。")
		return
	if bool(order_data.get("customer_resolved", true)):
		_handle_wave_order_resolution()

func _on_special_guest_penalty_tick(amount: int) -> void:
	if run_context == null or _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
		return
	run_context.reputation = maxi(run_context.reputation - ceili(maxi(amount, 0) * get_run_modifier_multiplier(&"reputation")), 0)
	if run_context.reputation <= 0:
		_enter_result(false, "特殊客人失望，店铺声望归零。")
	else:
		_update_run_status_hud()

func _on_special_guest_completed() -> void:
	if tutorial_mode:
		return
	if run_context == null or _get_state() != LevelContext.LevelState.WAVE_ACTIVE:
		return
	_begin_service_closing()
	_handle_wave_order_resolution()

func _handle_wave_order_resolution() -> void:
	if tutorial_mode or run_context == null or _get_state() != LevelContext.LevelState.WAVE_ACTIVE or not run_context.service_closing:
		return
	if order_manager == null or not order_manager.customers.is_empty() or order_manager.has_active_order():
		return
	var boss_day := bool(run_context.selected_order_group.get("boss_special_guest", false))
	if boss_day and (not run_context.special_guest_arrived or order_manager.special_guest_active):
		return
	_enter_result(true, ("沙海宴会评审已满足，七日盛宴完成！" if bool(run_context.selected_order_group.get("final_boss", false)) else "特殊客人与其他客人均已离店，Boss 关完成。") if boss_day else "客人均已离店，营业结束。")

func _enter_wave_break() -> void:
	if run_context == null:
		return
	run_context.state = LevelContext.LevelState.WAVE_BREAK
	var selected_group: Dictionary = run_context.selected_order_group
	wave_break_time_remaining = float(selected_group.get("wave_break_duration", wave_break_duration_default))
	if battle_manager != null and battle_manager.has_method("end_wave"):
		battle_manager.end_wave()

func _create_pending_menu_dish_offer() -> void:
	if progression_state == null:
		return
	progression_state.set_menu_max_size(menu_max_size)
	if not progression_state.has_pending_menu_offer():
		progression_state.create_next_non_drink_offer(menu_offer_count)

func _open_menu_dish_overlay(is_mandatory_update: bool = false, title_text: String = "夜间菜单", offer_header_text: String = "可加入的新菜") -> void:
	if run_context == null or progression_state == null:
		return
	menu_update_is_mandatory = is_mandatory_update
	run_context.state = LevelContext.LevelState.MENU_DISH_SELECT
	get_tree().paused = true
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(true)
	_set_overlay_visible(true)
	if not progression_state.has_pending_menu_offer():
		_open_daily_menu_planner()
		return
	if is_instance_valid(daily_menu_planner): daily_menu_planner.hide()
	overlay_controller.overlay_title_label.show()
	overlay_controller.overlay_hint_label.show()
	overlay_controller.cards_scroll.show()
	if menu_dish_select_controller != null and menu_dish_select_controller.has_method("prepare_for_open"):
		var current_menu_ids := progression_state.get_menu_dish_ids()
		var is_event: bool = progression_state.pending_menu_offer_kind == &"event"
		var old_index: int = current_menu_ids.find(progression_state.event_menu_target) if is_event else progression_state.pending_menu_replace_index
		# Ordinary offers unlock a recipe; events already specify their target.
		var needs_replacement := false
		menu_dish_select_controller.prepare_for_open(
			progression_state.pending_menu_offer_ids.duplicate(),
			current_menu_ids,
			menu_max_size,
			old_index,
			needs_replacement,
			menu_update_is_mandatory,
			title_text,
			offer_header_text
		)
		menu_dish_select_controller.set_refresh_status(progression_state.menu_refreshes, is_event, TestItemDefs.get_item_display_name(progression_state.event_menu_target) if is_event else "")
		if not is_event:
			menu_dish_select_controller.overlay_body_label.text = "解锁后可在组合台搭配菜单"
		overlay_controller.set_menu_layout()
		overlay_controller.debug_label.visible = not is_event and OS.get_cmdline_user_args().has("--debug-ui")
		if is_event:
			overlay_controller.hide_toast()
	if overlay_controller != null and overlay_controller.has_method("set_debug_text"):
		overlay_controller.set_debug_text("Menu book")

func _open_daily_menu_planner() -> void:
	menu_dish_select_controller.dismiss_confirmation()
	menu_dish_select_controller.offer_dish_ids.clear()
	menu_dish_select_controller.pending_offer_index = -1
	menu_dish_select_controller.pending_replace_index = -2
	menu_dish_select_controller.confirm_needs_release = false
	menu_dish_select_controller.replacement_dish_ids.clear()
	menu_update_is_mandatory = false
	if not is_instance_valid(daily_menu_planner):
		daily_menu_planner = preload("res://Scripts/UI/DailyMenuPlanner.gd").new()
		overlay_controller.overlay_content.add_child(daily_menu_planner)
		daily_menu_planner.saved.connect(_save_daily_menu)
		daily_menu_planner.menu_changed.connect(_update_daily_menu)
		daily_menu_planner.cancelled.connect(_return_from_menu_overlay)
	overlay_controller.set_menu_layout()
	overlay_controller.overlay_panel.offset_left = 48
	overlay_controller.overlay_panel.offset_right = -48
	overlay_controller.overlay_panel.offset_top = 44
	overlay_controller.overlay_panel.offset_bottom = -44
	overlay_controller.overlay_title_label.hide()
	overlay_controller.overlay_body_label.hide()
	overlay_controller.overlay_hint_label.hide()
	overlay_controller.blessing_timer_label.hide()
	overlay_controller.blessing_timer_bar_frame.hide()
	overlay_controller.cards_scroll.hide()
	overlay_controller.debug_label.hide()
	daily_menu_planner.open(progression_state, _get_daily_boss_mechanism_id())

func _get_daily_boss_mechanism_id() -> StringName:
	if tutorial_mode or progression_state == null: return &""
	if OS.get_cmdline_user_args().has(MONITOR_PLAYTEST_ARGUMENT) or progression_state.day_index == 6:
		return &"monitor"
	if FIRST_DAY_BOSS_DISABLED_PLAYTEST and progression_state.day_index == 0:
		return &""
	var event_multiday_test: bool = (progression_state.events.SECOND_NIGHT_PLAYTEST or progression_state.events.ALL_EVENTS_PLAYTEST) and progression_state.day_index <= 4
	if event_multiday_test: return &""
	return progression_state.get_boss_enhanced_map_mechanism_id()

func _update_daily_menu(ids: Array[StringName]) -> void:
	if not progression_state.commit_menu_plan(ids): return
	_update_run_status_hud()
	_sync_storage_cabinets_to_current_menu()
	_sync_kitchen_unlocks_to_current_menu()

func _save_daily_menu(ids: Array[StringName], start_requested: bool = false) -> void:
	if not progression_state.commit_menu_plan(ids, start_requested): return
	_update_run_status_hud()
	daily_menu_planner.hide()
	_sync_storage_cabinets_to_current_menu()
	_sync_kitchen_unlocks_to_current_menu()
	if start_requested:
		_enter_order_group_select()
	else:
		_return_from_menu_overlay()

func _validate_menu_for_business() -> bool:
	if tutorial_mode: return true
	if progression_state != null and progression_state.get_menu_plan_report().valid: return true
	menu_return_state = LevelContext.LevelState.NIGHT_REST
	_open_menu_dish_overlay()
	return false

func _open_night_planning_overlay() -> void:
	if run_context == null:
		return
	run_context.state = LevelContext.LevelState.NIGHT_PLANNING
	get_tree().paused = true
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(true)
	_set_overlay_visible(true)
	if night_planning_controller != null and night_planning_controller.has_method("prepare_for_open"):
		var menu_dish_ids: Array[StringName] = progression_state.get_menu_dish_ids() if progression_state != null else [TestItemDefs.DISH_RED_ID]
		night_planning_controller.prepare_for_open(menu_dish_ids)
	_update_debug_label()

func _confirm_night_planning_action() -> void:
	if night_planning_controller == null:
		return
	if night_planning_controller.has_method("mark_confirmed_this_frame"):
		if not bool(night_planning_controller.mark_confirmed_this_frame()):
			return
	var active_action := int(night_planning_controller.get_active_action()) if night_planning_controller.has_method("get_active_action") else 0
	match active_action:
		NightPlanningController.PlanningAction.VIEW_MENU:
			menu_return_state = LevelContext.LevelState.NIGHT_PLANNING
			_open_menu_dish_overlay()
		NightPlanningController.PlanningAction.START_DAY:
			if progression_state != null and progression_state.has_pending_skill_upgrade():
				_enter_night_rest()
				_show_skill_upgrade_required_notice()
				return
			_enter_order_group_select()
		NightPlanningController.PlanningAction.VIEW_MODIFIERS:
			_open_global_modifier_overlay(true)

func _confirm_selected_menu_dish() -> void:
	if progression_state == null or menu_dish_select_controller == null:
		_enter_night_rest()
		return
	if menu_dish_select_controller.has_method("mark_confirmed_this_frame"):
		if not bool(menu_dish_select_controller.mark_confirmed_this_frame()):
			return
	var action_result: Dictionary = {}
	if menu_dish_select_controller.has_method("handle_confirm_action"):
		action_result = menu_dish_select_controller.handle_confirm_action()
	if not bool(action_result.get("commit", false)):
		return
	var offer_index := int(action_result.get("offer_index", -1))
	var replace_index := int(action_result.get("replace_index", -1))
	if offer_index < 0:
		return
	var event_exchange: bool = progression_state.pending_menu_offer_kind == &"event"
	if not post_result_menu_flow.choose_offer(progression_state, offer_index, replace_index, menu_update_is_mandatory):
		return
	_sync_storage_cabinets_to_current_menu()
	_sync_kitchen_unlocks_to_current_menu()
	if event_exchange:
		night_event_controller.finish_menu_exchange()
		return
	if menu_update_is_mandatory:
		if _open_next_post_result_menu_update():
			return
		_enter_night_rest()
		return
	_open_menu_dish_overlay(false)

func _skip_menu_dish_offer() -> void:
	_return_from_menu_overlay()

func _open_global_modifier_overlay(history_only: bool = false) -> void:
	progression_state.modifiers.ensure_offers(progression_state.day_index)
	run_context.state = LevelContext.LevelState.GLOBAL_MODIFIER_SELECT
	get_tree().paused = true
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(true)
	_set_overlay_visible(true)
	if history_only:
		overlay_controller.ensure_card_count(maxi(3, progression_state.modifiers.global_history.size()))
		global_modifier_select_controller.show_history(progression_state.modifiers.global_history)
	else:
		global_modifier_select_controller.open_offers(progression_state.modifiers.global_choices)

func _confirm_global_modifier() -> void:
	if not global_modifier_select_controller.mark_confirmed_this_frame():
		return
	if global_modifier_select_controller.mode != &"offer":
		_close_global_modifier_overlay()
		return
	var index: int = global_modifier_select_controller.get_active_group_index()
	var pair := progression_state.modifiers.choose_global(index, progression_state.day_index)
	if pair.is_empty():
		return
	global_modifier_select_controller.show_reveal(pair)
	global_modifier_select_controller.last_confirm_frame = Engine.get_process_frames()

func _close_global_modifier_overlay() -> void:
	if global_modifier_select_controller.mode == &"history":
		_open_night_planning_overlay()
	else:
		_enter_night_rest()

func get_run_modifier_multiplier(key: StringName) -> float:
	if progression_state == null:
		return 1.0
	var include_day := _get_state() in [LevelContext.LevelState.PREPARE_PHASE, LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK]
	var result: float = progression_state.modifiers.multiplier(key, progression_state.day_index, include_day)
	result += progression_state.events.get_event_multiplier(key, progression_state.day_index, include_day) - 1.0
	return result

func is_patience_speed_playtest_active() -> bool:
	return PATIENCE_SPEED_PLAYTEST > 1.0 and progression_state != null and progression_state.events.INITIAL_NIGHT_PLAYTEST and progression_state.day_index == 0

func get_patience_speed_playtest_multiplier() -> float:
	return PATIENCE_SPEED_PLAYTEST if is_patience_speed_playtest_active() else 1.0

func _return_from_menu_overlay() -> void:
	menu_update_is_mandatory = false
	match menu_return_state:
		LevelContext.LevelState.NIGHT_PLANNING:
			_open_night_planning_overlay()
		_:
			_enter_night_rest()

func _enter_result(success: bool, message: String) -> void:
	if _get_state() in [LevelContext.LevelState.LEVEL_SUCCESS, LevelContext.LevelState.LEVEL_FAILED]:
		return
	input_release_guard_active = false
	if is_instance_valid(player):
		player.suppress_action_inputs_until_release()
	AudioCue.play_sfx(&"success" if success else &"failure", -2.0)
	AudioCue.play_music_once(&"success" if success else &"end")
	if run_context != null:
		if success and progression_state != null:
			progression_state.add_gold(progression_state.events.settle_wager(progression_state.day_index))
			progression_state.modifiers.settle_success(progression_state.day_index)
			progression_state.queue_skill_upgrade_for_completed_day(progression_state.day_index)
			progression_state.grant_completed_day_blessing_refresh(progression_state.day_index)
			var blessing_runtime: RefCounted = player.get_blessing_controller() if player != null and player.has_method("get_blessing_controller") else null
			if blessing_runtime != null:
				progression_state.add_gold(blessing_runtime.get_end_of_day_gold(magic_current))
		_sync_progression_from_run_context(success and not bool(run_context.selected_order_group.get("final_boss", false)))
		if success and not bool(run_context.selected_order_group.get("final_boss", false)):
			progression_state.grant_daily_menu_rewards(progression_state.day_index)
		customer_traffic.close()
		if is_instance_valid(customer_queue_hud):
			customer_queue_hud.clear_notice()
		run_context.state = LevelContext.LevelState.LEVEL_SUCCESS if success else LevelContext.LevelState.LEVEL_FAILED
	get_tree().paused = true
	if run_status_hud != null and run_status_hud.has_method("set_status_visible"):
		run_status_hud.set_status_visible(false)
	if battle_manager != null and battle_manager.has_method("end_level"):
		battle_manager.end_level()
	_stop_map_mechanisms()
	if success:
		_return_player_to_kitchen.call_deferred()
	if overlay_controller != null and overlay_controller.has_method("show_result"):
		overlay_controller.show_result(success, message, run_context, progression_state, progression_state.events.pending_notice)
		progression_state.events.pending_notice = ""
	_update_debug_label()

func _return_player_to_kitchen() -> void:
	if not is_instance_valid(player):
		return
	if player.is_carrying_facility():
		player.facility_carry_controller.cancel_carry()
	# end_level removes enemies and carry cancellation restores fixture bodies.
	# Wait for both to reach the physics server before choosing a landing.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(player):
		return
	var map: Node = level_refs.get_prototype_map() if level_refs != null else null
	if map == null:
		return
	var bounds: Rect2 = map.get_region_bounds(&"kitchen")
	var landing := preload("res://Scripts/Player/SafePlayerLanding.gd").find(player, bounds, bounds.get_center())
	if landing != Vector2.INF:
		player.teleport_to_safe_position(landing)
	else:
		push_error("No safe kitchen landing after business ended")

func _restart_run_after_failure() -> void:
	# A failed run must not leave the player in the previous run's night state.
	# Returning to the title creates a fresh LevelFlowController and therefore
	# clears customers, orders, bosses, map mechanisms, temporary stock and day
	# progression while leaving the successful-run night flow unchanged.
	get_tree().paused = false
	day_transition_active = false
	input_release_guard_active = false
	if overlay_controller != null and overlay_controller.has_method("set_transition_visible"):
		overlay_controller.set_transition_visible(false)
	get_tree().change_scene_to_file("res://Scenes/Main/game_start.tscn")

func _begin_post_result_menu_updates() -> void:
	post_result_menu_flow.begin()
	if _open_next_post_result_menu_update():
		return
	_enter_night_rest()

func _open_next_post_result_menu_update() -> bool:
	match post_result_menu_flow.advance(progression_state, menu_offer_count):
		PostResultMenuFlow.Next.REWARDS:
			_set_overlay_layout_mode(true)
			_set_blessing_overlay_visible(false)
			_set_overlay_visible(true)
			overlay_controller.overlay_panel.hide()
			var panel: Control = overlay_controller.recipe_reward_panel
			if not panel.continued.is_connected(_continue_recipe_rewards): panel.continued.connect(_continue_recipe_rewards)
			run_context.state = LevelContext.LevelState.RECIPE_REWARDS
			panel.present(progression_state.get_daily_menu_rewards(progression_state.day_index))
			get_tree().paused = true
			return true
		PostResultMenuFlow.Next.MENU:
			_open_menu_dish_overlay(true, _get_pending_menu_update_title(), _get_pending_menu_offer_header())
			return true
		PostResultMenuFlow.Next.GLOBAL_MODIFIER:
			_open_global_modifier_overlay()
			return true
	return false

func _get_pending_menu_update_title() -> String:
	return post_result_menu_flow.get_title(progression_state)

func _continue_recipe_rewards() -> void:
	if not _open_next_post_result_menu_update(): _enter_night_rest()

func _get_pending_menu_offer_header() -> String:
	return post_result_menu_flow.get_offer_header(progression_state)

func _on_level_up_reached(new_level: int) -> void:
	if new_level % 2 == 0:
		add_magic_capacity_bonus(1, 1)
	if progression_state != null:
		progression_state.add_blessing_points(1)
	_update_run_status_hud()

func _can_refresh_goddess_selection(kind: StringName) -> bool:
	return _get_state() == LevelContext.LevelState.BLESSING_SELECT and active_skill_upgrade_kind == kind

func _enter_blessing_select() -> void:
	if progression_state != null and progression_state.has_pending_skill_upgrade():
		_enter_skill_upgrade_select(progression_state.get_pending_skill_upgrade_kind())
		return
	if not blessing_selection_flow.begin_blessings(run_context, progression_state):
		return

	run_context.state = LevelContext.LevelState.BLESSING_SELECT
	get_tree().paused = true
	_set_overlay_visible(true)
	_set_blessing_overlay_visible(true)
	_set_overlay_layout_mode(true)
	if blessing_select_controller != null and blessing_select_controller.has_method("enter_selection"):
		blessing_select_controller.enter_selection()
		if blessing_select_controller.has_method("get_selected_blessing") and blessing_select_controller.get_selected_blessing().is_empty():
			_close_blessing_select()
			return
	_update_debug_label()

func _confirm_selected_blessing() -> void:
	var blessing_data: Dictionary = {}
	if blessing_select_controller != null and blessing_select_controller.has_method("confirm_selection"):
		blessing_data = blessing_select_controller.confirm_selection()
	if blessing_data.is_empty():
		return
	if not blessing_selection_flow.confirm_blessing(blessing_data, progression_state, player):
		return
	AudioCue.play_sfx(&"upgrade", -2.0)

	if blessing_select_controller != null and blessing_select_controller.has_method("clear_state"):
		blessing_select_controller.clear_state()
	_update_run_status_hud()

	if progression_state.get_blessing_points() > 0:
		_enter_blessing_select()
		return

	_close_blessing_select()

func _enter_skill_upgrade_select(upgrade_kind: StringName) -> void:
	if skill_upgrade_select_controller == null or not blessing_selection_flow.begin_skill_upgrade(run_context, progression_state, upgrade_kind):
		return
	if overlay_controller != null:
		overlay_controller.hide_toast()
	run_context.state = LevelContext.LevelState.BLESSING_SELECT
	get_tree().paused = true
	_set_overlay_visible(true)
	# The selector reveals its cards; skill upgrades have no countdown widgets.
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(true)
	skill_upgrade_select_controller.enter_selection(upgrade_kind)
	_update_debug_label()

func _show_skill_upgrade_required_notice() -> void:
	if overlay_controller != null:
		if overlay_controller.has_method("show_toast"):
			overlay_controller.show_toast("请先前往女神像选择技能升级。")

func _confirm_selected_skill_upgrade() -> void:
	if skill_upgrade_select_controller == null or progression_state == null:
		return
	var data: Dictionary = skill_upgrade_select_controller.confirm_selection()
	if data.is_empty():
		return
	var result: Dictionary = blessing_selection_flow.confirm_skill_upgrade(data, progression_state, player)
	if result.is_empty():
		return
	AudioCue.play_sfx(&"upgrade", 0.0)
	skill_upgrade_select_controller.clear_state()
	_close_blessing_select()

func _close_blessing_select() -> void:
	if run_context == null:
		return
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(false)
	_set_overlay_visible(false)
	blessing_selection_flow.clear()
	run_context.state = LevelContext.LevelState.NIGHT_REST
	get_tree().paused = false
	_update_debug_label()

func _on_blessing_card_mouse_entered(card_index: int) -> void:
	AudioCue.play_ui(&"ui_move")
	if _get_state() == LevelContext.LevelState.GLOBAL_MODIFIER_SELECT:
		global_modifier_select_controller.handle_mouse_enter(card_index)
		return
	if _get_state() == LevelContext.LevelState.BLESSING_SELECT:
		if active_skill_upgrade_kind != &"" and skill_upgrade_select_controller != null:
			skill_upgrade_select_controller.handle_mouse_enter(card_index)
		elif blessing_select_controller != null and blessing_select_controller.has_method("handle_mouse_enter"):
			blessing_select_controller.handle_mouse_enter(card_index)
		return

	if _get_state() == LevelContext.LevelState.MENU_DISH_SELECT:
		if menu_dish_select_controller != null and menu_dish_select_controller.has_method("handle_mouse_enter"):
			menu_dish_select_controller.handle_mouse_enter(card_index)
		return

	if _get_state() == LevelContext.LevelState.NIGHT_PLANNING:
		if night_planning_controller != null and night_planning_controller.has_method("handle_mouse_enter"):
			night_planning_controller.handle_mouse_enter(card_index)
		return

	if _get_state() == LevelContext.LevelState.ORDER_GROUP_SELECT:
		if order_group_select_controller != null and order_group_select_controller.has_method("handle_mouse_enter"):
			order_group_select_controller.handle_mouse_enter(card_index)

func _on_blessing_card_mouse_exited(card_index: int) -> void:
	if _get_state() == LevelContext.LevelState.GLOBAL_MODIFIER_SELECT:
		global_modifier_select_controller.handle_mouse_exit(card_index)
		return
	if _get_state() == LevelContext.LevelState.ORDER_GROUP_SELECT and order_group_select_controller != null and order_group_select_controller.has_method("handle_mouse_exit"):
		order_group_select_controller.handle_mouse_exit(card_index)
		return
	if _get_state() == LevelContext.LevelState.NIGHT_PLANNING and night_planning_controller != null and night_planning_controller.has_method("handle_mouse_exit"):
		night_planning_controller.handle_mouse_exit(card_index)

func _on_blessing_card_gui_input(event: InputEvent, card_index: int) -> void:
	if event is not InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	AudioCue.play_ui()
	if _get_state() == LevelContext.LevelState.GLOBAL_MODIFIER_SELECT:
		if global_modifier_select_controller.handle_click(card_index) >= 0:
			_confirm_global_modifier()
		return

	if _get_state() == LevelContext.LevelState.NIGHT_SHOP and night_shop_controller != null and night_shop_controller.has_method("has_pending_forge") and bool(night_shop_controller.has_pending_forge()):
		night_shop_controller.confirm_forge_selection(card_index)
		return

	if _get_state() == LevelContext.LevelState.BLESSING_SELECT:
		if active_skill_upgrade_kind != &"" and skill_upgrade_select_controller != null:
			if not skill_upgrade_select_controller.handle_click(card_index).is_empty():
				_confirm_selected_skill_upgrade()
		elif blessing_select_controller != null and blessing_select_controller.has_method("handle_click"):
			if not blessing_select_controller.handle_click(card_index).is_empty():
				_confirm_selected_blessing()
		return

	if _get_state() == LevelContext.LevelState.ORDER_GROUP_SELECT:
		if order_group_select_controller != null and order_group_select_controller.has_method("handle_click"):
			if int(order_group_select_controller.handle_click(card_index)) >= 0:
				_confirm_selected_group()
		return

	if _get_state() == LevelContext.LevelState.MENU_DISH_SELECT:
		if menu_dish_select_controller != null and menu_dish_select_controller.has_method("handle_click"):
			if int(menu_dish_select_controller.handle_click(card_index)) >= 0:
				menu_dish_select_controller.handle_primary_action()
		return

	if _get_state() == LevelContext.LevelState.NIGHT_PLANNING:
		if night_planning_controller != null and night_planning_controller.has_method("handle_click"):
			if int(night_planning_controller.handle_click(card_index)) >= 0:
				_confirm_night_planning_action()

func _set_blessing_overlay_visible(visible: bool) -> void:
	if overlay_controller != null and overlay_controller.has_method("set_blessing_overlay_visible"):
		overlay_controller.set_blessing_overlay_visible(visible)

func _set_overlay_layout_mode(is_blessing_layout: bool) -> void:
	if is_instance_valid(daily_menu_planner):
		daily_menu_planner.hide()
		daily_menu_planner._cancel_confirmation()
	if menu_dish_select_controller != null:
		menu_dish_select_controller.dismiss_confirmation()
	if blessing_select_controller != null:
		blessing_select_controller.set_description_toggle_visible(false)
	if skill_upgrade_select_controller != null:
		skill_upgrade_select_controller.set_description_toggle_visible(false)
	if overlay_controller != null and overlay_controller.has_method("set_layout_mode"):
		overlay_controller.overlay_title_label.show()
		overlay_controller.overlay_hint_label.show()
		overlay_controller.set_layout_mode(is_blessing_layout)

func _set_overlay_visible(visible: bool) -> void:
	if overlay_controller != null and overlay_controller.has_method("set_overlay_visible"):
		overlay_controller.set_overlay_visible(visible)

func handle_night_rest_interaction(interaction_type: StringName) -> void:
	if not is_night_rest_active():
		return

	match interaction_type:
		&"merchant":
			_open_night_shop_overlay()
		&"menu_book":
			menu_return_state = LevelContext.LevelState.NIGHT_REST
			_open_menu_dish_overlay()
		&"task_book":
			menu_return_state = LevelContext.LevelState.NIGHT_REST
			_open_menu_dish_overlay()
		&"blessing_statue":
			# Skill upgrades have priority over ordinary blessing points. This keeps
			# the statue from opening the wrong selection screen when both are ready.
			if progression_state != null and progression_state.has_pending_skill_upgrade():
				_enter_skill_upgrade_select(progression_state.get_pending_skill_upgrade_kind())
			else:
				_enter_blessing_select()

func apply_attribute_forge(option: Dictionary) -> bool:
	if player != null and player.has_method("apply_forged_attribute"):
		player.apply_forged_attribute(option)
		return true
	return false

func get_blessing_points() -> int:
	return progression_state.get_blessing_points() if progression_state != null else 0

func get_owned_blessing_ids() -> Array[StringName]:
	if progression_state == null or not progression_state.has_method("get_owned_blessing_ids"):
		return []
	return progression_state.get_owned_blessing_ids()

func is_night_rest_active() -> bool:
	return run_context != null and run_context.state == LevelContext.LevelState.NIGHT_REST

func should_show_night_rest_objects() -> bool:
	if run_context == null:
		return false
	return run_context.state in [LevelContext.LevelState.NIGHT_REST, LevelContext.LevelState.NIGHT_SHOP]

func _open_night_shop_overlay() -> void:
	if run_context == null:
		return
	run_context.state = LevelContext.LevelState.NIGHT_SHOP
	get_tree().paused = true
	_set_blessing_overlay_visible(false)
	_set_overlay_layout_mode(true)
	overlay_controller.set_shop_layout()
	_set_overlay_visible(true)
	if night_shop_controller != null and night_shop_controller.has_method("prepare_for_open"):
		night_shop_controller.prepare_for_open(progression_state)
	_update_debug_label()

func _close_night_shop_overlay() -> void:
	if run_context == null:
		return
	run_context.state = LevelContext.LevelState.NIGHT_REST
	get_tree().paused = false
	_set_overlay_visible(false)
	_update_debug_label()

func _on_night_shop_purchase_completed(new_gold: int) -> void:
	if progression_state == null:
		progression_state = RunProgressionState.new()
	progression_state.gold = max(new_gold, 0)
	_update_run_status_hud()
	_update_debug_label()

func _get_active_order_group_index() -> int:
	if order_group_select_controller != null and order_group_select_controller.has_method("get_active_group_index"):
		return int(order_group_select_controller.get_active_group_index())
	return -1

func _refresh_order_groups_for_current_day() -> void:
	var day_index: int = progression_state.day_index if progression_state != null else 0
	var templates := OrderGroupDefs.create_default_order_groups(mini(day_index, 2))
	order_groups.clear()
	progression_state.modifiers.ensure_offers(day_index)
	# Difficulty affects risk and reward; all choices share the arrival rate.
	var template: Dictionary = templates[0]
	for offer in progression_state.modifiers.day_offers:
		var group := template.duplicate(true)
		group.merge(offer, true)
		group["day_index"] = day_index
		group["detail_text"] = ""
		order_groups.append(group)
	if overlay_controller != null:
		overlay_controller.ensure_card_count(order_groups.size())
	if order_group_select_controller != null and order_group_select_controller.has_method("set_order_groups"):
		order_group_select_controller.set_order_groups(order_groups)
	if order_group_select_controller != null and order_group_select_controller.has_method("set_current_menu_dish_ids") and progression_state != null:
		order_group_select_controller.set_current_menu_dish_ids(progression_state.get_menu_dish_ids())

func _build_order_group_for_current_menu(group_data: Dictionary) -> Dictionary:
	var menu_dish_ids: Array[StringName] = [TestItemDefs.DISH_WHITE_PLATE_ID]
	if progression_state != null:
		menu_dish_ids = progression_state.get_menu_dish_ids()
	var monitor_playtest := OS.get_cmdline_user_args().has(MONITOR_PLAYTEST_ARGUMENT)
	var final_boss := monitor_playtest or (progression_state != null and progression_state.day_index == 6)
	# Each confirmed day gets a fresh order sequence. The generator still accepts
	# an explicit seed for deterministic validation, but gameplay should vary
	# between runs instead of replaying the same "random" first day.
	var source_group := group_data.duplicate(true)
	if progression_state != null:
		source_group["day_index"] = progression_state.day_index
		var planned_boss_mechanism := _get_daily_boss_mechanism_id()
		if planned_boss_mechanism != &"":
			progression_state.get_or_create_boss_menu_selection(planned_boss_mechanism, menu_dish_ids)
			menu_dish_ids = progression_state.get_menu_dish_ids()
	var built_group := OrderGroupDefs.build_group_for_menu(source_group, menu_dish_ids)
	if progression_state != null:
		built_group["run_multipliers"] = {
			&"enemy_move": get_run_modifier_multiplier(&"enemy_move"),
			&"enemy_attack": get_run_modifier_multiplier(&"enemy_attack")}
	if FAST_BUSINESS_TEST:
		built_group["prepare_duration"] = FAST_BUSINESS_PREPARE_DURATION
		built_group["service_duration"] = FAST_BUSINESS_SERVICE_DURATION
		_apply_skill_upgrade_playtest_group(built_group)
	if progression_state != null and progression_state.events.PLAYTEST_BATCH > 0 and progression_state.day_index == 0:
		built_group["prepare_duration"] = 5.0
		built_group["service_duration"] = 90.0
	var event_multiday_test: bool = progression_state != null and (progression_state.events.SECOND_NIGHT_PLAYTEST or progression_state.events.ALL_EVENTS_PLAYTEST) and progression_state.day_index <= 4 and not monitor_playtest
	if event_multiday_test:
		built_group["prepare_duration"] = 5.0
		built_group["service_duration"] = 20.0
		# Every completed order can fund another blessing choice through the
		# normal reward path; keep the random menu, customers and day progression.
		for wave: Dictionary in built_group.get("waves", []):
			for order: Dictionary in wave.get("orders", []):
				order["xp_reward"] = 60
	if progression_state != null:
		built_group["map_mechanism_ids"] = progression_state.get_active_map_mechanism_ids()
		built_group["boss_enhanced_map_mechanism_id"] = progression_state.get_boss_enhanced_map_mechanism_id()
	else:
		built_group["map_mechanism_ids"] = []
		built_group["boss_enhanced_map_mechanism_id"] = &""
	if final_boss:
		built_group["boss_enhanced_map_mechanism_id"] = &"monitor"
		built_group["final_boss"] = true
		built_group["display_name"] = "第七日 · 沙海终宴"
		if monitor_playtest:
			built_group["map_mechanism_ids"] = []
			built_group["prepare_duration"] = 8.0
			built_group["service_duration"] = 20.0
	if FIRST_DAY_BOSS_DISABLED_PLAYTEST and progression_state != null and progression_state.day_index == 0 and not monitor_playtest:
		built_group["boss_enhanced_map_mechanism_id"] = &""
		built_group.erase("boss_special_orders")
		built_group.erase("boss_special_guest")
		built_group.erase("boss_special_guest_id")
	if event_multiday_test:
		built_group["boss_enhanced_map_mechanism_id"] = &""
		built_group.erase("boss_special_orders")
		built_group.erase("boss_special_guest")
		built_group.erase("boss_special_guest_id")
	if built_group.get("boss_enhanced_map_mechanism_id", &"") != &"":
		var boss_mechanism_id := StringName(built_group["boss_enhanced_map_mechanism_id"])
		var boss_menu_ids: Array[StringName] = progression_state.get_or_create_boss_menu_selection(boss_mechanism_id, menu_dish_ids) if progression_state != null else []
		built_group = OrderGroupDefs.append_boss_special_orders(built_group, boss_mechanism_id, boss_menu_ids)
		if progression_state != null:
			var xp_to_two_levels := maxi(progression_state.xp_for_next_level - progression_state.xp, 0) + progression_state._get_xp_requirement_for_level(progression_state.level + 1)
			var boss_orders: Array = built_group.get("boss_special_orders", [])
			if not boss_orders.is_empty(): boss_orders.back()["boss_fixed_xp_reward"] = xp_to_two_levels
		if not tutorial_mode:
			built_group["boss_special_orders"] = preload("res://Scripts/Orders/BossBanquetDefs.gd").build(built_group.get("boss_special_orders", []), final_boss, _get_unlocked_serving_counter_count())
			built_group["boss_banquet"] = true
	elif not FAST_BUSINESS_TEST and not event_multiday_test and progression_state.events.PLAYTEST_BATCH == 0:
		built_group["service_duration"] = regular_service_duration
	if BRIEFING_PREVIEW_SHORT_DAYS:
		built_group["prepare_duration"] = BRIEFING_PREVIEW_PREPARE_DURATION
		built_group["service_duration"] = BRIEFING_PREVIEW_SERVICE_DURATION
	if scarab_mechanism_controller != null and scarab_mechanism_controller.has_method("configure_for_level"):
		scarab_mechanism_controller.configure_for_level(built_group, progression_state)
	if quicksand_mechanism_controller != null and quicksand_mechanism_controller.has_method("configure_for_level"):
		quicksand_mechanism_controller.configure_for_level(built_group)
	if wind_sand_mechanism_controller != null and wind_sand_mechanism_controller.has_method("configure_for_level"):
		wind_sand_mechanism_controller.configure_for_level(built_group)
	_remap_order_targets_to_unlocked_serving_counters(built_group)
	return built_group

func _apply_skill_upgrade_playtest_group(built_group: Dictionary) -> void:
	# Keep the first two days focused on progression testing: one customer is
	# enough to finish the day, while the large XP reward also creates blessing
	# points before the day-2 skill upgrade checkpoint.
	if progression_state == null or progression_state.day_index > 1:
		return
	var source_waves: Variant = built_group.get("waves", [])
	if not source_waves is Array or source_waves.is_empty():
		return
	var first_wave: Dictionary = source_waves[0].duplicate(true) if source_waves[0] is Dictionary else {}
	var source_orders: Variant = first_wave.get("orders", [])
	if not source_orders is Array or source_orders.is_empty():
		return
	var test_order: Dictionary = source_orders[0].duplicate(true)
	test_order["xp_reward"] = SKILL_UPGRADE_PLAYTEST_XP
	test_order["gold_reward"] = maxi(int(test_order.get("gold_reward", 0)), 100)
	test_order["order_take_patience_duration"] = SKILL_UPGRADE_PLAYTEST_TAKE_DURATION
	test_order["patience_duration"] = 120.0
	first_wave["orders"] = [test_order]
	first_wave["wave_number"] = 1
	built_group["waves"] = [first_wave]
	built_group["wave_break_duration"] = 0.2

func get_active_map_mechanism_ids() -> Array[StringName]:
	if run_context != null and run_context.has_method("get_active_map_mechanism_ids"):
		return run_context.get_active_map_mechanism_ids()
	if progression_state == null or not progression_state.has_method("get_active_map_mechanism_ids"):
		return []
	return progression_state.get_active_map_mechanism_ids()

func get_boss_enhanced_map_mechanism_id() -> StringName:
	if run_context != null and run_context.has_method("get_boss_enhanced_map_mechanism_id"):
		return run_context.get_boss_enhanced_map_mechanism_id()
	if progression_state == null or not progression_state.has_method("get_boss_enhanced_map_mechanism_id"):
		return &""
	return progression_state.get_boss_enhanced_map_mechanism_id()

func get_active_map_mechanism_definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mechanism_id in get_active_map_mechanism_ids():
		result.append(MapMechanismDefs.get_definition(mechanism_id))
	return result

func _remap_order_targets_to_unlocked_serving_counters(group_data: Dictionary) -> void:
	var unlocked_count: int = _get_unlocked_serving_counter_count()
	var waves: Variant = group_data.get("waves", [])
	if not (waves is Array):
		return
	var order_index: int = 0
	var special_orders: Array = group_data.get("boss_special_orders", [])
	var has_special_guest := not special_orders.is_empty()
	for order_data: Dictionary in special_orders:
		if not bool(group_data.get("boss_banquet", false)): order_data["target_slot"] = 1
	for wave_data in waves:
		if not (wave_data is Dictionary):
			continue
		for order_data in wave_data.get("orders", []):
			if order_data is Dictionary and bool(order_data.get("special_guest", false)):
				has_special_guest = true
				break
		if has_special_guest:
			break
	var reserve_special := has_special_guest and not bool(group_data.get("boss_banquet", false))
	var regular_slot_count: int = maxi(unlocked_count - (1 if reserve_special else 0), 1)
	for wave_data in waves:
		if not (wave_data is Dictionary):
			continue
		var orders: Variant = wave_data.get("orders", [])
		if not (orders is Array):
			continue
		var customer_slots: Dictionary = {}
		for order_data in orders:
			if not (order_data is Dictionary):
				continue
			if bool(order_data.get("special_guest", false)):
				order_data["target_slot"] = 1
				continue
			var batch_id := String(order_data.get("customer_batch_id", order_data.get("order_id", "")))
			if not customer_slots.has(batch_id):
				customer_slots[batch_id] = (order_index % regular_slot_count) + (2 if reserve_special else 1)
				order_index += 1
			order_data["target_slot"] = customer_slots[batch_id]

func _sync_storage_cabinets_to_current_menu() -> void:
	var controller := get_node_or_null("CabinetRevealController")
	if controller == null:
		controller = preload("res://Scripts/Kitchen/CabinetRevealController.gd").new()
		controller.name = "CabinetRevealController"
		add_child(controller)
	controller.sync(self, _collect_current_menu_ingredient_ids())

func _sync_kitchen_unlocks_to_current_menu() -> void:
	# The first region gives all three processing stations from the start.
	for facility in get_tree().get_nodes_in_group("cooking_stations"):
		if not is_instance_valid(facility):
			continue
		if not facility.has_method("get_station_process_state"):
			continue
		_set_runtime_facility_visible(facility, true)
	_sync_serving_counters_to_day()

func _sync_serving_counters_to_day() -> void:
	var unlocked_count: int = _get_unlocked_serving_counter_count()
	for counter in get_tree().get_nodes_in_group("serving_counters"):
		if not is_instance_valid(counter):
			continue
		var slot_offset: int = int(counter.get("slot_number_offset"))
		_set_runtime_facility_visible(counter, slot_offset < unlocked_count)

func _get_unlocked_serving_counter_count() -> int:
	var day: int = progression_state.day_index if progression_state != null else 0
	return 5 if day >= 2 else 3

func reconcile_removed_menu_ingredients(allowed_ids: Array[StringName]) -> void:
	# Remove only world-side ingredients that are no longer reachable from the
	# current menu. Return them to storage so menu editing never destroys stock.
	var allowed: Dictionary = {}
	for id: StringName in allowed_ids: allowed[id] = true
	if storage_manager == null: return
	for culture: Node in get_tree().get_nodes_in_group("production_facilities"):
		var seed_id: StringName = StringName(culture.get("seed"))
		if seed_id == &"" or allowed.has(seed_id): continue
		storage_manager.add_stock(seed_id, 1)
		storage_manager.add_stock(seed_id, int(culture.get("stock")))
		culture.seed = &""
		culture.stock = 0
		culture.growth = 0.0
		culture.stored = {}
	for loose: Node in get_tree().get_nodes_in_group("loose_items"):
		if not is_instance_valid(loose) or not loose.has_method("get_item_id"): continue
		var id: StringName = loose.get_item_id()
		var source_id := StringName(loose.get_item_payload().get("item_id", &"")) if id == TestItemDefs.SEASONING_BOX_ID else id
		if not TestItemDefs.is_ingredient(source_id) or allowed.has(source_id): continue
		var amount := int(loose.get_item_payload().get("servings", 1)) if id == TestItemDefs.SEASONING_BOX_ID else 1
		storage_manager.add_stock(source_id, maxi(amount, 1))
		loose.queue_free()

func _set_runtime_facility_visible(node: Node, is_visible: bool) -> void:
	if node is CanvasItem:
		(node as CanvasItem).visible = is_visible
	_set_collision_enabled_recursive(node, is_visible)

func _set_collision_enabled_recursive(node: Node, enabled: bool) -> void:
	if node is CollisionShape2D:
		(node as CollisionShape2D).disabled = not enabled
	for child in node.get_children():
		_set_collision_enabled_recursive(child, enabled)

func _collect_current_menu_ingredient_ids() -> Array[StringName]:
	var menu_dish_ids: Array[StringName] = progression_state.get_menu_dish_ids() if progression_state != null else [TestItemDefs.DISH_RED_ID]
	if tutorial_mode and run_context != null:
		for order: Dictionary in run_context.selected_order_group.get("boss_special_orders", []):
			var dish := StringName(order.dish_item_id)
			if dish not in menu_dish_ids:
				menu_dish_ids.append(dish)
	else:
		# Night planning still carries yesterday's run context. Only today's
		# fixed signature adds requirements beyond the player's selected menu.
		for order: Dictionary in OrderGroupDefs.get_boss_special_orders(_get_daily_boss_mechanism_id()):
			var dish := StringName(order.dish_item_id)
			if TestItemDefs.is_boss_dish(dish) and dish not in menu_dish_ids:
				menu_dish_ids.append(dish)
	return MenuRequirementsQuery.collect_ingredient_ids(menu_dish_ids)

func _update_debug_label() -> void:
	var active_group_index: int = _get_active_order_group_index() if run_context == null else -1
	hud_sync.update_debug(overlay_controller, run_context, progression_state, order_groups, active_group_index, prepare_time_remaining, wave_break_time_remaining)

func _update_run_status_hud() -> void:
	_update_customer_queue_hud()
	hud_sync.update_status(run_status_hud, run_context, progression_state, player, magic_current, magic_max, magic_regen_remaining, get_effective_magic_regen_interval())
	_update_day_clock()

func _update_day_clock() -> void:
	hud_sync.update_day_clock(run_status_hud, run_context, order_manager, day_time_remaining, _get_prepare_duration(), _get_service_duration(), prepare_time_remaining)

func can_spend_magic(amount: int) -> bool:
	return is_night_rest_active() or magic_current >= maxi(amount, 0)

func get_current_level_state() -> int:
	return _get_state()

func spend_magic(amount: int, actor: Node = null) -> bool:
	var cost: int = maxi(amount, 0)
	if cost <= 0:
		return true
	# Replenish a shortfall at night, then spend the same cost as daytime.
	# The next world tick restores the normal bar to its ordinary maximum.
	if is_night_rest_active() and magic_current < cost:
		magic_current = maxi(magic_max, cost)
	if magic_current < cost:
		return false
	magic_current -= cost
	var spender: Node = actor if actor != null else player
	var blessing_runtime: RefCounted = spender.get_blessing_controller() if spender != null and spender.has_method("get_blessing_controller") else null
	if blessing_runtime != null:
		magic_current = mini(magic_current + blessing_runtime.on_magic_spent(cost), magic_max)
	if is_night_rest_active(): night_magic_supply_remaining = 0.25
	_update_run_status_hud()
	return true

func add_magic(amount: int) -> void:
	magic_current = mini(magic_current + maxi(amount, 0), maxi(magic_max, 1))
	_update_run_status_hud()

func adjust_skill_magic(amount: int) -> int:
	# Refunds and random fluctuations are not another skill cast or magic-spend event.
	var previous_magic: int = magic_current
	magic_current = clampi(magic_current + amount, 0, maxi(magic_max, 1))
	_update_run_status_hud()
	return magic_current - previous_magic

func add_blessing_gold(amount: int) -> void:
	if progression_state != null:
		progression_state.add_gold(amount)
		_update_run_status_hud()

func get_order_manager_for_blessings() -> Node:
	return order_manager

func get_magic_ratio_for_blessings() -> float:
	return float(magic_current) / float(maxi(magic_max, 1))

func is_service_active_for_blessings() -> bool:
	return _get_state() in [LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK]

func add_magic_capacity_bonus(amount: int, refill_amount: int = 0) -> void:
	magic_max = maxi(magic_max + maxi(amount, 0), 1)
	if refill_amount > 0:
		add_magic(refill_amount)
	_update_run_status_hud()

func add_magic_regen_multiplier(multiplier: float) -> void:
	var base_interval := magic_regen_interval * magic_regen_speed_multiplier
	magic_regen_speed_multiplier += multiplier - 1.0
	magic_regen_interval = maxf(base_interval / maxf(magic_regen_speed_multiplier, 0.01), 0.5)
	magic_regen_remaining = minf(magic_regen_remaining, get_effective_magic_regen_interval())
	_update_run_status_hud()

func get_final_menu_flavor_percent() -> int:
	if tutorial_mode or progression_state == null or progression_state.day_index != 6 or run_context == null:
		return 0
	if _get_state() not in [LevelContext.LevelState.PREPARE_PHASE, LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK]:
		return 0
	var menu: Array = run_context.selected_order_group.get("regular_menu_dish_ids", [])
	return int(preload("res://Scripts/Core/MenuPlanRules.gd").flavor(menu).total_percent)

func get_menu_energy_gain_bonus(event: StringName, quality: Dictionary) -> float:
	# Only completed ordinary orders earn the menu service incentive.
	if event != &"serve" or bool(quality.get("special_guest", false)): return 0.0
	var dish := StringName(quality.get("dish_item_id", &""))
	if not TestItemDefs.is_dish(dish) or TestItemDefs.is_dessert(dish) or TestItemDefs.is_boss_dish(dish): return 0.0
	var menu: Array = run_context.selected_order_group.get("regular_menu_dish_ids", []) if run_context != null else []
	if dish not in menu: return 0.0
	return float(get_final_menu_flavor_percent()) / 100.0

func get_effective_magic_regen_interval() -> float:
	# Ordinary natural-regen speed increases share the additive pool.
	var base_interval := magic_regen_interval * magic_regen_speed_multiplier
	var speed := magic_regen_speed_multiplier + float(get_final_menu_flavor_percent()) / 100.0
	return maxf(base_interval / maxf(speed, 0.01), 0.5)

func add_support_facility_aura_multiplier(multiplier: float) -> void:
	support_facility_aura_multiplier += multiplier - 1.0
	_sync_support_facility_bonuses()

func add_barrel_serving_bonus(amount: int) -> void:
	barrel_serving_bonus = maxi(barrel_serving_bonus + maxi(amount, 0), 0)
	_sync_barrel_serving_bonus()

func _sync_barrel_serving_bonus() -> void:
	for barrel in get_tree().get_nodes_in_group("drink_barrels"):
		if is_instance_valid(barrel) and barrel.has_method("set_extra_servings_per_fill"):
			barrel.set_extra_servings_per_fill(barrel_serving_bonus)

func _sync_support_facility_bonuses() -> void:
	for support in get_tree().get_nodes_in_group("support_facilities"):
		if is_instance_valid(support) and support.has_method("set_aura_multiplier"):
			support.set_aura_multiplier(support_facility_aura_multiplier)

func _refill_magic() -> void:
	magic_current = magic_max
	night_magic_supply_remaining = 0.0
	magic_regen_remaining = get_effective_magic_regen_interval()

func _update_magic(delta: float) -> void:
	if get_tree().paused: return
	if is_night_rest_active():
		if not get_tree().paused:
			night_magic_supply_remaining = maxf(night_magic_supply_remaining - delta, 0.0)
			if night_magic_supply_remaining <= 0.0:
				magic_current = magic_max
		return
	if _get_state() not in [
		LevelContext.LevelState.PREPARE_PHASE,
		LevelContext.LevelState.WAVE_ACTIVE,
		LevelContext.LevelState.WAVE_BREAK
	]:
		return
	if magic_current >= magic_max:
		magic_regen_remaining = get_effective_magic_regen_interval()
		return
	magic_regen_remaining = maxf(magic_regen_remaining - delta, 0.0)
	if magic_regen_remaining > 0.0:
		return
	magic_regen_remaining = get_effective_magic_regen_interval()
	add_magic(1)

func purchase_support_facility(item_data: Dictionary) -> bool:
	var runtime_root: Node = level_refs.get_runtime_root() if level_refs != null else get_tree().current_scene
	var prototype_map: Node = level_refs.get_prototype_map() if level_refs != null else null
	var tutorial: Node = get_parent().get_node_or_null("TutorialController")
	var is_home_clear: Callable = Callable(tutorial, "is_purchase_home_clear") if is_instance_valid(tutorial) else Callable()
	return FacilityPurchase.purchase(
		item_data, runtime_root, prototype_map, progression_state,
		support_facility_spawn_origin, support_facility_spawn_search_cells,
		1.0, support_facility_aura_multiplier, is_home_clear
	)

func can_summon_flyer_customer() -> bool:
	return customer_arrival_controller.can_summon_flyer(order_manager, _get_state(), day_time_remaining, run_context)

func _get_flyer_slot() -> int:
	return customer_arrival_controller.get_free_slot(order_manager, run_context, _get_unlocked_serving_counter_count())

func summon_flyer_customer(reward_multiplier: float = 1.1) -> bool:
	var result: CustomerArrivalController.FlyerResult = customer_arrival_controller.summon_flyer(order_manager, run_context, progression_state, _get_unlocked_serving_counter_count(), day_time_remaining, reward_multiplier)
	if result == CustomerArrivalController.FlyerResult.QUEUED:
		if is_instance_valid(customer_queue_hud):
			customer_queue_hud.announce_arrival()
		_update_customer_queue_hud()
	return result != CustomerArrivalController.FlyerResult.REJECTED

func purchase_kitchen_upgrade(item_data: Dictionary) -> bool:
	var upgrades = preload("res://Scripts/Progression/FacilityUpgradeDefs.gd")
	var entry: Dictionary = upgrades.definition(StringName(item_data.get("upgrade_id", &"")))
	if not upgrades.can_buy(progression_state, entry): return false
	match entry.id:
		&"magic_capacity": add_magic_capacity_bonus(5)
		&"magic_regen": add_magic_regen_multiplier(1.25)
	# Other effects are queried by facilities, including future purchases.
	return true

func _get_state() -> int:
	if run_context == null:
		return LevelContext.LevelState.ORDER_GROUP_SELECT
	return run_context.state

func _sync_progression_from_run_context(advance_day: bool = true) -> void:
	if run_setup_controller == null or not run_setup_controller.has_method("build_progression_snapshot"):
		return
	var snapshot: Dictionary = run_setup_controller.build_progression_snapshot(run_context, progression_state.day_index, progression_state, advance_day)
	if progression_state == null:
		progression_state = RunProgressionState.new()
	progression_state.apply_snapshot(snapshot)
	_sync_owned_blessings_to_player()
	_sync_skill_variants_to_player()

func _sync_owned_blessings_to_player() -> void:
	if player == null or progression_state == null or not player.has_method("set_owned_blessings_for_run"):
		return
	player.set_owned_blessings_for_run(progression_state.get_owned_blessing_ids())
	if player.has_method("set_event_max_health_penalty"):
		player.set_event_max_health_penalty(progression_state.events.max_health_penalty)

func _sync_skill_variants_to_player() -> void:
	if player == null or progression_state == null:
		return
	if player.has_method("set_small_skill_variant"):
		player.set_small_skill_variant(progression_state.small_skill_variant)
	if player.has_method("set_big_skill_variant"):
		player.set_big_skill_variant(progression_state.big_skill_variant)
