extends TestCase


func test_rests_without_creep_or_jitter() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 100.0)
	await rig.step(120)
	var start: Vector3 = rig.bike.global_position
	var worst_speed: float = 0.0
	var worst_spin: float = 0.0
	var worst_lean: float = 0.0
	for i: int in 20 * 120:
		await rig.step()
		worst_speed = maxf(worst_speed, rig.bike.linear_velocity.length())
		worst_spin = maxf(worst_spin, rig.bike.angular_velocity.length())
		worst_lean = maxf(worst_lean, absf(rig.bike.lean_angle()))
	var drift: float = rig.bike.global_position.distance_to(start)
	var front: float = rig.bike.front_wheel.compression
	var rear: float = rig.bike.rear_wheel.compression
	print("  rest: drift %.4f m, speed %.4f, spin %.4f, lean %.3f deg, sag %.4f / %.4f" %
			[drift, worst_speed, worst_spin, rad_to_deg(worst_lean), front, rear])
	check(drift < 0.02, "drift %.4f" % drift)
	check(worst_speed < 0.02, "speed jitter %.4f" % worst_speed)
	check(worst_spin < 0.02, "spin jitter %.4f" % worst_spin)
	check(rad_to_deg(worst_lean) < 0.5, "tipping %.3f" % rad_to_deg(worst_lean))
	# 185 kg shared by two 9000 N/m springs.
	check_between(front, 0.091, 0.111, "front sag")
	check_between(rear, 0.091, 0.111, "rear sag")
	check(rig.bike.body_contacts == 0, "chassis touches ground")
	await rig.free_bike()


func test_holds_on_15_degree_slope() -> void:
	var rig := RideHarness.new(self)
	# The hill's gentle east side climbs towards -X.
	await rig.place(-100.0, -138.0, -PI / 2.0)
	check_between(rad_to_deg(acos(RideHarness.park.normal_at(rig.bike.global_position).y)), 14.0, 16.0, "slope")
	rig.input.front_brake = 1.0
	rig.input.rear_brake = 1.0
	await rig.step(240)
	var start: Vector3 = rig.bike.global_position
	await rig.step(10 * 120)
	var drift: float = rig.bike.global_position.distance_to(start)
	print("  slope: drift %.4f m in 10 s, speed %.4f, lean %.2f" %
			[drift, rig.speed(), rad_to_deg(rig.bike.lean_angle())])
	check(drift < 0.03, "slides %.4f m" % drift)
	check(not rig.bike.is_crashed, "crashed on slope")
	await rig.free_bike()
