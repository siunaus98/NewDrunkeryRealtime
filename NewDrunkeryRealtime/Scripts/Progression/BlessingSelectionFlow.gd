extends RefCounted

const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")

var active_skill_upgrade_kind: StringName = &""

func clear() -> void:
	active_skill_upgrade_kind = &""

func begin_blessings(context: LevelContext, progression: RunProgressionState) -> bool:
	if context == null or progression == null or progression.get_blessing_points() <= 0:
		return false
	active_skill_upgrade_kind = &""
	return true

func begin_skill_upgrade(context: LevelContext, progression: RunProgressionState, kind: StringName) -> bool:
	if context == null or progression == null or kind not in [&"small", &"big"]:
		return false
	if not progression.has_pending_skill_upgrade() or progression.get_pending_skill_upgrade_kind() != kind:
		return false
	active_skill_upgrade_kind = kind
	return true

func confirm_blessing(data: Dictionary, progression: RunProgressionState, player: Node) -> bool:
	if data.is_empty() or progression == null or not is_instance_valid(player) or not player.has_method("apply_blessing"):
		return false
	if progression.get_blessing_points() <= 0:
		return false
	var blessing_id: StringName = StringName(data.get("id", &""))
	if not progression.can_add_blessing(blessing_id) or not preload("res://Scripts/Progression/BlessingEligibility.gd").can_offer(preload("res://Scripts/Progression/BlessingDefs.gd").get_definition(blessing_id), progression, player):
		return false
	if not player.apply_blessing(blessing_id):
		return false
	progression.add_blessing(blessing_id)
	return progression.spend_blessing_point()

func confirm_skill_upgrade(data: Dictionary, progression: RunProgressionState, player: Node) -> Dictionary:
	if data.is_empty() or progression == null:
		return {}
	var kind: StringName = StringName(data.get("upgrade_kind", active_skill_upgrade_kind))
	var variant_id: StringName = StringName(data.get("id", &""))
	if kind == &"" or variant_id == &"" or not progression.apply_skill_upgrade(kind, variant_id):
		return {}
	if is_instance_valid(player):
		if kind == &"small" and player.has_method("set_small_skill_variant"):
			player.set_small_skill_variant(variant_id)
		elif kind == &"big" and player.has_method("set_big_skill_variant"):
			player.set_big_skill_variant(variant_id)
	active_skill_upgrade_kind = &""
	return {"upgrade_kind": kind, "id": variant_id}
