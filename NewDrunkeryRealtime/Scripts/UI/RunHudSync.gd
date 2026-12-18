extends RefCounted

const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")
const CustomerArrivalTraffic = preload("res://Scripts/Orders/CustomerArrivalTraffic.gd")

# Read the host's current values on each call; never retain run or scene refs.
func update_status(
	hud: CanvasLayer, context: LevelContext, progression: RunProgressionState,
	player: Node, magic_current: int, magic_max: int,
	regen_remaining: float, regen_interval: float
) -> void:
	if not is_instance_valid(hud):
		return
	hud.update_run_status(context, progression, player, magic_current, magic_max)
	var daytime: bool = context != null and context.state in [LevelContext.LevelState.PREPARE_PHASE, LevelContext.LevelState.WAVE_ACTIVE, LevelContext.LevelState.WAVE_BREAK]
	var recovering: bool = daytime and magic_current < magic_max
	hud.set_magic_recovery_progress(clampf(1.0 - regen_remaining / maxf(regen_interval, 0.01), 0.0, 1.0) if recovering else 0.0)

func update_day_clock(
	hud: CanvasLayer, context: LevelContext, _order_manager: Node,
	remaining: float, prepare_duration: float, service_duration: float, prepare_remaining: float = -1.0
) -> void:
	if not is_instance_valid(hud):
		return
	if context != null and context.boss_arrival_countdown_remaining >= 0.0:
		hud.set_day_clock(remaining, prepare_duration + service_duration, prepare_duration,
			"BOSS即将到来", true, true, false, context.boss_arrival_countdown_remaining)
		return
	if _order_manager != null and _order_manager.get("banquet_active") == true:
		hud.day_clock.visible = true
		hud.day_clock.set_inactive(false)
		hud.day_clock.set_banquet(_order_manager.get_special_guest_clock())
		return
	hud.update_day_clock(context, remaining, prepare_duration, service_duration, prepare_remaining)

func update_queue(hud: CanvasLayer, traffic: CustomerArrivalTraffic, state: int, remaining: float, tutorial_mode: bool, accepting_customers: bool = false) -> void:
	if is_instance_valid(hud):
		hud.update_queue(traffic.snapshot(), state == LevelContext.LevelState.WAVE_ACTIVE and (remaining > 0.0 or accepting_customers) and not tutorial_mode)

func update_debug(
	overlay: Node, context: LevelContext, progression: RunProgressionState,
	groups: Array[Dictionary], active_group_index: int,
	prepare_remaining: float, wave_break_remaining: float
) -> void:
	if not is_instance_valid(overlay):
		return
	var selected_group_name: String = "无"
	if context == null and active_group_index >= 0 and active_group_index < groups.size():
		selected_group_name = String(groups[active_group_index].get("display_name", ""))
	overlay.update_debug_status(context, progression, selected_group_name, prepare_remaining, wave_break_remaining)
