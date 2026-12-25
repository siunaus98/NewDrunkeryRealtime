extends RefCounted

## Every arrival is admitted or joins FIFO; every queued guest has a clock.
const LOST_REPUTATION: int = 30
var waiting_guests: Array[Dictionary] = []
var visits: int = 0
var unserved_at_closing: bool = false

func reset() -> void:
	close()
	visits = 0
	unserved_at_closing = false

func close() -> void:
	# Closing releases waiting visitors without a service-failure penalty.
	unserved_at_closing = unserved_at_closing or not waiting_guests.is_empty()
	waiting_guests.clear()

func snapshot() -> Dictionary:
	var first: Dictionary = waiting_guests.front() if not waiting_guests.is_empty() else {}
	return {"waiting": not first.is_empty(), "count": waiting_guests.size(),
		"visit": first.get("visit", 0), "remaining": first.get("remaining", 0.0),
		"duration": first.get("duration", 1.0)}

func tick(delta: float, schedule: RefCounted, can_seat: Callable, seat: Callable, wait_duration: float = 75.0, decay: float = 1.0) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var elapsed := maxf(delta, 0.0)
	var rate := maxf(decay, 0.0)
	var seated_this_tick := false
	var course_count := 1
	# Consume arrival/expiry deadlines in time order, including slow frames.
	while true:
		for i: int in range(waiting_guests.size() - 1, -1, -1):
			if float(waiting_guests[i].remaining) <= 0.00001:
				events.append({"type": &"lost", "visit": waiting_guests[i].visit, "reason": &"timeout"})
				waiting_guests.remove_at(i)
		if not waiting_guests.is_empty() and not seated_this_tick and can_seat.call():
			var queued_guest: Dictionary = waiting_guests.pop_front()
			course_count = int(seat.call(queued_guest))
			seated_this_tick = true
		if schedule.remaining <= 0.00001:
			visits += 1
			var guest := {"visit": visits, "duration": maxf(wait_duration, 0.001), "remaining": maxf(wait_duration, 0.001)}
			course_count = 1
			if waiting_guests.is_empty() and not seated_this_tick and can_seat.call():
				course_count = int(seat.call(guest))
				seated_this_tick = true
			else:
				waiting_guests.append(guest)
				events.append({"type": &"waiting", "visit": visits})
			schedule.arrived(course_count)
		if elapsed <= 0.00001:
			break
		var step: float = minf(elapsed, schedule.remaining)
		if rate > 0.0:
			for guest: Dictionary in waiting_guests:
				step = minf(step, float(guest.remaining) / rate)
		elapsed = maxf(elapsed - step, 0.0)
		schedule.tick(step)
		for guest: Dictionary in waiting_guests:
			guest.remaining = maxf(float(guest.remaining) - step * rate, 0.0)
	return events
