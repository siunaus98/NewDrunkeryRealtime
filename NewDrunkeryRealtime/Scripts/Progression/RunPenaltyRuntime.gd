extends RefCounted

## Runtime query shared by authored and purchased facilities.
static func factor(node: Node, key: StringName) -> float:
	if Engine.is_editor_hint(): return 1.0
	var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(node)
	var flow: Node = refs.get_level_flow_controller() if refs != null else null
	return float(flow.get_run_modifier_multiplier(key)) if flow != null else 1.0
