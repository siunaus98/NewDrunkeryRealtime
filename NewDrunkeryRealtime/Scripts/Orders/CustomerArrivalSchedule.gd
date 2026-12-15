extends RefCounted

# Each gap stays near its configured mean. Multi-course guests lengthen the
# following gap so arrival pressure reflects the service they require.
var rng := RandomNumberGenerator.new()
var mean_interval: float = 20.0
var remaining: float = 0.0

func reset(customers_per_minute: float = 2.5, seed_value: int = -1) -> void:
	mean_interval = 60.0 / maxf(customers_per_minute, 0.1)
	remaining = 0.0
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value

func tick(delta: float) -> bool:
	remaining = maxf(remaining - maxf(delta, 0.0), 0.0)
	return remaining <= 0.0

static func course_interval_multiplier(course_count: int) -> float:
	return [1.0, 1.0, 1.2, 1.4][clampi(course_count, 1, 3)]

func arrived(course_count: int = 1) -> void:
	var spread := 0.7 if rng.randf() < 0.1 else 0.5
	var budget := mean_interval * course_interval_multiplier(course_count)
	remaining = budget * rng.randf_range(1.0 - spread, 1.0 + spread)
