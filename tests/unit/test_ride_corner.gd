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
