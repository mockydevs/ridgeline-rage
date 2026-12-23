extends TestCase


func _drop(height: float) -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 100.0)
	var state: BikeState = rig.bike.get_state()
	state.position.y += height
	rig.bike.apply_state(state)
	var deepest: float = 0.0
	var lowest_chassis: float = 1e9
	var touched: int = 0
	for i: int in 600:
		await rig.step()
		deepest = maxf(deepest, maxf(rig.bike.front_wheel.compression, rig.bike.rear_wheel.compression))
		var skid: Vector3 = rig.bike.global_transform * Vector3(0.0, 0.52, 0.0)
		lowest_chassis = minf(lowest_chassis, skid.y)
		touched += rig.bike.body_contacts
	print("  drop %.0f m: deepest compression %.3f of 0.31, chassis low %.3f, body contacts %d, crashed %s" %
			[height, deepest, lowest_chassis, touched, rig.bike.is_crashed])
	check(deepest < 0.45, "suspension went through: %.3f" % deepest)
	check(lowest_chassis > 0.0, "chassis through the ground")
	check(not rig.bike.is_crashed, "crashed from %.0f m" % height)
	check(absf(rig.bike.linear_velocity.y) < 0.1, "still bouncing")
	check(rad_to_deg(absf(rig.bike.lean_angle())) < 3.0, "fell over")
	await rig.free_bike()


func test_drop_1m() -> void:
	await _drop(1.0)


func test_drop_2m() -> void:
	await _drop(2.0)


func test_drop_3m() -> void:
	await _drop(3.0)


func _rough(label: String, x: float, z: float, speed: float, length: float) -> void:
	var rig := RideHarness.new(self)
	await rig.place(x, z)
	rig.launch(speed)
	var worst_lean: float = 0.0
	var worst_pitch: float = 0.0
	var steps: int = 0
	while rig.bike.global_position.z > z - length and steps < 2400 and not rig.bike.is_crashed:
		rig.hold_line(x)
		rig.hold_speed(speed)
		await rig.step()
		steps += 1
		worst_lean = maxf(worst_lean, absf(rig.bike.lean_angle()))
		worst_pitch = maxf(worst_pitch, absf(rig.bike.global_basis.z.y))
	print("  %s at %.0f m/s: covered %.1f m, worst lean %.1f, pitch %.1f, crashed %s" % [label, speed,
			z - rig.bike.global_position.z, rad_to_deg(worst_lean), rad_to_deg(asin(worst_pitch)), rig.bike.is_crashed])
	check(z - rig.bike.global_position.z >= length, "%s: did not get through" % label)
	check(not rig.bike.is_crashed, "%s: crashed at %.0f m/s" % [label, speed])
	await rig.free_bike()


func test_whoops_8() -> void:
	await _rough("whoops", 60.0, -20.0, 8.0, 130.0)


func test_whoops_14() -> void:
	await _rough("whoops", 60.0, -20.0, 14.0, 130.0)


func test_rocks_6() -> void:
	await _rough("rocks", 140.0, -45.0, 6.0, 70.0)
