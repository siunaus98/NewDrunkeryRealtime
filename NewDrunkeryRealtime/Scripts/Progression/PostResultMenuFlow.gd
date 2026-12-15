extends RefCounted

const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")

enum Next { DONE, MENU, GLOBAL_MODIFIER, REWARDS }

var step: int = -1
var committed_drink: StringName = &""

func reset() -> void:
	step = -1
	committed_drink = &""

func begin() -> void:
	step = 0
	committed_drink = &""

func advance(progression: RunProgressionState, _offer_count: int) -> Next:
	if progression == null:
		return Next.DONE
	# Event exchanges remain explicit choices. Ordinary daily recipes are
	# granted automatically; discard stale offers from the old settlement flow.
	if progression.pending_menu_offer_kind == &"event" and progression.has_pending_menu_offer():
		return Next.MENU
	progression._clear_pending_menu_offer()
	progression.grant_daily_menu_rewards(progression.day_index)
	if step == 0 and not progression.get_daily_menu_rewards(progression.day_index).is_empty():
		step = 1
		return Next.REWARDS
	step = -1
	return Next.GLOBAL_MODIFIER if progression.modifiers.needs_global_choice(progression.day_index) else Next.DONE

func choose_offer(progression: RunProgressionState, offer_index: int, replace_index: int, mandatory: bool) -> bool:
	if progression == null:
		return false
	var drink: StringName = &""
	if mandatory and progression.pending_menu_offer_kind == &"drink" and offer_index >= 0 and offer_index < progression.pending_menu_offer_ids.size():
		drink = progression.pending_menu_offer_ids[offer_index]
	var event := progression.pending_menu_offer_kind == &"event"
	if not (progression.choose_menu_offer(offer_index, replace_index) if event else progression.unlock_menu_offer(offer_index)):
		return false
	if drink != &"":
		committed_drink = drink
	return true

func return_to_drink(_progression: RunProgressionState, _offer_count: int) -> bool:
	return false

func get_title(progression: RunProgressionState) -> String:
	return "营业结算：解锁酒水" if progression != null and progression.has_pending_drink_offer() else "营业结算：解锁菜品"

func get_offer_header(progression: RunProgressionState) -> String:
	return "学习一种酒水" if progression != null and progression.has_pending_drink_offer() else "学习一道菜谱"
