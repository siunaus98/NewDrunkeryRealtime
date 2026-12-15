extends RefCounted

## Multipliers are stored as 1 + bonus for existing data compatibility.
## Combine ordinary bonuses before applying a separate total-stat layer.
static func add(multipliers: Array) -> float:
	var result := 1.0
	for multiplier in multipliers:
		result += float(multiplier) - 1.0
	return result

static func value(base: float, fixed: float = 0.0, ordinary: float = 1.0, total: float = 1.0) -> float:
	return (base + fixed) * maxf(ordinary, 0.01) * maxf(total, 0.01)

static func reduction(current: float, additional: float) -> float:
	return 1.0 - (1.0 - clampf(current, 0.0, 1.0)) * (1.0 - clampf(additional, 0.0, 1.0))
