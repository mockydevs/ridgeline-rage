extends TestCase


func _random_vector(rng: RandomNumberGenerator, x: float, y: float, z: float) -> Vector3:
	return Vector3(rng.randf_range(-x, x), rng.randf_range(-y, y), rng.randf_range(-z, z))


func _random_state(rng: RandomNumberGenerator) -> BikeState:
	var s: BikeState = BikeState.new()
	s.tick = rng.randi()
	s.position = _random_vector(rng, 8000.0, 4000.0, 8000.0)
	s.rotation = Quaternion(rng.randfn(), rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	s.linear_velocity = _random_vector(rng, 100.0, 100.0, 100.0)
	s.angular_velocity = _random_vector(rng, 40.0, 40.0, 40.0)
	s.steer = rng.randf_range(-1.0, 1.0)
	s.front_compression = rng.randf_range(0.0, 0.30)
	s.rear_compression = rng.randf_range(0.0, 0.31)
	s.front_wheel_speed = rng.randf_range(-400.0, 400.0)
	s.rear_wheel_speed = rng.randf_range(-400.0, 400.0)
	s.rpm = rng.randf_range(0.0, 11000.0)
	s.gear = rng.randi_range(0, 5)
	s.crashed = rng.randf() < 0.5
	s.throttle = rng.randf()
	return s


func _angle_deg(a: Quaternion, b: Quaternion) -> float:
	# atan2 of the difference stays accurate for tiny angles, unlike acos of the dot product.
	var d: Quaternion = a.inverse() * b
	return rad_to_deg(2.0 * atan2(Vector3(d.x, d.y, d.z).length(), absf(d.w)))


func _check_close(a: BikeState, b: BikeState, label: String) -> void:
	check(b.tick == a.tick, label + " tick")
	check(a.position.distance_to(b.position) <= 0.01, label + " position %s %s" % [a.position, b.position])
	check(_angle_deg(a.rotation, b.rotation) <= 0.2, label + " rotation %s %s" % [a.rotation, b.rotation])
	for axis: int in 3:
		check_near(b.linear_velocity[axis], a.linear_velocity[axis], 0.02, label + " velocity")
		check_near(b.angular_velocity[axis], a.angular_velocity[axis], 0.02, label + " spin")
	check_near(b.steer, a.steer, 0.01, label + " steer")
	check_near(b.front_compression, a.front_compression, 0.002, label + " front compression")
	check_near(b.rear_compression, a.rear_compression, 0.002, label + " rear compression")
	check_near(b.front_wheel_speed, a.front_wheel_speed, 0.05, label + " front wheel")
	check_near(b.rear_wheel_speed, a.rear_wheel_speed, 0.05, label + " rear wheel")
	check_near(b.rpm, a.rpm, 1.0, label + " rpm")
	check_near(b.throttle, a.throttle, 0.004, label + " throttle")
	check(b.gear == a.gear and b.crashed == a.crashed, label + " gear/crashed")


func test_random_round_trips() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	for i: int in 3000:
		var state: BikeState = _random_state(rng)
		var data: PackedByteArray = BikeStateCodec.encode(state)
		check(data.size() <= 48 and data.size() == BikeStateCodec.SIZE, "size %d" % data.size())
		var back: BikeState = BikeStateCodec.decode(data)
		check(back != null, "round trip %d rejected" % i)
		if back == null:
			return
		_check_close(state, back, "round trip %d" % i)


func test_awkward_rotations_and_range_edges() -> void:
	var rotations: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion(0, 0, 0, -1), Quaternion(1, 0, 0, 0),
		Quaternion(0.5, 0.5, 0.5, 0.5), Quaternion(-0.5, 0.5, -0.5, 0.5), Quaternion(0.70710678, 0, 0, 0.70710678),
		Quaternion(0, -0.70710678, 0.70710678, 0)]
	for rotation: Quaternion in rotations:
		var s: BikeState = BikeState.new()
		s.tick = 0xFFFFFFFF
		s.rotation = rotation
		s.position = Vector3(8000, -4000, -8000)
		s.linear_velocity = Vector3(100, -100, 100)
		s.angular_velocity = Vector3(-40, 40, -40)
		var back: BikeState = BikeStateCodec.decode(BikeStateCodec.encode(s))
		check(back != null, "edge rejected %s" % rotation)
		if back != null:
			_check_close(s, back, "edge %s" % rotation)


func test_out_of_range_and_non_finite_values_are_clamped() -> void:
	var s: BikeState = BikeState.new()
	s.tick = -5
	s.position = Vector3(1e9, NAN, -INF)
	s.rotation = Quaternion(NAN, 0, 0, 1)
	s.linear_velocity = Vector3(INF, -500, NAN)
	s.angular_velocity = Vector3(999, NAN, -INF)
	s.steer = 7.0
	s.front_compression = -1.0
	s.rear_compression = 9.0
	s.front_wheel_speed = 1e6
	s.rear_wheel_speed = NAN
	s.rpm = INF
	s.gear = 99
	s.throttle = 5.0
	var b: BikeState = BikeStateCodec.decode(BikeStateCodec.encode(s))
	check(b != null, "clamped state rejected")
	if b == null:
		return
	check(b.tick == 0, "tick")
	check(b.position.is_equal_approx(Vector3(8000, 0, -8000)), "position %s" % b.position)
	check(b.rotation.is_equal_approx(Quaternion.IDENTITY), "rotation %s" % b.rotation)
	check(b.linear_velocity.is_equal_approx(Vector3(100, -100, 0)), "velocity %s" % b.linear_velocity)
	check(b.angular_velocity.is_equal_approx(Vector3(40, 0, -40)), "spin %s" % b.angular_velocity)
	check_near(b.steer, 1.0, 0.001, "steer")
	check_near(b.front_compression, 0.0, 0.001, "front")
	check_near(b.rear_compression, 0.5, 0.001, "rear")
	check_near(b.front_wheel_speed, 400.0, 0.05, "front wheel")
	check_near(b.rear_wheel_speed, 0.0, 0.05, "rear wheel")
	check(is_finite(b.rpm) and b.gear <= 15, "rpm/gear")
	check_near(b.throttle, 1.0, 0.001, "throttle")
	s.throttle = NAN
	check(BikeStateCodec.decode(BikeStateCodec.encode(s)).throttle == 0.0, "NaN throttle")


func test_wrong_length_or_version_is_rejected() -> void:
	var good: PackedByteArray = BikeStateCodec.encode(BikeState.new())
	check(BikeStateCodec.decode(good) != null, "baseline")
	for length: int in good.size():
		check(BikeStateCodec.decode(good.slice(0, length)) == null, "truncated to %d" % length)
	var longer: PackedByteArray = good.duplicate()
	longer.append(0)
	check(BikeStateCodec.decode(longer) == null, "one byte too long")
	for version: int in 256:
		if version != good[0]:
			var other: PackedByteArray = good.duplicate()
			other[0] = version
			check(BikeStateCodec.decode(other) == null, "version %d" % version)


## Packets from before throttle was sent are refused, not read short or padded.
func test_version_1_is_rejected() -> void:
	var old: PackedByteArray = BikeStateCodec.encode(BikeState.new())
	old[0] = 1
	check(BikeStateCodec.decode(old) == null, "version 1 accepted at the new length")
	check(BikeStateCodec.decode(old.slice(0, 42)) == null, "version 1 packet accepted")


func test_impossible_content_is_rejected() -> void:
	# offset, bytes
	var cases: Array = [
		[5, [0xFF, 0xFF, 0x7F]], [8, [0x00, 0x00, 0x80]], [11, [0x00, 0x00, 0x80]],
		[14, [0xFF, 0x7F]], [14, [0, 0, 0, 0, 0, 0]], [18, [0xFF, 0xBF]],
		[20, [0x00, 0x80]], [26, [0xFF, 0x7F]], [32, [0x80]], [33, [0xFF]], [34, [0xFF]],
		[35, [0x00, 0x80]], [37, [0xFF, 0x7F]], [39, [0xFF, 0xFF]], [41, [0x20]], [41, [0x80]]]
	for case: Array in cases:
		var data: PackedByteArray = BikeStateCodec.encode(BikeState.new())
		var bytes: Array = case[1]
		for i: int in bytes.size():
			data[int(case[0]) + i] = bytes[i]
		check(BikeStateCodec.decode(data) == null, "accepted bad bytes at %d: %s" % [case[0], bytes])


func test_random_garbage_never_yields_impossible_states() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2
	var accepted: int = 0
	for i: int in 20000:
		var data: PackedByteArray = PackedByteArray()
		data.resize(BikeStateCodec.SIZE if i % 2 == 0 else rng.randi_range(0, 80))
		for j: int in data.size():
			data[j] = rng.randi_range(0, 255)
		if i % 4 == 0:
			data[0] = BikeStateCodec.VERSION
		# Mostly valid packets with one damaged byte reach the deeper checks.
		if i % 5 == 0:
			data = BikeStateCodec.encode(_random_state(rng))
			data[rng.randi_range(1, data.size() - 1)] = rng.randi_range(0, 255)
		var s: BikeState = BikeStateCodec.decode(data)
		if s == null:
			continue
		accepted += 1
		check(data.size() == BikeStateCodec.SIZE, "accepted length %d" % data.size())
		check(s.position.is_finite() and absf(s.position.x) <= 8000.01 and absf(s.position.y) <= 4000.01
				and absf(s.position.z) <= 8000.01, "position %s" % s.position)
		check(s.rotation.is_normalized(), "rotation %s" % s.rotation)
		check(absf(s.linear_velocity[s.linear_velocity.abs().max_axis_index()]) <= 100.01, "velocity")
		check(absf(s.steer) <= 1.0 and s.rpm <= 20000.0 and s.gear <= 15, "small fields")
	check(accepted > 1000, "fuzz never reached the decoder body: %d" % accepted)
