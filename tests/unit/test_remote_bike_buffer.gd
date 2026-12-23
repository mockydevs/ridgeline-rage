extends TestCase


func _state(tick: int, position: Vector3, velocity: Vector3 = Vector3.ZERO) -> BikeState:
	var s: BikeState = BikeState.new()
	s.tick = tick
	s.position = position
	s.linear_velocity = velocity
	return s


func test_empty_and_clear() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	check(buffer.sample(0.0) == null, "empty sample")
	buffer.push(_state(10, Vector3.ONE))
	check(buffer.newest_tick() == 10, "newest")
	buffer.clear()
	check(buffer.sample(10.0) == null, "cleared sample")


func test_out_of_order_and_duplicates() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	var velocity: Vector3 = Vector3(12, 0, 0)
	for tick: int in [120, 0, 60, 60, 180, 30]:
		buffer.push(_state(tick, Vector3(tick * 0.1, 0, 0), velocity))
	check(buffer.newest_tick() == 180, "newest")
	for tick: float in [0.0, 15.0, 45.0, 90.0, 150.0, 180.0]:
		check_near(buffer.sample(tick).position.x, tick * 0.1, 0.001, "x at %d" % tick)


func test_memory_is_bounded_and_keeps_the_newest() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	for i: int in 2000:
		buffer.push(_state(i * 4, Vector3(i, 0, 0), Vector3(30, 0, 0)))
	check(buffer.newest_tick() == 1999 * 4, "newest")
	# The oldest retained state is what an ancient render time returns.
	check(buffer.sample(0.0).position.x > 1800.0, "old states were not dropped")
	buffer.push(_state(1, Vector3(-5, 0, 0)))
	check(buffer.sample(0.0).position.x > 1800.0, "very late state displaced newer ones")


func test_hermite_follows_velocity() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	# Constant acceleration of 8 m/s^2 for one second: x = 4 t^2, so 1 m at half time.
	buffer.push(_state(0, Vector3.ZERO, Vector3.ZERO))
	buffer.push(_state(120, Vector3(4, 0, 0), Vector3(8, 0, 0)))
	check_near(buffer.sample(60.0).position.x, 1.0, 0.001, "midpoint")


func test_rotation_and_discrete_fields() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	var a: BikeState = _state(0, Vector3.ZERO)
	var b: BikeState = _state(12, Vector3.ZERO)
	b.rotation = Quaternion(Vector3.UP, 1.0)
	b.gear = 3
	b.crashed = true
	b.rpm = 4000.0
	a.throttle = 0.2
	b.throttle = 1.0
	buffer.push(a)
	buffer.push(b)
	var mid: BikeState = buffer.sample(6.0)
	check(mid.rotation.angle_to(Quaternion(Vector3.UP, 0.5)) < 0.001, "slerp")
	check(mid.gear == 1 and not mid.crashed, "discrete from earlier")
	check_near(mid.rpm, 2000.0, 0.01, "rpm lerp")
	check_near(mid.throttle, 0.6, 0.001, "throttle lerp")
	check_near(buffer.sample(12.0).throttle, 1.0, 0.001, "throttle at later state")
	check_near(buffer.sample(20.0).throttle, 1.0, 0.001, "throttle while predicting")
	check(buffer.sample(12.0).gear == 3 and buffer.sample(12.0).crashed, "discrete at later state")


func test_prediction_stops_after_a_quarter_second() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	buffer.push(_state(100, Vector3(1, 0, 0), Vector3(20, 0, 0)))
	check_near(buffer.sample(112.0).position.x, 3.0, 0.001, "0.1 s ahead")
	check_near(buffer.sample(130.0).position.x, 6.0, 0.001, "0.25 s ahead")
	check_near(buffer.sample(1000.0).position.x, 6.0, 0.001, "holds")


func test_teleports_snap() -> void:
	# A far jump, and a short one that a stationary bike cannot explain.
	for jump: float in [500.0, 8.0]:
		var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
		buffer.push(_state(0, Vector3.ZERO))
		buffer.push(_state(4, Vector3(jump, 0, 0)))
		for tick: float in [1.0, 2.0, 3.9]:
			check_near(buffer.sample(tick).position.x, 0.0, 0.001, "slid towards %d" % jump)
		check_near(buffer.sample(4.0).position.x, jump, 0.001, "did not arrive")


func test_fast_rider_with_a_half_second_gap_does_not_pop() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	var velocity: Vector3 = Vector3(0, 0, -55)
	buffer.push(_state(0, Vector3.ZERO, velocity))
	buffer.push(_state(60, velocity * 0.5, velocity))
	for tick: int in range(0, 61):
		var expected: Vector3 = velocity * (tick / 120.0)
		var error: float = buffer.sample(tick).position.distance_to(expected)
		check(error <= 0.05, "error %.3f m at tick %d" % [error, tick])


func test_gap_over_one_second_predicts_holds_then_snaps() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	var velocity: Vector3 = Vector3(20, 0, 0)
	# Velocity fully explains this move, so only the length of the outage makes it snap.
	buffer.push(_state(0, Vector3.ZERO, velocity))
	buffer.push(_state(180, Vector3(30, 0, 0), velocity))
	check_near(buffer.sample(12.0).position.x, 2.0, 0.001, "predicting")
	check_near(buffer.sample(30.0).position.x, 5.0, 0.001, "prediction limit")
	check_near(buffer.sample(150.0).position.x, 5.0, 0.001, "holding")
	check_near(buffer.sample(179.9).position.x, 5.0, 0.001, "still holding")
	check_near(buffer.sample(180.0).position.x, 30.0, 0.001, "snapped")


func test_callers_cannot_change_stored_states() -> void:
	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	var pushed: BikeState = _state(10, Vector3.ONE)
	buffer.push(pushed)
	pushed.position = Vector3(9, 9, 9)
	for tick: float in [0.0, 10.0, 20.0]:
		buffer.sample(tick).position = Vector3(7, 7, 7)
		check(buffer.sample(tick).position == Vector3.ONE, "stored state changed at %d" % tick)


## A weaving bike that jumps for 0.8 s in every 3 s.
func _truth(seconds: float) -> BikeState:
	var air: float = fmod(seconds, 3.0)
	var height: float = 0.0
	var climb: float = 0.0
	if air < 0.8:
		height = 0.5 * 9.81 * air * (0.8 - air)
		climb = 9.81 * (0.4 - air)
	var yaw_rate: float = 0.8
	var speed: float = 25.0
	var yaw: float = yaw_rate * seconds
	var radius: float = speed / yaw_rate
	var s: BikeState = _state(roundi(seconds * 120.0),
			Vector3(radius * (cos(yaw) - 1.0), height, -radius * sin(yaw)),
			Vector3(-speed * sin(yaw), climb, -speed * cos(yaw)))
	s.rotation = Quaternion(Vector3.UP, yaw)
	s.angular_velocity = Vector3(0, yaw_rate, 0)
	return s


func test_jittery_lossy_stream_stays_close_to_truth() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var arrivals: Array = [] # [arrival tick, packet]
	for sent: int in range(0, 120 * 60, 4):
		if rng.randf() < 0.02:
			continue
		var delay: float = rng.randf_range(0.060, 0.140) * 120.0
		arrivals.append([sent + delay, BikeStateCodec.encode(_truth(sent / 120.0))])
	arrivals.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	var buffer: RemoteBikeBuffer = RemoteBikeBuffer.new()
	var next: int = 0
	var worst: float = 0.0
	var worst_angle: float = 0.0
	# Shown 200 ms behind the sender: 100 ms network delay plus 100 ms buffering.
	for now: int in range(48, 120 * 60):
		while next < arrivals.size() and arrivals[next][0] <= now:
			buffer.push(BikeStateCodec.decode(arrivals[next][1]))
			next += 1
		var render: int = now - 24
		var shown: BikeState = buffer.sample(render)
		var truth: BikeState = _truth(render / 120.0)
		worst = maxf(worst, shown.position.distance_to(truth.position))
		worst_angle = maxf(worst_angle, shown.rotation.angle_to(truth.rotation))
	print("     stream: max position error %.3f m, max rotation error %.2f deg" % [worst, rad_to_deg(worst_angle)])
	check(worst < 0.15, "max position error %.3f m" % worst)
	check(rad_to_deg(worst_angle) < 1.0, "max rotation error %.2f deg" % rad_to_deg(worst_angle))
