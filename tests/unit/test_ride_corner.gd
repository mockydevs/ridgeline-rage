extends TestCase


## Holds a right-hand stick and speed, then measures radius and lean once settled.
func _corner(rig: RideHarness, x: float, z: float, speed: float, stick: float) -> Vector3:
	await rig.place(x, z)
	rig.input.steer = 0.0
	rig.launch(speed)
	rig.input.steer = stick
	for i: int in 240:
		rig.hold_speed(speed)
		await rig.step()
	var turned: float = 0.0
	var travelled: float = 0.0
	var lean: float = 0.0
	var last: float = rig.heading()
	var samples: int = 180
	for i: int in samples:
		rig.hold_speed(speed)
		await rig.step()
		turned += wrapf(rig.heading() - last, -PI, PI)
		last = rig.heading()
		travelled += rig.speed() * RideHarness.DT
		lean += rig.bike.lean_angle() / samples
	var radius: float = travelled / turned
	var mean_speed: float = travelled / (samples * RideHarness.DT)
	return Vector3(radius, lean, mean_speed)


func _check_steady(speed: float, stick: float) -> void:
	var rig := RideHarness.new(self)
	rig.pave(&"hardpack")
	var result: Vector3 = await _corner(rig, -20.0, 150.0, speed, stick)
	var expected: float = atan(result.z * result.z / (absf(result.x) * 9.8))
	print("  corner %.0f m/s: radius %.1f, lean %.1f, formula %.1f deg, speed %.1f" %
			[speed, result.x, rad_to_deg(result.y), rad_to_deg(expected), result.z])
	check(result.x * stick > 0.0, "turned the wrong way")
	check(result.y * stick > 0.0, "leaned the wrong way")
	check_near(rad_to_deg(absf(result.y)), rad_to_deg(expected), 4.0, "lean at %.0f m/s" % speed)
	check(rad_to_deg(absf(result.y)) > 12.0, "stick barely leans the bike")
	check(not rig.bike.is_crashed, "crashed cornering at %.0f" % speed)
	await rig.free_bike()


func test_corner_8() -> void:
	await _check_steady(8.0, 0.8)


func test_corner_15() -> void:
	await _check_steady(15.0, 0.8)


func test_corner_25() -> void:
	await _check_steady(25.0, 0.8)


func test_left_turns_left() -> void:
	await _check_steady(12.0, -0.8)


func test_wet_murram_is_wider() -> void:
	var rig := RideHarness.new(self)
	rig.pave(&"hardpack")
	var dry: Vector3 = await _corner(rig, -20.0, 150.0, 9.0, 1.0)
	# The painted strips are too narrow to turn in, so make the whole park wet.
	rig.pave(&"wet_murram")
	var wet: Vector3 = await _corner(rig, -20.0, 150.0, 9.0, 1.0)
	print("  radius at 9 m/s: hardpack %.1f, wet murram %.1f (on %s)" %
			[dry.x, wet.x, rig.bike.rear_wheel.surface_id])
	check(wet.x > dry.x * 1.2 or rig.bike.is_crashed, "wet murram not wider")
	await rig.free_bike()


## Turning in with the engine pulling hard, or with the brakes on: the turn comes first, so the bike leans in
## as it does rolling, and is not driven or braked wide. Returns the degrees turned in a second and a half.
func _turned_in(throttle: float, brake: float) -> float:
	var rig := RideHarness.new(self)
	rig.pave(&"gravel")
	await rig.place(-20.0, 150.0)
	rig.launch(9.0)
	rig.input.throttle = throttle
	rig.input.front_brake = brake
	rig.input.rear_brake = brake * 0.6
	await rig.step(24)
	rig.input.steer = -1.0
	var from: float = rig.heading()
	var lean: float = 0.0
	for i: int in 180:
		await rig.step()
		lean = maxf(lean, absf(rad_to_deg(rig.bike.lean_angle())))
	var turned: float = absf(rad_to_deg(wrapf(rig.heading() - from, -PI, PI)))
	print("  gravel, throttle %.1f, brake %.1f: turned %.0f deg, lean up to %.0f, now %.1f m/s" % [throttle, brake, turned, lean, rig.speed()])
	check(not rig.bike.is_crashed, "fell with throttle %.1f, brake %.1f" % [throttle, brake])
	await rig.free_bike()
	return lean


func test_throttle_and_brakes_leave_grip_for_the_turn() -> void:
	var rolling: float = await _turned_in(0.15, 0.0)
	var driven: float = await _turned_in(1.0, 0.0)
	var braked: float = await _turned_in(0.0, 1.0)
	check(driven > rolling * 0.9, "the engine takes the lean: %.0f deg for %.0f" % [driven, rolling])
	check(braked > rolling * 0.75, "the brakes take the lean: %.0f deg for %.0f" % [braked, rolling])
