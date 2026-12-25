extends RefCounted

## Shared penalty content. Daily ranks are independent of permanent tiers.
const ROWS := {
	&"enemy_move": ["躁动兽群", "敌人移动速度", [0.20, 0.40], [0.10, 0.15, 0.20]],
	&"enemy_attack": ["凶猛兽群", "敌人攻击伤害", [0.30, 0.60], [0.20, 0.30, 0.40]],
	&"forage": ["采集受阻", "采集效率", [-0.15, -0.30], [-0.10, -0.15, -0.20]],
	&"facility": ["设施迟滞", "非料理设施效率", [-0.10, -0.20], [-0.05, -0.08, -0.12]],
	&"cooking": ["灶台迟滞", "料理台效率", [-0.20, -0.40], [-0.10, -0.15, -0.20]],
	&"patience_decay": ["急性子客人", "普通与精英客人耐心下降速度", [0.10, 0.20], [0.05, 0.08, 0.12]],
	&"reputation": ["苛刻评价", "客人造成的声望损失", [0.25, 0.50], [0.12, 0.18, 0.24]],
	&"move": ["沉重步伐", "玩家移动速度", [-0.10, -0.20], [-0.05, -0.08, -0.12]],
	&"magic_regen": ["魔力滞流", "魔力自然恢复速度", [-0.15, -0.30], [-0.08, -0.12, -0.16]],
	&"dash_distance": ["短促冲刺", "基础冲刺距离", [-0.15, -0.30], [-0.08, -0.12, -0.16]]
}

static func effect(key: StringName, tier: int, daily: bool = false, scale: float = 1.0) -> Dictionary:
	var row: Array = ROWS[key]
	var values: Array = row[2] if daily else row[3]
	var amount: float = float(values[clampi(tier - 1, 0, values.size() - 1)]) * scale
	return {"key": key, "tier": tier, "title": row[0], "multiplier": 1.0 + amount,
		"description": "%s %s%s%%" % [row[1], "+" if amount > 0 else "", String.num(amount * 100.0, 1).trim_suffix(".0")],
		"penalty": true}

static func bucket(tier: int) -> String:
	return str(tier)

static func migrate(entry: Dictionary) -> Dictionary:
	var result := entry.duplicate(true)
	if StringName(result.get("key", &"")) == &"patience":
		result.key = &"patience_decay"
		result.multiplier = 1.0 / maxf(float(result.get("multiplier", 1.0)), 0.01)
		result.description = "普通与精英客人耐心下降速度 %+.1f%%" % [(float(result.multiplier) - 1.0) * 100.0]
	if StringName(result.get("key", &"")) == &"work" and float(result.get("multiplier", 1.0)) < 1.0:
		result.key = &"cooking"
		result.description = "料理台效率 %+.1f%%" % [(float(result.multiplier) - 1.0) * 100.0]
	return result

static func draw(tier: int, rng: RandomNumberGenerator, seen: Dictionary, daily: bool = false, scale: float = 1.0, excluded: Array = []) -> Dictionary:
	var used: Array = seen.get(bucket(tier), [])
	var candidates: Array = ROWS.keys().filter(func(key: StringName) -> bool: return not used.has(String(key)) and not excluded.has(key))
	if candidates.is_empty(): return {}
	return effect(StringName(candidates[rng.randi_range(0, candidates.size() - 1)]), tier, daily, scale)

static func mark_seen(seen: Dictionary, entry: Dictionary, tier: int = -1) -> void:
	if entry.is_empty(): return
	var key := bucket(int(entry.tier) if tier < 0 else tier)
	var used: Array = seen.get(key, []).duplicate()
	var axis := String(entry.key)
	if not used.has(axis): used.append(axis)
	seen[key] = used
