extends RefCounted

## Shared by the run and its daily context; snapshots store this one balance.
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const MAXIMUM := 1000
const PERFECT_RECOVERY := 100
const UNACCEPTED_LOSS := 30
const BOSS_FIRST_LOSS := 3
const BOSS_LOSS_INCREMENT := 1
const BOSS_RAMP_SECONDS := 5
var maximum: int = MAXIMUM
var current: int = MAXIMUM

func reset() -> void:
	maximum = MAXIMUM
	current = MAXIMUM

func snapshot() -> Dictionary:
	return {"current": current, "maximum": maximum}

func restore(data: Dictionary) -> void:
	maximum = MAXIMUM
	current = clampi(int(data.get("current", MAXIMUM)), 0, maximum)

func recover(amount: int) -> int:
	var before := current
	current = clampi(current + maxi(amount, 0), 0, maximum)
	return current - before

static func boss_penalty(tick_index: int) -> int:
	var stage := floori(maxi(tick_index, 0) / float(BOSS_RAMP_SECONDS))
	return BOSS_FIRST_LOSS + stage * BOSS_LOSS_INCREMENT

static func boss_modified_penalty(tick_index: int, multiplier: float) -> int:
	# Spread each old five-second rounded loss across five one-second payments.
	# Rounding each payment independently would increase the original total.
	var second_in_stage := maxi(tick_index, 0) % BOSS_RAMP_SECONDS + 1
	var rate := boss_penalty(tick_index)
	var scale := maxf(multiplier, 0.0)
	return ceili(float(rate * second_in_stage) * scale) - ceili(float(rate * (second_in_stage - 1)) * scale)

static func failure_penalty(remaining_orders: Array, accepted: bool, elite: bool) -> int:
	if not accepted: return UNACCEPTED_LOSS
	var grade := 1
	for order: Dictionary in remaining_orders:
		grade = maxi(grade, Items.get_dish_difficulty(StringName(order.get("dish_item_id", &""))))
	return int(([50, 65, 80] if elite else [30, 40, 50])[clampi(grade, 1, 3) - 1])

static func serving_recovery(order: Dictionary) -> int:
	if bool(order.get("rewards_disabled", false)): return 0
	if int(order.get("gold_reward", 0)) <= 0 and int(order.get("xp_reward", 0)) <= 0: return 0
	var dish := StringName(order.get("dish_item_id", &""))
	if not Items.is_dish(dish): return 0
	if Items.is_boss_dish(dish): return 12
	var index := clampi(Items.get_dish_difficulty(dish), 1, 3) - 1
	return int(([2, 4, 6] if Items.is_drink(dish) else [3, 5, 8])[index])
