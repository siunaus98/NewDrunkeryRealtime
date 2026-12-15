class_name BlessingDefs
extends RefCounted

const Catalog = preload("res://Scripts/Progression/BlessingCatalog.gd")
const MOVE_SPEED_ID: StringName = &"blessing_002"
const ATTACK_DAMAGE_ID: StringName = &"blessing_001"
const DASH_RECOVERY_ID: StringName = &"blessing_069"
static var _by_id: Dictionary = {}
static var _by_title: Dictionary = {}

static func _ensure_lookup() -> void:
	if not _by_id.is_empty(): return
	for data in Catalog.BLESSINGS:
		_by_id[data.id] = data
		_by_title[data.title] = data.id

static func create_default_blessings() -> Array[Dictionary]:
	return Catalog.all()

static func get_description(data: Dictionary, detailed: bool = false) -> String:
	return String(data.get("description" if detailed else "summary", data.get("description", "")))

static func get_definition(id: StringName) -> Dictionary:
	_ensure_lookup()
	return Dictionary(_by_id.get(id, {})).duplicate(true)

static func is_valid_id(id: StringName) -> bool:
	return not get_definition(id).is_empty()

static func get_id_by_title(title: String) -> StringName:
	_ensure_lookup()
	return StringName(_by_title.get(title, &""))

static func is_ultimate_title(title: String) -> bool:
	return title in ["气运加身", "黄龙", "美食编辑之魂"]
