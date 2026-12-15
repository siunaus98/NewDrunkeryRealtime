extends SceneTree

const SelectionFlow = preload("res://Scripts/Progression/BlessingSelectionFlow.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
const Adapter = preload("res://Scripts/Core/LevelFlowInputAdapter.gd")
const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
var failures: Array[String] = []
var checks: int = 0

class PlayerProbe extends Node:
	var applied: Array[StringName] = []
	var accepts: bool = true
	var small_variant: StringName = &""
	var big_variant: StringName = &""
	func apply_blessing(id: StringName) -> bool:
		if not accepts:
			return false
		applied.append(id)
		return true
	func set_small_skill_variant(id: StringName) -> void:
		small_variant = id
	func set_big_skill_variant(id: StringName) -> void:
		big_variant = id

func _initialize() -> void:
	call_deferred("_run")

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

func _run() -> void:
	var selection: SelectionFlow = SelectionFlow.new()
	var progression: Progression = Progression.new()
	progression.reset(0, 0, 841)
	var context: Context = Context.new()
	var probe: PlayerProbe = PlayerProbe.new()
	root.add_child(probe)
	check(not selection.begin_blessings(context, progression), "Zero points cannot open blessings")
	check(not selection.confirm_blessing({"id": &"blessing_001"}, progression, probe), "Zero points cannot confirm a blessing")
	check(probe.applied.is_empty() and progression.get_owned_blessing_ids().is_empty(), "Rejected zero-point confirmation has no player or progression effects")
	progression.add_blessing_points(2)
	check(selection.begin_blessings(context, progression), "Available points open blessings")
	probe.accepts = false
	check(not selection.confirm_blessing({"id": &"blessing_001"}, progression, probe), "Rejected player effect cannot commit")
	check(progression.get_blessing_points() == 2 and progression.get_owned_blessing_ids().is_empty(), "Rejected effect preserves points and ownership")
	probe.accepts = true
	check(selection.confirm_blessing({"id": &"blessing_001"}, progression, probe), "Accepted blessing commits")
	check(progression.get_blessing_points() == 1 and progression.get_owned_blessing_ids() == [&"blessing_001"], "Accepted blessing consumes exactly one point and records ownership")
	check(not selection.begin_skill_upgrade(context, progression, &"small"), "No pending upgrade cannot open skills")
	progression.queue_skill_upgrade_for_completed_day(1)
	check(not selection.begin_skill_upgrade(context, progression, &"big"), "Wrong pending upgrade kind cannot open")
	check(selection.begin_skill_upgrade(context, progression, &"small"), "Pending small upgrade opens")
	check(selection.confirm_skill_upgrade({"id": &"rush_order"}, progression, probe).get("upgrade_kind") == &"small", "Upgrade confirmation uses the active kind")
	check(probe.small_variant == &"rush_order" and not progression.has_pending_skill_upgrade() and selection.active_skill_upgrade_kind == &"", "Upgrade updates player, consumes pending flag and clears routing")
	check(selection.confirm_skill_upgrade({"id": &"rush_order"}, progression, probe).is_empty(), "Completed upgrade cannot be consumed twice")
	probe.queue_free()
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	stop_ticks(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.progression_state.reset(12, 0, 842)
	flow.blessing_select_controller.clear_state()
	flow.skill_upgrade_select_controller.clear_state()
	flow.input_release_guard_active = false
	flow._close_blessing_select()
	flow._enter_blessing_select()
	check(flow.run_context.state == Context.LevelState.NIGHT_REST and not paused, "Zero points leave real night gameplay running")
	flow.progression_state.add_blessing_points(2)
	flow._enter_blessing_select()
	check(flow.run_context.state == Context.LevelState.BLESSING_SELECT and paused, "Real blessing overlay pauses gameplay")
	var first_id: StringName = StringName(flow.blessing_select_controller.get_selected_blessing().get("id", &""))
	flow._handle_flow_input_action(Adapter.Action.CONFIRM)
	check(flow.progression_state.get_blessing_points() == 1 and first_id in flow.get_owned_blessing_ids(), "First real confirmation records blessing and spends one point")
	check(flow.run_context.state == Context.LevelState.BLESSING_SELECT and paused, "Remaining point immediately opens another selection")
	check(StringName(flow.blessing_select_controller.get_selected_blessing().get("id", &"")) != first_id, "Consecutive selection provides a new blessing")
	flow._handle_flow_input_action(Adapter.Action.CONFIRM)
	check(flow.progression_state.get_blessing_points() == 0 and flow.get_owned_blessing_ids().size() == 2, "Second selection consumes the final point")
	check(flow.run_context.state == Context.LevelState.NIGHT_REST and not paused, "Final blessing closes overlay and resumes gameplay")
	flow.progression_state.add_blessing_points(1)
	flow.progression_state.queue_skill_upgrade_for_completed_day(1)
	flow.progression_state.queue_skill_upgrade_for_completed_day(3)
	flow._enter_blessing_select()
	check(flow.active_skill_upgrade_kind == &"small" and flow.progression_state.get_blessing_points() == 1, "Pending small skill precedes ordinary blessings")
	check(not flow.overlay_controller.get_blessing_timer_label().visible and not flow.overlay_controller.get_blessing_timer_bar_frame().visible, "Skill upgrade hides obsolete countdown widgets")
	check(flow.overlay_controller.get_blessing_cards_root().visible, "Skill upgrade cards remain visible without countdown widgets")
	flow._handle_flow_input_action(Adapter.Action.REFRESH)
	check(flow.active_skill_upgrade_kind == &"small" and flow.progression_state.get_skill_refreshes() == 2, "Refresh routes to skill choices and preserves active kind")
	var preserved: Array[Dictionary] = flow.skill_upgrade_select_controller.options.duplicate(true)
	flow._handle_flow_input_action(Adapter.Action.CANCEL)
	check(flow.active_skill_upgrade_kind == &"" and flow.progression_state.has_pending_skill_upgrade() and not paused, "Cancel clears active kind while preserving pending reward")
	flow._enter_blessing_select()
	check(flow.active_skill_upgrade_kind == &"small" and flow.skill_upgrade_select_controller.options == preserved, "Reopening cancelled skill selection preserves cards")
	var small_id: StringName = StringName(flow.skill_upgrade_select_controller.get_selected().get("id", &""))
	flow._handle_flow_input_action(Adapter.Action.CONFIRM)
	check(flow.progression_state.small_skill_variant == small_id and flow.active_skill_upgrade_kind == &"", "Real small skill commits and clears active kind")
	check(flow.run_context.state == Context.LevelState.NIGHT_REST and not paused and flow.progression_state.get_blessing_points() == 1, "Skill confirmation returns to night without spending blessing points")
	flow._enter_blessing_select()
	check(flow.active_skill_upgrade_kind == &"big", "Next pending big skill still precedes ordinary blessings")
	var big_id: StringName = StringName(flow.skill_upgrade_select_controller.get_selected().get("id", &""))
	flow._handle_flow_input_action(Adapter.Action.CONFIRM)
	check(flow.progression_state.big_skill_variant == big_id and not flow.progression_state.has_pending_skill_upgrade(), "Real big skill consumes the remaining pending upgrade")
	flow._enter_blessing_select()
	check(flow.active_skill_upgrade_kind == &"" and not flow.blessing_select_controller.get_selected_blessing().is_empty(), "Ordinary blessings resume after pending skills")
	flow._handle_flow_input_action(Adapter.Action.REFRESH)
	check(flow.progression_state.get_blessing_refreshes() == 2 and flow.progression_state.get_skill_refreshes() == 2, "Ordinary refresh spends only blessing refreshes")
	var blessing_cards: Array[Dictionary] = flow.blessing_select_controller.blessing_options.duplicate(true)
	flow._handle_flow_input_action(Adapter.Action.CANCEL)
	flow._enter_blessing_select()
	check(flow.blessing_select_controller.blessing_options == blessing_cards, "Cancelled blessing selection preserves cards on reopen")
	flow._close_blessing_select()
	flow.blessing_select_controller.clear_state()
	for blessing: Dictionary in Blessings.create_default_blessings():
		flow.progression_state.mark_blessing_seen(StringName(blessing.get("id", &"")))
	flow._enter_blessing_select()
	check(flow.run_context.state == Context.LevelState.NIGHT_REST and not paused and flow.progression_state.get_blessing_points() == 1, "Exhausted blessing pool closes immediately without spending points")
	flow.progression_state.queue_skill_upgrade_for_completed_day(1)
	flow._enter_blessing_select()
	flow._enter_night_rest()
	check(flow.active_skill_upgrade_kind == &"", "Night reset clears obsolete skill input routing")
	paused = false
	main.queue_free()
	await process_frame
	print("BLESSING SELECTION FLOW: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
