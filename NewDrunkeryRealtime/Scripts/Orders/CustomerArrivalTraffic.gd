extends RefCounted

## Every arrival is admitted or joins FIFO; every queued guest has a clock.
const LOST_REPUTATION: int = 30
const LAST_CALL_SECONDS: float = 5.0
var waiting_guests: Array[Dictionary] = []
var visits: int = 0
var unserved_at_closing: bool = false
var arrivals_closed: bool = false

func reset() -> void:
	close()
	visits = 0
	unserved_at_closing = false
	arrivals_closed = false

func close() -> void:
	# Closing releases waiting visitors without a service-failure penalty.
	unserved_at_closing = unserved_at_closing or not waiting_guests.is_empty()
	waiting_guests.clear()
	arrivals_closed = true

func snapshot() -> Dictionary:
	var first: Dictionary = waiting_guests.front() if not waiting_guests.is_empty() else {}
	return {"waiting": not first.is_empty(), "count": waiting_guests.size(),
		"visit": first.get("visit", 0), "remaining": first.get("remaining", 0.0),
		"duration": first.get("duration", 1.0)}

func tick(delta: float, schedule: RefCounted, can_seat: Callable, seat: Callable, wait_duration: float = 75.0, decay: float = 1.0, last_call_in: float = INF, can_admit_last_guest: Callable = Callable()) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var elapsed := maxf(delta, 0.0)
	var rate := maxf(decay, 0.0)
	var seated_this_tick := false
	var course_count := 1
	# Consume arrival/expiry deadlines in time order, including slow frames.
	while true:
		# Bring a deadline in the final five seconds forward to the boundary.
		# Recheck after each arrival so large frames obey the same rule.
		if not arrivals_closed and is_finite(last_call_in) and schedule.remaining <= last_call_in + LAST_CALL_SECONDS:
			schedule.remaining = minf(schedule.remaining, maxf(last_call_in, 0.0))
		for i: int in range(waiting_guests.size() - 1, -1, -1):
			if float(waiting_guests[i].remaining) <= 0.00001:
				events.append({"type": &"lost", "visit": waiting_guests[i].visit, "reason": &"timeout"})
				waiting_guests.remove_at(i)
		var last_guest_due := false
		if not arrivals_closed and last_call_in <= 0.00001:
			last_guest_due = schedule.remaining <= 0.00001 and waiting_guests.is_empty() and (not can_admit_last_guest.is_valid() or can_admit_last_guest.call())
			arrivals_closed = true
		if not waiting_guests.is_empty() and not seated_this_tick and can_seat.call():
			var queued_guest: Dictionary = waiting_guests.pop_front()
			course_count = int(seat.call(queued_guest))
			seated_this_tick = true
		if (not arrivals_closed or last_guest_due) and schedule.remaining <= 0.00001:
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
		var step: float = elapsed if arrivals_closed else minf(elapsed, schedule.remaining)
		if not arrivals_closed: step = minf(step, maxf(last_call_in, 0.0))
		if rate > 0.0:
			for guest: Dictionary in waiting_guests:
				step = minf(step, float(guest.remaining) / rate)
		elapsed = maxf(elapsed - step, 0.0)
		if not arrivals_closed: schedule.tick(step)
		last_call_in -= step
		for guest: Dictionary in waiting_guests:
			guest.remaining = maxf(float(guest.remaining) - step * rate, 0.0)
	return events
