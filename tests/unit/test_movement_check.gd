extends TestCase

const DT: float = 1.0 / 120.0


func _state(tick: int, position: Vector3, velocity: Vector3) -> BikeState:
	var s: BikeState = BikeState.new()
	s.tick = tick
	s.position = position
	s.linear_velocity = velocity
	return s


## Five minutes of hard but possible riding: full drive, braking, turns, downhill runs,
## ramps, landings and dead stops. One state per physics step.
func _honest_ride(rng: RandomNumberGenerator) -> Array[BikeState]:
	var states: Array[BikeState] = []
	var position: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO
	var heading: float = 0.0
	var airborne: bool = false
	var mode: int = 0
	var slope: float = 0.0
	for tick: int in 120 * 300:
		if tick % 90 == 0:
			mode = rng.randi_range(0, 5)
			slope = rng.randf_range(-0.6, 0.6)
		if airborne:
			velocity.y -= 9.81 * DT
			if position.y + velocity.y * DT <= 0.0 and velocity.y < 0.0:
				airborne = false
				position.y = 0.0
				velocity.y = 0.0
		else:
			var speed: float = Vector2(velocity.x, velocity.z).length()
			heading += rng.randf_range(-1.0, 1.0) * DT
			if mode <= 2:
				speed += (8.5 + 9.81 * 0.4) * DT # hard drive, downhill
			elif mode == 3:
				speed = maxf(speed - 9.0 * DT, 0.0)
			speed = minf(speed, 55.0)
			velocity = Vector3(sin(heading) * speed, 0.0, -cos(heading) * speed)
			if mode == 4 and tick % 90 == 0:
				velocity.y = speed * absf(slope) # ramp
				airborne = velocity.y > 0.5
			elif mode == 5 and tick % 90 == 0:
				velocity = Vector3.ZERO # hit a tree
		position += velocity * DT
		states.append(_state(tick, position, velocity))
	return states


func test_honest_play_is_accepted() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	var states: Array[BikeState] = _honest_ride(rng)
	var check_move: MovementCheck = MovementCheck.new()
	for longest_gap: int in [1, 4, 30, 120]:
		var index: int = 0
		var flagged: int = 0
		while true:
			var next: int = index + (longest_gap if longest_gap < 5 else rng.randi_range(1, longest_gap))
			if next >= states.size():
				break
			var result: StringName = check_move.check(states[index], states[next])
			if result != &"ok":
				flagged += 1
				if flagged == 1:
					check(false, "gap %d flagged %s at tick %d" % [longest_gap, result, index])
			index = next
		check(flagged == 0, "gap %d: %d honest moves flagged" % [longest_gap, flagged])


func test_long_fall_and_dead_stop_are_legal() -> void:
	var m: MovementCheck = MovementCheck.new()
	var a: BikeState = _state(0, Vector3(0, 500, 0), Vector3(30, -20, 0))
	var b: BikeState = _state(120, Vector3(30, 475.1, 0), Vector3(30, -29.81, 0))
	check(m.check(a, b) == &"ok", "fall: %s" % m.check(a, b))
	var moving: BikeState = _state(0, Vector3.ZERO, Vector3(50, 0, 0))
	var stopped: BikeState = _state(4, Vector3(0.4, 0, 0), Vector3.ZERO)
	check(m.check(moving, stopped) == &"ok", "crash: %s" % m.check(moving, stopped))


func test_cheats_are_named() -> void:
	var m: MovementCheck = MovementCheck.new()
	var still: BikeState = _state(1000, Vector3.ZERO, Vector3.ZERO)
	var cruise: BikeState = _state(1000, Vector3.ZERO, Vector3(40, 0, 0))
	# previous, next, expected
	var cases: Array = [
		[still, _state(1000, Vector3.ZERO, Vector3.ZERO), &"bad_tick"],
		[still, _state(996, Vector3.ZERO, Vector3.ZERO), &"bad_tick"],
		[still, _state(1000000, Vector3(5000, 0, 0), Vector3.ZERO), &"bad_tick"],
		[still, _state(1004, Vector3(NAN, 0, 0), Vector3.ZERO), &"not_finite"],
		[still, _state(1004, Vector3.ZERO, Vector3(0, INF, 0)), &"not_finite"],
		[cruise, _state(1004, Vector3(2.5, 0, 0), Vector3(95, 0, 0)), &"too_fast"],
		[cruise, _state(1004, Vector3(100, 0, 0), Vector3(40, 0, 0)), &"teleport"],
		[still, _state(1120, Vector3(0, 0, -40), Vector3.ZERO), &"teleport"],
		[still, _state(1004, Vector3(0, 30, 0), Vector3.ZERO), &"teleport"],
		# Speed hack: 90 m/s of travel while reporting a legal velocity.
		[cruise, _state(1120, Vector3(90, 0, 0), Vector3(40, 0, 0)), &"teleport"],
		[still, _state(1004, Vector3.ZERO, Vector3(30, 0, 0)), &"impossible_acceleration"],
		[still, _state(1120, Vector3(5, 0, 0), Vector3(45, 0, 0)), &"impossible_acceleration"],
		[still, _state(1004, Vector3.ZERO, Vector3(0, 25, 0)), &"impossible_acceleration"]]
	for i: int in cases.size():
		var got: StringName = m.check(cases[i][0], cases[i][1])
		check(got == cases[i][2], "case %d: got %s, expected %s" % [i, got, cases[i][2]])
	var bad_rotation: BikeState = _state(1004, Vector3.ZERO, Vector3.ZERO)
	bad_rotation.rotation = Quaternion(NAN, 0, 0, 1)
	check(m.check(still, bad_rotation) == &"not_finite", "rotation")
	var zero_quat: BikeState = _state(1004, Vector3.ZERO, Vector3.ZERO)
	zero_quat.rotation = Quaternion(0, 0, 0, 0)
	check(m.check(still, zero_quat) == &"not_finite", "zero quaternion")
	var bad_throttle: BikeState = _state(1004, Vector3.ZERO, Vector3.ZERO)
	bad_throttle.throttle = NAN
	check(m.check(still, bad_throttle) == &"not_finite", "nan throttle")
