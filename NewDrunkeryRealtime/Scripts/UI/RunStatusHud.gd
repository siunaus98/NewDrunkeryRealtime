extends CanvasLayer

const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")
const HealthBar = preload("res://Scripts/UI/HealthBar.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const RecipePresentation = preload("res://Scripts/UI/RecipePresentation.gd")

signal order_exclusions_changed()

@export var side_margin: float = 28.0
@export var status_top_margin: float = 12.0
@export var bottom_margin: float = 40.0
@export var bottom_safe_padding: float = 8.0
@export var gold_panel_size: Vector2 = Vector2(188.0, 58.0)
@export var xp_panel_size: Vector2 = Vector2(560.0, 74.0)
@export var reputation_panel_size: Vector2 = Vector2(118.0, 344.0)
@export var reputation_bar_size: Vector2 = Vector2(28.0, 244.0)
@export var magic_panel_size: Vector2 = Vector2(78.0, 344.0)
@export var dessert_recipe_card_size: Vector2 = Vector2(216.0, 214.0)
const DESSERT_EMPTY_CARD_SIZE := Vector2(144.0, 80.0)
@export var magic_bar_size: Vector2 = Vector2(28.0, 244.0)
@export var skill_slot_size: Vector2 = Vector2(112.0, 70.0)
@export var skill_slot_gap: float = 14.0
@export var skill_bar_bottom_margin: float = 52.0
@export var skill_bar_left_gap_after_gold: float = 18.0
@export var xp_panel_width: float = 560.0
@export var day_clock_size: Vector2 = Vector2(78.0, 344.0)

var root: Control
var gold_panel: Panel
var gold_value_label: Label
var xp_panel: Panel
var xp_level_label: Label
var xp_value_label: Label
var xp_fill: ColorRect
var service_rewards: Node2D
var current_level: int = 1
var current_blessing_points: int = 0
var reputation_panel: Panel
var reputation_value_label: Label
var reputation_state_label: Label
var reputation_fill: ColorRect
var reputation_fill_holder: Control
var magic_panel: Panel
var dessert_recipe_card: Panel
var dessert_recipe_title: Label
var dessert_recipe_name: Label
var dessert_recipe_icon: TextureRect
var dessert_recipe_body: Control
var dessert_recipe_id: StringName = &""
var magic_value_label: Label
var magic_state_label: Label
var magic_fill_holder: Control
var magic_segments: Array[ColorRect] = []
var magic_segment_fills: Array[ColorRect] = []
var magic_preview_cost: int = 0
var magic_preview_can_afford: bool = true
var magic_recovery_progress: float = 0.0
var displayed_magic_current: int = 0
var skill_bar_root: Control
var action_slot_dash: Control
var skill_slot_small: Control
var skill_slot_big: Control
var skill_stack: VBoxContainer
var small_skill_words: Label
var pending_skill_words: Label
var big_skill_words: Label
var divinity_words: Label
var passive_panel: PanelContainer
var passive_progress: ProgressBar
var day_clock: Control
var popular_strip: PanelContainer
var boss_panel: Control
var boss_name_label: Label
var boss_health_bar: ActorHealthBar
var last_status_state: int = -1
var last_gold: int = -1
var last_level: int = -1
var last_blessing_points: int = -1
var last_xp: int = -1
var last_xp_needed: int = -1
var last_xp_ratio: float = -1.0
var last_reputation: int = -1
var last_reputation_max: int = -1
var last_danger_active: bool = false
var last_magic_current: int = -1
var last_magic_max: int = -1
var last_magic_preview_cost: int = -1
var last_magic_preview_can_afford: bool = false
var last_dash_cost: int = -1
var last_small_skill_id: StringName = &""
var last_small_skill_cost: int = -1
var last_skill_practice_mode: int = -1
var last_dash_progress: float = -1.0
var last_dash_remaining: float = -1.0
var last_small_progress: float = -1.0
var last_small_remaining: float = -1.0
var last_big_progress: float = -1.0
var last_big_remaining: float = -1.0
var status_cleared: bool = false
var tracked_bosses: Dictionary = {}
var active_boss: Node
var last_boss_health: int = -1
var last_boss_max_health: int = -1
var order_strip_height := 304.0

func set_order_strip_height(height: float) -> void:
	if is_equal_approx(order_strip_height, height): return
	order_strip_height = height
	_layout_ui()

func _process(_delta: float) -> void:
	if visible and magic_preview_cost > 0:
		_update_magic_preview_animation()
	if boss_panel == null:
		return
	if active_boss != null and not _is_displayable_boss(active_boss):
		_select_active_boss()
	boss_panel.visible = active_boss != null
	if active_boss != null:
		var status: String = active_boss.get_boss_status_text()
		var display_text: String = active_boss.get_boss_display_name() + ("  ·  " + status if not status.is_empty() else "")
		if boss_name_label.text != display_text:
			boss_name_label.text = display_text
		if last_boss_health != active_boss.current_health or last_boss_max_health != active_boss.max_health:
			last_boss_health = active_boss.current_health
			last_boss_max_health = active_boss.max_health
			boss_health_bar.set_health(last_boss_health, last_boss_max_health)

func _ready() -> void:
	layer = 31
	_build_ui()
	for widget: Control in [day_clock, boss_panel, magic_panel, reputation_panel]:
		if not widget.item_rect_changed.is_connected(_on_order_exclusion_changed):
			widget.item_rect_changed.connect(_on_order_exclusion_changed)
		if not widget.visibility_changed.is_connected(_on_order_exclusion_changed):
			widget.visibility_changed.connect(_on_order_exclusion_changed)
	if not visibility_changed.is_connected(_on_order_exclusion_changed):
		visibility_changed.connect(_on_order_exclusion_changed)
	_layout_ui()
	popular_strip = preload("res://Scripts/UI/PopularDishesStrip.gd").new()
	popular_strip.name = "PopularDishes"
	root.add_child(popular_strip)
	call_deferred("_layout_ui")
	clear_status()
	if not get_tree().node_added.is_connected(_on_boss_node_added):
		get_tree().node_added.connect(_on_boss_node_added)
	for boss: Node in get_tree().get_nodes_in_group("map_mechanism_bosses"):
		_track_boss(boss)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_boss_node_added):
		get_tree().node_added.disconnect(_on_boss_node_added)
	for boss: Node in tracked_bosses.values():
		if not is_instance_valid(boss):
			continue
		var on_exiting: Callable = _on_boss_exiting.bind(boss.get_instance_id())
		if boss.tree_exiting.is_connected(on_exiting):
			boss.tree_exiting.disconnect(on_exiting)
		if boss.has_signal("defeated") and boss.is_connected("defeated", _on_tracked_boss_defeated):
			boss.disconnect("defeated", _on_tracked_boss_defeated)
	tracked_bosses.clear()
	active_boss = null

func _on_order_exclusion_changed() -> void:
	order_exclusions_changed.emit()

func _on_boss_node_added(node: Node) -> void:
	# node_added precedes _ready, where Bosses join their display group.
	if not node.has_method("get_boss_display_name") or not node.has_method("get_boss_status_text"):
		return
	if node.is_node_ready():
		_track_boss(node)
	else:
		var on_ready: Callable = _track_boss.bind(node)
		if not node.ready.is_connected(on_ready):
			node.ready.connect(on_ready, CONNECT_ONE_SHOT)

func _track_boss(boss: Node) -> void:
	if not is_inside_tree() or not boss.is_in_group("map_mechanism_bosses"):
		return
	var boss_id: int = boss.get_instance_id()
	if tracked_bosses.has(boss_id):
		return
	tracked_bosses[boss_id] = boss
	var on_exiting: Callable = _on_boss_exiting.bind(boss_id)
	if not boss.tree_exiting.is_connected(on_exiting):
		boss.tree_exiting.connect(on_exiting, CONNECT_ONE_SHOT)
	if boss.has_signal("defeated") and not boss.is_connected("defeated", _on_tracked_boss_defeated):
		boss.connect("defeated", _on_tracked_boss_defeated)
	if not _is_displayable_boss(active_boss):
		_select_active_boss()

func _on_tracked_boss_defeated(boss: Node2D, _item: StringName, _count: int, _position: Vector2) -> void:
	_on_boss_exiting(boss.get_instance_id())

func _on_boss_exiting(boss_id: int) -> void:
	tracked_bosses.erase(boss_id)
	_select_active_boss()

func _is_displayable_boss(boss: Node) -> bool:
	return is_instance_valid(boss) and boss.is_inside_tree() and not boss.is_queued_for_deletion() and not boss.is_dead

func _select_active_boss() -> void:
	active_boss = null
	for boss: Node in tracked_bosses.values():
		if _is_displayable_boss(boss):
			active_boss = boss
			break
	last_boss_health = -1
	last_boss_max_health = -1

# Cache presentation values only; gameplay state remains owned by the host.
func update_run_status(run_context: LevelContext, progression_state: RunProgressionState, player: Node, magic_current: int, magic_max: int) -> void:
	if run_context == null:
		clear_status()
		return
	status_cleared = false
	var daytime: bool = run_context.state in [LevelContext.LevelState.PREPARE_PHASE, LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK]
	var skills_visible: bool = daytime or run_context.state == LevelContext.LevelState.NIGHT_REST
	if skill_bar_root.visible != skills_visible:
		skill_bar_root.visible = skills_visible

	var status_visible := run_context.state not in [
		LevelContext.LevelState.ORDER_GROUP_SELECT,
		LevelContext.LevelState.NIGHT_SHOP,
		LevelContext.LevelState.MENU_DISH_SELECT,
		LevelContext.LevelState.BLESSING_SELECT,
		LevelContext.LevelState.GLOBAL_MODIFIER_SELECT,
		LevelContext.LevelState.LEVEL_SUCCESS,
		LevelContext.LevelState.LEVEL_FAILED
	]
	if run_context.state != last_status_state or visible != status_visible:
		last_status_state = run_context.state
		set_status_visible(status_visible)
	var blessing_points := progression_state.get_blessing_points()
	if progression_state.gold != last_gold:
		set_gold(progression_state.gold)
	if progression_state.level != last_level:
		set_level(progression_state.level)
	if blessing_points != last_blessing_points:
		set_blessing_points(blessing_points)
	var dessert_id: StringName = &""
	for dish_id: StringName in progression_state.get_menu_dish_ids():
		if Items.is_dessert(dish_id):
			dessert_id = dish_id
			break
	set_dessert_recipe(dessert_id)
	if popular_strip != null:
		popular_strip.visible = daytime
		if popular_strip.visible: popular_strip.set_dishes(progression_state.get_popular_dishes())
	var xp_changed := progression_state.xp != last_xp or progression_state.xp_for_next_level != last_xp_needed
	if xp_changed:
		var xp_ratio: float = clampf(float(progression_state.xp) / float(progression_state.xp_for_next_level), 0.0, 1.0) if progression_state.xp_for_next_level > 0 else 0.0
		set_xp(progression_state.xp, xp_ratio, progression_state.xp_for_next_level)
	if run_context.reputation != last_reputation or run_context.reputation_max != last_reputation_max or run_context.danger_active != last_danger_active:
		set_reputation(run_context.reputation, run_context.reputation_max, run_context.danger_active)
	var preview_cost: int = 0
	if player != null and player.has_method("get_carried_facility_magic_cost"):
		preview_cost = maxi(int(player.get_carried_facility_magic_cost()), 0)
	var preview_can_afford := magic_current >= preview_cost
	if magic_current != last_magic_current or magic_max != last_magic_max or preview_cost != last_magic_preview_cost or preview_can_afford != last_magic_preview_can_afford:
		set_magic(magic_current, magic_max, preview_cost, preview_can_afford)
	sync_skill_states(player)

func update_day_clock(run_context: LevelContext, day_time_remaining: float, prepare_phase_duration: float, service_phase_duration: float, prepare_remaining: float = -1.0) -> void:
	if run_context == null:
		return
	var daytime_state: bool = run_context.state in [
		LevelContext.LevelState.PREPARE_PHASE,
		LevelContext.LevelState.WAVE_ACTIVE,
		LevelContext.LevelState.WAVE_BREAK
	]
	var phase_text := "备菜"
	if run_context.state == LevelContext.LevelState.WAVE_ACTIVE or run_context.state == LevelContext.LevelState.WAVE_BREAK:
		phase_text = "营业"
		if run_context.service_closing:
			phase_text = "收尾"
	var boss_day := bool(run_context.selected_order_group.get("boss_special_guest", false))
	var nighttime := run_context.state in [LevelContext.LevelState.NIGHT_REST, LevelContext.LevelState.NIGHT_EVENT, LevelContext.LevelState.NIGHT_PLANNING]
	if boss_day and run_context.special_guest_arrived: daytime_state = false
	var phase_remaining := day_time_remaining
	if run_context.state == LevelContext.LevelState.PREPARE_PHASE:
		phase_remaining = prepare_remaining if prepare_remaining >= 0.0 else maxf(day_time_remaining - service_phase_duration, 0.0)
	set_day_clock(
		day_time_remaining,
		prepare_phase_duration + service_phase_duration,
		prepare_phase_duration,
		phase_text,
		daytime_state or nighttime,
		boss_day,
		nighttime,
		phase_remaining
	)

func clear_status() -> void:
	if status_cleared:
		return
	visible = false
	if day_clock != null:
		day_clock.visible = false
	set_gold(0)
	set_level(1)
	set_blessing_points(0)
	set_xp(0, 0.0)
	set_reputation(0, 1000, false)
	set_magic(0, 10)
	set_dessert_recipe(&"")
	set_magic_recovery_progress(0.0)
	last_status_state = -1
	last_gold = -1
	last_level = -1
	last_blessing_points = -1
	last_xp = -1
	last_xp_needed = -1
	last_reputation = -1
	last_reputation_max = -1
	last_magic_current = -1
	last_magic_max = -1
	last_magic_preview_cost = -1
	last_dash_progress = -1.0
	last_dash_remaining = -1.0
	last_small_progress = -1.0
	last_small_remaining = -1.0
	last_big_progress = -1.0
	last_big_remaining = -1.0
	last_dash_cost = -1
	last_small_skill_id = &""
	last_small_skill_cost = -1
	status_cleared = true

func set_status_visible(is_visible: bool) -> void:
	visible = is_visible
	if not is_visible and is_instance_valid(service_rewards):
		service_rewards.clear_rewards()

func show_service_rewards(world_position: Vector2, gold: int, xp: int) -> void:
	if not visible:
		return
	if service_rewards == null:
		service_rewards = preload("res://Scripts/UI/ServiceRewardFlyout.gd").new()
		service_rewards.name = "ServiceRewards"
		service_rewards.gold_target = gold_panel.get_child(0)
		service_rewards.xp_target = xp_fill.get_parent()
		root.add_child(service_rewards)
	service_rewards.spawn_rewards(world_position, gold, xp)

func set_gold(value: int) -> void:
	if last_gold == value:
		return
	last_gold = value
	if gold_value_label != null:
		gold_value_label.text = str(max(value, 0))

func set_level(value: int) -> void:
	if last_level == value:
		return
	last_level = value
	current_level = maxi(value, 1)
	_refresh_level_text()

func set_blessing_points(value: int) -> void:
	if last_blessing_points == value:
		return
	last_blessing_points = value
	current_blessing_points = maxi(value, 0)
	_refresh_level_text()

func _refresh_level_text() -> void:
	if xp_level_label != null:
		xp_level_label.text = "Lv %d · ✦ %d" % [current_level, current_blessing_points]
		xp_level_label.tooltip_text = "等级 %d　祝福点 %d" % [current_level, current_blessing_points]

func set_xp(current_xp: int, progress_ratio: float = 0.0, xp_needed: int = 0) -> void:
	if last_xp == current_xp and last_xp_needed == xp_needed and last_xp_ratio == progress_ratio:
		return
	last_xp = current_xp
	last_xp_needed = xp_needed
	last_xp_ratio = progress_ratio
	if xp_value_label != null:
		if xp_needed > 0:
			xp_value_label.text = "%d / %d" % [max(current_xp, 0), xp_needed]
		else:
			xp_value_label.text = "经验 %d" % max(current_xp, 0)
	if xp_fill != null:
		var clamped_ratio: float = clampf(progress_ratio, 0.0, 1.0)
		xp_fill.size = Vector2(504.0 * clamped_ratio, 16.0)

func set_reputation(current: int, maximum: int, danger_active: bool = false) -> void:
	if last_reputation == current and last_reputation_max == maximum and last_danger_active == danger_active:
		return
	last_reputation = current
	last_reputation_max = maximum
	last_danger_active = danger_active
	if reputation_value_label != null:
		reputation_value_label.text = "%d / %d" % [max(current, 0), max(maximum, 1)]
	if reputation_state_label != null:
		reputation_state_label.text = "危险" if danger_active else ""
		reputation_state_label.tooltip_text = "声望：%d / %d\n跨日保留；上菜可恢复，完美营业额外恢复100。归零则本局结束。" % [max(current, 0), max(maximum, 1)]
	if reputation_panel != null:
		reputation_panel.tooltip_text = "声望跨日保留；上菜恢复2—8点，BOSS招牌菜恢复12点。完美营业额外恢复100点。"

	if reputation_fill != null and reputation_fill_holder != null:
		var clamped_ratio: float = clampf(float(max(current, 0)) / float(max(maximum, 1)), 0.0, 1.0)
		var fill_height: float = reputation_bar_size.y * clamped_ratio
		reputation_fill.position.y = reputation_bar_size.y - fill_height
		reputation_fill.size.y = fill_height
		if clamped_ratio > 0.6:
			reputation_fill.color = Color(0.52, 0.88, 0.48, 1.0)
		elif clamped_ratio > 0.25:
			reputation_fill.color = Color(0.96, 0.76, 0.28, 1.0)
		else:
			reputation_fill.color = Color(0.92, 0.34, 0.3, 1.0)
		if danger_active:
			reputation_fill.color = reputation_fill.color.lerp(Color(1.0, 0.94, 0.64, 1.0), 0.2)

func set_magic(current: int, maximum: int, preview_cost: int = 0, preview_can_afford: bool = true) -> void:
	if last_magic_current == current and last_magic_max == maximum and last_magic_preview_cost == preview_cost and last_magic_preview_can_afford == preview_can_afford:
		return
	last_magic_current = current
	last_magic_max = maximum
	last_magic_preview_cost = preview_cost
	last_magic_preview_can_afford = preview_can_afford
	var safe_maximum: int = maxi(maximum, 1)
	var safe_current: int = clampi(current, 0, safe_maximum)
	displayed_magic_current = safe_current
	magic_preview_cost = clampi(preview_cost, 0, safe_maximum)
	magic_preview_can_afford = preview_can_afford
	if magic_value_label != null:
		if magic_preview_cost > 0:
			magic_value_label.text = "%d / %d  -%d" % [safe_current, safe_maximum, magic_preview_cost]
		else:
			magic_value_label.text = "%d / %d" % [safe_current, safe_maximum]
	if magic_state_label != null:
		magic_state_label.text = ""
		magic_state_label.tooltip_text = "魔力：%d / %d" % [safe_current, safe_maximum]
	if magic_fill_holder == null:
		return
	_rebuild_magic_segments(safe_maximum)
	var preview_start: int = maxi(safe_current - magic_preview_cost, 0) if magic_preview_can_afford else 0
	var preview_end: int = safe_current if magic_preview_can_afford else mini(magic_preview_cost, safe_maximum)
	for i: int in range(magic_segments.size()):
		var segment: ColorRect = magic_segments[i]
		var fill: ColorRect = magic_segment_fills[i]
		var is_filled: bool = i < safe_current
		var is_preview_spent: bool = magic_preview_cost > 0 and i >= preview_start and i < preview_end
		fill.color = Color(0.24, 0.72, 1.0, 1.0)
		var fraction: float = 1.0 if is_filled or is_preview_spent else (magic_recovery_progress if i == safe_current else 0.0)
		_set_magic_segment_fill(segment, fraction)
	if magic_preview_cost > 0:
		_update_magic_preview_animation()

func _update_magic_preview_animation() -> void:
	var preview_start: int = maxi(displayed_magic_current - magic_preview_cost, 0) if magic_preview_can_afford else 0
	var preview_end: int = displayed_magic_current if magic_preview_can_afford else mini(magic_preview_cost, magic_segments.size())
	var flash: float = 0.45 + 0.55 * absf(sin(float(Time.get_ticks_msec()) * 0.012))
	var warning_color := Color(1.0, 0.12, 0.08, 0.92).lerp(Color(1.0, 0.78, 0.32, 0.96), flash)
	if not magic_preview_can_afford:
		warning_color = Color(1.0, 0.05, 0.03, 0.96).lerp(Color(0.35, 0.02, 0.02, 0.92), flash)
	for i: int in range(preview_start, preview_end):
		magic_segment_fills[i].color = warning_color

func set_magic_recovery_progress(progress: float) -> void:
	var next_progress: float = clampf(progress, 0.0, 1.0)
	if magic_recovery_progress == next_progress:
		return
	magic_recovery_progress = next_progress
	if displayed_magic_current < magic_segments.size():
		var segment := magic_segments[displayed_magic_current]
		# The partly filled point is visual only; spending still uses integer mana.
		if magic_preview_cost == 0 or magic_preview_can_afford:
			_set_magic_segment_fill(segment, magic_recovery_progress)

func _set_magic_segment_fill(segment: ColorRect, fraction: float) -> void:
	var fill: ColorRect = segment.get_meta("fill")
	fill.position = Vector2(0, segment.size.y * (1.0 - fraction))
	fill.size = Vector2(segment.size.x, segment.size.y * fraction)
	fill.visible = fraction > 0.0

func _build_ui() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	root.resized.connect(_layout_ui)

	gold_panel = _create_panel(gold_panel_size)
	root.add_child(gold_panel)

	var gold_icon := preload("res://Scripts/UI/CurrencyIcon.gd").new()
	gold_icon.position = Vector2(12.0, 11.0)
	gold_icon.size = Vector2(36.0, 36.0)
	gold_icon.modulate = Color(1.0, 0.84, 0.34, 1.0)
	gold_panel.add_child(gold_icon)

	var gold_title := Label.new()
	gold_title.text = ""
	gold_title.position = Vector2(48.0, 8.0)
	gold_title.size = Vector2(120.0, 20.0)
	gold_title.add_theme_font_size_override("font_size", 14)
	gold_title.modulate = Color(0.88, 0.9, 0.92, 0.78)
	gold_panel.add_child(gold_title)

	gold_value_label = Label.new()
	gold_value_label.position = Vector2(52.0, 0.0)
	gold_value_label.size = Vector2(124.0, gold_panel_size.y)
	gold_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold_value_label.add_theme_font_size_override("font_size", 32)
	gold_value_label.modulate = Color(1.0, 0.96, 0.78, 1.0)
	gold_panel.add_child(gold_value_label)

	xp_panel = _create_panel(xp_panel_size)
	root.add_child(xp_panel)

	xp_level_label = Label.new()
	xp_level_label.position = Vector2(16.0, 11.0)
	xp_level_label.size = Vector2(260.0, 24.0)
	xp_level_label.add_theme_font_size_override("font_size", 20)
	xp_level_label.modulate = Color(0.95, 0.96, 0.98, 1.0)
	xp_panel.add_child(xp_level_label)

	xp_value_label = Label.new()
	xp_value_label.position = Vector2(446.0, 11.0)
	xp_value_label.size = Vector2(96.0, 22.0)
	xp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	xp_value_label.add_theme_font_size_override("font_size", 16)
	xp_value_label.modulate = Color(0.78, 0.86, 1.0, 0.86)
	xp_panel.add_child(xp_value_label)

	var xp_frame := ColorRect.new()
	xp_frame.position = Vector2(16.0, 42.0)
	xp_frame.size = Vector2(504.0, 16.0)
	xp_frame.color = Color(0.08, 0.11, 0.16, 1.0)
	xp_panel.add_child(xp_frame)

	xp_fill = ColorRect.new()
	xp_fill.position = Vector2.ZERO
	xp_fill.size = Vector2.ZERO
	xp_fill.color = Color(0.42, 0.72, 1.0, 1.0)
	xp_frame.add_child(xp_fill)
	preload("res://Scripts/UI/BarHudStyle.gd").add_outline(xp_frame)

	reputation_panel = _create_panel(reputation_panel_size)
	root.add_child(reputation_panel)
	_add_meter_icon(reputation_panel, "ReputationIcon", preload("res://ArtResource/UI/reputation.svg"), "声望")

	reputation_state_label = Label.new()
	reputation_state_label.position = Vector2(14.0, 12.0)
	reputation_state_label.size = Vector2(90.0, 20.0)
	reputation_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reputation_state_label.add_theme_font_size_override("font_size", 13)
	reputation_state_label.modulate = Color(0.96, 0.92, 0.76, 0.92)
	reputation_panel.add_child(reputation_state_label)

	reputation_fill_holder = Control.new()
	reputation_fill_holder.position = Vector2(45.0, 48.0)
	reputation_fill_holder.size = reputation_bar_size
	reputation_panel.add_child(reputation_fill_holder)

	var reputation_frame := ColorRect.new()
	reputation_frame.position = Vector2.ZERO
	reputation_frame.size = reputation_bar_size
	reputation_frame.color = Color(0.08, 0.10, 0.12, 1.0)
	reputation_fill_holder.add_child(reputation_frame)

	reputation_fill = ColorRect.new()
	reputation_fill.position = Vector2(0.0, reputation_bar_size.y)
	reputation_fill.size = Vector2(reputation_bar_size.x, 0.0)
	reputation_fill.color = Color(0.52, 0.88, 0.48, 1.0)
	reputation_frame.add_child(reputation_fill)
	preload("res://Scripts/UI/BarHudStyle.gd").add_outline(reputation_frame)

	reputation_value_label = Label.new()
	reputation_value_label.position = Vector2(10.0, 304.0)
	reputation_value_label.size = Vector2(98.0, 22.0)
	reputation_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reputation_value_label.add_theme_font_size_override("font_size", 14)
	reputation_value_label.modulate = Color(0.94, 0.95, 0.97, 0.9)
	reputation_panel.add_child(reputation_value_label)

	magic_panel = _create_panel(magic_panel_size)
	root.add_child(magic_panel)
	_add_meter_icon(magic_panel, "ManaIcon", preload("res://ArtResource/UI/mana_cost.svg"), "魔力")

	magic_state_label = Label.new()
	magic_state_label.position = Vector2(9.0, 12.0)
	magic_state_label.size = Vector2(60.0, 20.0)
	magic_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	magic_state_label.add_theme_font_size_override("font_size", 13)
	magic_state_label.modulate = Color(0.72, 0.9, 1.0, 0.96)
	magic_panel.add_child(magic_state_label)

	magic_fill_holder = Control.new()
	magic_fill_holder.position = Vector2(25.0, 48.0)
	magic_fill_holder.size = magic_bar_size
	magic_panel.add_child(magic_fill_holder)

	magic_value_label = Label.new()
	magic_value_label.position = Vector2(4.0, 304.0)
	magic_value_label.size = Vector2(70.0, 22.0)
	magic_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	magic_value_label.add_theme_font_size_override("font_size", 13)
	magic_value_label.modulate = Color(0.84, 0.94, 1.0, 0.92)
	magic_panel.add_child(magic_value_label)

	dessert_recipe_card = Panel.new()
	dessert_recipe_card.name = "DessertRecipeCard"
	dessert_recipe_card.size = dessert_recipe_card_size
	dessert_recipe_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dessert_style := StyleBoxFlat.new()
	dessert_style.bg_color = Color(0.12, 0.105, 0.16, 0.96)
	dessert_style.border_color = Color("c99fe8")
	dessert_style.set_border_width_all(3)
	dessert_style.set_corner_radius_all(10)
	dessert_style.content_margin_left = 12
	dessert_style.content_margin_right = 12
	dessert_style.content_margin_top = 10
	dessert_style.content_margin_bottom = 10
	dessert_recipe_card.add_theme_stylebox_override("panel", dessert_style)
	root.add_child(dessert_recipe_card)

	dessert_recipe_title = Label.new()
	dessert_recipe_title.name = "DessertRecipeTitle"
	dessert_recipe_title.text = "甜品配方"
	dessert_recipe_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dessert_recipe_title.add_theme_font_size_override("font_size", 22)
	dessert_recipe_title.add_theme_color_override("font_color", Color("e7c7ff"))
	dessert_recipe_card.add_child(dessert_recipe_title)

	dessert_recipe_icon = TextureRect.new()
	dessert_recipe_icon.name = "DessertIcon"
	dessert_recipe_icon.position = Vector2(0, 32)
	dessert_recipe_icon.size = Vector2(46, 46)
	dessert_recipe_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dessert_recipe_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dessert_recipe_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dessert_recipe_card.add_child(dessert_recipe_icon)

	dessert_recipe_name = Label.new()
	dessert_recipe_name.name = "DessertName"
	dessert_recipe_name.position = Vector2(52, 32)
	dessert_recipe_name.size = Vector2(138, 46)
	dessert_recipe_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dessert_recipe_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dessert_recipe_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dessert_recipe_name.add_theme_font_size_override("font_size", 17)
	dessert_recipe_card.add_child(dessert_recipe_name)

	dessert_recipe_body = Control.new()
	dessert_recipe_body.name = "DessertRecipeBody"
	dessert_recipe_body.position = Vector2(0, 84)
	dessert_recipe_body.size = Vector2(dessert_recipe_card_size.x - 24, dessert_recipe_card_size.y - 94)
	dessert_recipe_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dessert_recipe_card.add_child(dessert_recipe_body)
	set_dessert_recipe(&"")

	skill_bar_root = Control.new()
	skill_bar_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	skill_bar_root.position = Vector2.ZERO
	skill_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(skill_bar_root)

	action_slot_dash = load("res://Scripts/UI/SkillCooldownSlot.gd").new()
	action_slot_dash.slot_size = skill_slot_size
	action_slot_dash.compact_mode = true
	action_slot_dash.ready_text = "就绪"
	action_slot_dash.show_cost = true
	action_slot_dash.ready_ring_color = Color(0.44, 0.88, 1.0, 0.95)
	action_slot_dash.cooldown_ring_color = Color(1.0, 0.75, 0.22, 0.95)
	action_slot_dash.action_id = &"dash"
	action_slot_dash.set_key_label(preload("res://Scripts/Input/GameKeys.gd").label(&"dash"))
	action_slot_dash.set_magic_cost(1)
	skill_bar_root.add_child(action_slot_dash)

	skill_slot_small = load("res://Scripts/UI/SkillCooldownSlot.gd").new()
	skill_slot_small.scale = Vector2.ONE
	skill_slot_small.slot_size = skill_slot_size
	skill_slot_small.compact_mode = true
	skill_slot_small.ready_text = "就绪"
	skill_slot_small.action_id = &"skill_small"
	skill_slot_small.set_key_label(preload("res://Scripts/Input/GameKeys.gd").label(&"skill_small"))
	skill_slot_small.set_magic_cost(2)
	skill_bar_root.add_child(skill_slot_small)

	skill_slot_big = load("res://Scripts/UI/SkillCooldownSlot.gd").new()
	skill_slot_big.scale = Vector2.ONE
	skill_slot_big.energy_mode = true
	skill_slot_big.progress = 0.0
	skill_slot_big.slot_size = skill_slot_size
	skill_slot_big.compact_mode = true
	skill_slot_big.ready_text = ""
	skill_slot_big.action_id = &"skill_big"
	skill_slot_big.set_key_label(preload("res://Scripts/Input/GameKeys.gd").label(&"skill_big"))
	skill_bar_root.add_child(skill_slot_big)
	skill_stack = VBoxContainer.new()
	skill_stack.add_theme_constant_override("separation", 6)
	skill_bar_root.add_child(skill_stack)
	for slot: Control in [skill_slot_small, skill_slot_big]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		skill_stack.add_child(row)
		slot.reparent(row)
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(360, skill_slot_size.y)
		panel.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
		row.add_child(panel)
		slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var margin := MarginContainer.new()
		for edge: String in ["left", "right"]: margin.add_theme_constant_override("margin_" + edge, 10)
		for edge: String in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 5)
		panel.add_child(margin)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 3)
		margin.add_child(column)
		var words := Label.new()
		words.custom_minimum_size.x = 340
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_theme_font_size_override("font_size", 17)
		column.add_child(words)
		if slot == skill_slot_small:
			small_skill_words = words
			pending_skill_words = Label.new()
			pending_skill_words.name = "PendingSkillEffect"
			pending_skill_words.add_theme_font_size_override("font_size", 17)
			pending_skill_words.add_theme_color_override("font_color", Color("f5d88a"))
			pending_skill_words.tooltip_text = "下次本人上菜时消耗；类型相符则提高收益。"
			pending_skill_words.hide()
			column.add_child(pending_skill_words)
		else: big_skill_words = words
		slot.visibility_changed.connect(_sync_skill_row_visibility.bind(slot, row))
	passive_panel = PanelContainer.new()
	passive_panel.name = "CharacterPassiveStatus"
	passive_panel.custom_minimum_size = Vector2(218, 110)
	passive_panel.add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	skill_bar_root.add_child(passive_panel)
	var passive_margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]: passive_margin.add_theme_constant_override("margin_" + edge, 10)
	passive_panel.add_child(passive_margin)
	var passive_column := VBoxContainer.new()
	passive_column.add_theme_constant_override("separation", 7)
	passive_margin.add_child(passive_column)
	divinity_words = Label.new()
	divinity_words.custom_minimum_size.x = 198
	divinity_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	divinity_words.add_theme_font_size_override("font_size", 17)
	divinity_words.add_theme_color_override("font_color", Color("e4caff"))
	passive_column.add_child(divinity_words)
	passive_progress = ProgressBar.new()
	passive_progress.custom_minimum_size.y = 7
	passive_progress.show_percentage = false
	passive_progress.max_value = 1.0
	passive_progress.step = 0.001
	passive_column.add_child(passive_progress)
	skill_stack.minimum_size_changed.connect(_layout_ui.call_deferred)

	day_clock = load("res://Scripts/UI/DayClock.gd").new()
	day_clock.name = "DayClock"
	day_clock.size = day_clock_size
	root.add_child(day_clock)

	boss_panel = Control.new()
	boss_panel.name = "BossHealthPanel"
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.hide()
	root.add_child(boss_panel)
	boss_name_label = Label.new()
	boss_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name_label.add_theme_font_size_override("font_size", 22)
	boss_name_label.add_theme_color_override("font_outline_color", Color("171c24"))
	boss_name_label.add_theme_constant_override("outline_size", 6)
	boss_panel.add_child(boss_name_label)
	boss_health_bar = HealthBar.new()
	boss_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_health_bar.position = Vector2(0, 32)
	boss_panel.add_child(boss_health_bar)

func _sync_skill_row_visibility(slot: Control, row: Control) -> void:
	row.visible = slot.visible

func _add_meter_icon(panel: Control, icon_name: String, texture: Texture2D, tooltip: String) -> void:
	var icon := TextureRect.new()
	icon.name = icon_name
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.tooltip_text = tooltip
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	icon.offset_left = -12.0
	icon.offset_right = 12.0
	icon.offset_top = 12.0
	icon.offset_bottom = 36.0

func get_order_exclusion_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if visible:
		for widget: Control in [day_clock, boss_panel, magic_panel, reputation_panel, dessert_recipe_card]:
			if is_instance_valid(widget) and widget.visible:
				rects.append(widget.get_global_rect().grow(12.0))
	return rects

func get_order_strip_right_edge() -> float:
	# Orders end before the fixed dessert recipe card and the resource meters.
	if is_instance_valid(dessert_recipe_card) and dessert_recipe_card.visible:
		return dessert_recipe_card.get_global_rect().position.x - 14.0
	return magic_panel.get_global_rect().position.x - 20.0

func set_dessert_recipe(dish_id: StringName) -> void:
	var normalized_id := dish_id if Items.is_dessert(dish_id) else &""
	if dessert_recipe_id == normalized_id and is_instance_valid(dessert_recipe_card) and dessert_recipe_card.has_meta("recipe_initialized"):
		return
	dessert_recipe_id = normalized_id
	if not is_instance_valid(dessert_recipe_card):
		return
	dessert_recipe_card.set_meta("recipe_initialized", true)
	for child: Node in dessert_recipe_body.get_children():
		dessert_recipe_body.remove_child(child)
		child.queue_free()
	if normalized_id == &"":
		dessert_recipe_icon.texture = null
		dessert_recipe_name.text = "无"
	else:
		dessert_recipe_icon.texture = Items.get_item_texture(normalized_id)
		dessert_recipe_name.text = Items.get_item_display_name(normalized_id)
		var recipe := RecipePresentation.build_recipe(normalized_id, false, 0.55)
		recipe.name = "DessertRecipeIcons"
		recipe.position = Vector2.ZERO
		recipe.size = dessert_recipe_body.size
		dessert_recipe_body.add_child(recipe)
	dessert_recipe_card.tooltip_text = "甜品配方：%s" % Items.get_item_display_name(normalized_id) if normalized_id != &"" else "甜品配方：未选择"
	call_deferred("_layout_ui")
	_on_order_exclusion_changed()

func _layout_ui() -> void:
	if root == null:
		return

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = root.size

	var bottom_y: float = viewport_size.y - bottom_margin - bottom_safe_padding
	gold_panel.position = Vector2(side_margin, bottom_y - gold_panel_size.y)
	if popular_strip != null:
		popular_strip.layout_in(viewport_size, bottom_y - gold_panel_size.y - 12, side_margin)
	var current_xp_panel_size := Vector2(xp_panel_width, xp_panel_size.y)
	xp_panel.position = Vector2(viewport_size.x - side_margin - current_xp_panel_size.x, bottom_y - current_xp_panel_size.y)
	xp_panel.size = current_xp_panel_size
	var status_y := status_top_margin
	var meter_scale := clampf((viewport_size.y - status_y - 160.0) / reputation_panel_size.y, 0.5, 1.0)
	reputation_panel.scale = Vector2.ONE * meter_scale
	magic_panel.scale = Vector2.ONE * meter_scale
	reputation_panel.position = Vector2(viewport_size.x - side_margin - reputation_panel_size.x * meter_scale, status_y)
	magic_panel.position = Vector2(reputation_panel.position.x - (day_clock_size.x + magic_panel_size.x) * meter_scale - 20.0, status_y)
	if dessert_recipe_card != null:
		var has_dessert := dessert_recipe_id != &""
		var card_extent := dessert_recipe_card_size if has_dessert else DESSERT_EMPTY_CARD_SIZE
		dessert_recipe_card.size = card_extent
		dessert_recipe_title.position = Vector2(12, 8)
		dessert_recipe_title.size = Vector2(card_extent.x - 24, 28)
		dessert_recipe_icon.visible = has_dessert
		dessert_recipe_icon.position = Vector2(12, 40)
		dessert_recipe_name.position = Vector2(64, 40) if has_dessert else Vector2(12, 38)
		dessert_recipe_name.size = Vector2(card_extent.x - 76, 46) if has_dessert else Vector2(card_extent.x - 24, 30)
		dessert_recipe_body.visible = has_dessert
		dessert_recipe_body.position = Vector2(12, 92)
		dessert_recipe_body.size = Vector2(card_extent.x - 24, card_extent.y - 102)
		for recipe: Control in dessert_recipe_body.get_children():
			recipe.size = dessert_recipe_body.size
		dessert_recipe_card.scale = Vector2.ONE * meter_scale
		dessert_recipe_card.position = Vector2(
			magic_panel.position.x - (card_extent.x + 16.0) * meter_scale,
			status_y + maxf((magic_panel_size.y - card_extent.y) * meter_scale * 0.5, 0.0)
		)
	if day_clock != null:
		day_clock.size = day_clock_size
		day_clock.scale = Vector2.ONE * meter_scale
		day_clock.position = Vector2(reputation_panel.position.x - day_clock_size.x * meter_scale - 10.0, status_y)
	if boss_panel != null:
		var boss_width := minf(600.0, viewport_size.x * 0.4)
		boss_panel.position = Vector2((viewport_size.x - boss_width) * 0.5, order_strip_height + 20.0)
		boss_panel.size = Vector2(boss_width, 54)
		boss_name_label.size = Vector2(boss_width, 30)
		boss_health_bar.size = Vector2(boss_width, 22)

	if skill_bar_root != null:
		var start_x: float = side_margin + gold_panel_size.x + skill_bar_left_gap_after_gold
		var skill_y: float = viewport_size.y - bottom_margin - bottom_safe_padding - skill_slot_size.y
		action_slot_dash.size = skill_slot_size
		skill_slot_small.size = skill_slot_size
		skill_slot_big.size = skill_slot_size
		action_slot_dash.position = Vector2(start_x, skill_y)
		var stack_y := bottom_y - maxf(skill_stack.get_combined_minimum_size().y, 2 * skill_slot_size.y + 6)
		skill_stack.size = skill_stack.get_combined_minimum_size()
		skill_stack.position = Vector2(438, stack_y)
		passive_panel.position = Vector2(skill_stack.position.x + skill_stack.size.x + 12, bottom_y - passive_panel.get_combined_minimum_size().y)
		passive_panel.size = passive_panel.get_combined_minimum_size()

func set_day_clock(remaining: float, total_duration: float, prepare_duration: float, phase_text: String, is_visible: bool = true, boss_day: bool = false, inactive: bool = false, phase_remaining: float = -1.0) -> void:
	if day_clock != null and day_clock.has_method("set_schedule"):
		day_clock.visible = is_visible
		day_clock.set_inactive(inactive)
		day_clock.set_schedule(remaining, total_duration, prepare_duration, phase_text, boss_day, phase_remaining)

func set_dash_state(cooldown_progress: float, remaining_seconds: float, key_label: String = "SP") -> void:
	if action_slot_dash != null:
		if last_dash_progress == cooldown_progress and last_dash_remaining == remaining_seconds and action_slot_dash.key_label_text == key_label:
			return
		last_dash_progress = cooldown_progress
		last_dash_remaining = remaining_seconds
		action_slot_dash.set_slot_state(cooldown_progress, remaining_seconds, key_label)

func set_small_skill_state(cooldown_progress: float, remaining_seconds: float, key_label: String = "U") -> void:
	if skill_slot_small != null:
		if last_small_progress == cooldown_progress and last_small_remaining == remaining_seconds and skill_slot_small.key_label_text == key_label:
			return
		last_small_progress = cooldown_progress
		last_small_remaining = remaining_seconds
		skill_slot_small.set_slot_state(cooldown_progress, remaining_seconds, key_label)

func set_big_skill_state(cooldown_progress: float, remaining_seconds: float, key_label: String = "I") -> void:
	if skill_slot_big != null:
		if last_big_progress == cooldown_progress and last_big_remaining == remaining_seconds and skill_slot_big.key_label_text == key_label:
			return
		last_big_progress = cooldown_progress
		last_big_remaining = remaining_seconds
		skill_slot_big.set_energy_state(cooldown_progress, remaining_seconds)

func sync_skill_states(player: Node) -> void:
	if is_instance_valid(player) and player.get("skill_controller") != null and small_skill_words != null:
		var skills: RefCounted = player.skill_controller
		var small_data: Dictionary = player.get_small_skill_display_data()
		var brief = preload("res://Scripts/UI/SkillHudText.gd")
		small_skill_words.text = brief.small(skills)
		pending_skill_words.text = brief.pending(skills)
		pending_skill_words.visible = not pending_skill_words.text.is_empty()
		big_skill_words.text = brief.big(skills)
		divinity_words.text = brief.passive(skills)
		divinity_words.visible = true
		passive_progress.visible = skills.divinity != null
		if skills.divinity != null:
			var defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
			if skill_slot_small.skill_icon != null: skill_slot_small.skill_icon.texture = load(defs.icon_path(skills.small.current_card))
			if skill_slot_big.skill_icon != null: skill_slot_big.skill_icon.texture = load(defs.icon_path(0))
			var stage: int = skills.divinity.stage()
			var power: float = skills.divinity.state().get("power", 0.0)
			var previous: float = defs.THRESHOLDS[stage - 1] if stage > 0 else 0.0
			var next: float = defs.THRESHOLDS[stage] if stage < 7 else (1500 + (floori((power - 1500) / 100) + 1) * 100)
			if stage == 7: previous = next - 100
			passive_progress.value = clampf((power - previous) / maxf(next - previous, 1.0), 0.0, 1.0)
		elif skills.nfertiti != null:
			var defs = preload("res://Scripts/Player/NefertitiSkillDefs.gd")
			if skill_slot_small.skill_icon != null: skill_slot_small.skill_icon.texture = load(defs.icon_path(&"small", skills.small.index()))
			if skill_slot_big.skill_icon != null: skill_slot_big.skill_icon.texture = load(defs.icon_path(&"big", skills.big.index()))
		passive_panel.tooltip_text = skills.divinity.summary() if skills.divinity != null else (skills.nfertiti.summary() if skills.nfertiti != null else "每次上菜掷骰，详细效果可在祝福与效果界面查看。")

	if player == null:
		return
	var small_progress: float = 1.0
	var small_remaining: float = 0.0
	var big_progress: float = 1.0
	var big_remaining: float = 0.0
	var dash_progress: float = 1.0
	var dash_remaining: float = 0.0
	if player.has_method("get_dash_cooldown_progress"):
		dash_progress = float(player.get_dash_cooldown_progress())
	if player.has_method("get_dash_cooldown_remaining"):
		dash_remaining = float(player.get_dash_cooldown_remaining())
	if player.has_method("get_small_skill_progress"):
		small_progress = float(player.get_small_skill_progress())
	if player.has_method("get_small_skill_remaining"):
		small_remaining = float(player.get_small_skill_remaining())
	if player.has_method("get_big_skill_progress"):
		big_progress = float(player.get_big_skill_progress())
	if player.has_method("get_big_skill_remaining"):
		big_remaining = float(player.get_big_skill_remaining())
	set_dash_state(dash_progress, dash_remaining, preload("res://Scripts/Input/GameKeys.gd").label(&"dash"))
	if player.has_method("get_dash_magic_cost"):
		var dash_cost: int = int(player.get_dash_magic_cost())
		if last_dash_cost != dash_cost:
			last_dash_cost = dash_cost
			action_slot_dash.set_magic_cost(dash_cost)
	set_small_skill_state(small_progress, small_remaining, preload("res://Scripts/Input/GameKeys.gd").label(&"skill_small"))
	var tooltip_changed := false
	var skill_id: StringName = &""
	var skill_cost: int = -1
	if player.has_method("get_small_skill_display_id") and player.has_method("get_small_skill_display_cost"):
		skill_id = player.get_small_skill_display_id()
		skill_cost = player.get_small_skill_display_cost()
	elif player.has_method("get_small_skill_display_data"):
		var skill_data: Dictionary = player.get_small_skill_display_data()
		skill_id = StringName(skill_data.id)
		skill_cost = int(skill_data.cost)
	if skill_cost >= 0:
		if last_small_skill_cost != skill_cost:
			last_small_skill_cost = skill_cost
			skill_slot_small.set_magic_cost(skill_cost)
		if last_small_skill_id != skill_id:
			last_small_skill_id = skill_id
			tooltip_changed = true
	set_big_skill_state(big_progress, big_remaining, preload("res://Scripts/Input/GameKeys.gd").label(&"skill_big"))
	if player.skill_controller.nfertiti != null:
		var small: RefCounted = player.skill_controller.small
		var free: bool = small.free_cast() or small.second_ready()
		if skill_slot_small.cost_label != null:
			skill_slot_small.cost_label.text = "免费" if free else ("−2" if small.index() == 5 else "−8%")
			skill_slot_small.cost_label.modulate = Color("8ed8f1") if small.index() == 5 else Color("efa6a1")
			skill_slot_small.cost_label.tooltip_text = "本次无消耗" if free else ("消耗2魔力" if small.index() == 5 else "消耗%d生命；不会致死" % small.health_cost())
		if player.skill_controller.big.recast_ready():
			skill_slot_big.cooldown_label.text = "再斩 ×%d" % player.skill_controller.big.casts_left
	var practice: bool = player.has_method("is_night_skill_practice") and player.is_night_skill_practice()
	tooltip_changed = tooltip_changed or last_skill_practice_mode != int(practice)
	last_skill_practice_mode = int(practice)
	if practice:
		if tooltip_changed:
			skill_slot_small.tooltip_text = "夜间试用：魔力会持续补足，仍显示正常消耗。"
			skill_slot_big.tooltip_text = "夜间试用：能量会持续补足，仍显示正常充能状态。"
	else:
		if tooltip_changed:
			skill_slot_small.tooltip_text = preload("res://Scripts/Input/GameKeys.gd").text(preload("res://Scripts/Player/SmallSkillDefs.gd").get_description(skill_id))
			skill_slot_big.tooltip_text = "大技能：通过工作、采集、击杀和上菜充能。"
	if player.skill_controller.nfertiti != null:
		skill_slot_small.tooltip_text = player.skill_controller.small.status_text()
		skill_slot_big.tooltip_text = player.skill_controller.big.status_text()

func _create_panel(panel_size: Vector2) -> Panel:
	var panel := Panel.new()
	panel.size = panel_size

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.12, 0.14, 0.18, 0.92)
	panel_style.border_color = Color(0.86, 0.88, 0.92, 0.9)
	panel_style.border_width_left = 2
	panel_style.border_width_top = 2
	panel_style.border_width_right = 2
	panel_style.border_width_bottom = 2
	panel_style.corner_radius_top_left = 8
	panel_style.corner_radius_top_right = 8
	panel_style.corner_radius_bottom_left = 8
	panel_style.corner_radius_bottom_right = 8
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	panel_style.shadow_size = 6
	preload("res://Scripts/UI/AtelierStyle.gd").finish(panel_style)
	panel.add_theme_stylebox_override("panel", panel_style)

	return panel

func _rebuild_magic_segments(maximum: int) -> void:
	if magic_fill_holder == null:
		return
	if magic_segments.size() == maximum:
		return
	for child in magic_fill_holder.get_children():
		child.queue_free()
	magic_segments.clear()
	magic_segment_fills.clear()
	var gap: float = minf(4.0, magic_bar_size.y / float(maximum) * 0.18)
	var segment_height: float = (magic_bar_size.y - gap * float(maximum - 1)) / float(maximum)
	for i in range(maximum):
		var segment := ColorRect.new()
		var y: float = magic_bar_size.y - (segment_height + gap) * float(i + 1) + gap
		segment.position = Vector2.ZERO + Vector2(0.0, y)
		segment.size = Vector2(magic_bar_size.x, segment_height)
		segment.color = Color(0.07, 0.13, 0.2, 1.0)
		magic_fill_holder.add_child(segment)
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := ColorRect.new()
		fill.name = "Fill"
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		segment.add_child(fill)
		segment.set_meta("fill", fill)
		magic_segments.append(segment)
		magic_segment_fills.append(fill)
	preload("res://Scripts/UI/BarHudStyle.gd").add_outline(magic_fill_holder)
